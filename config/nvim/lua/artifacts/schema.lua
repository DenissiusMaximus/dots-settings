-- Types of everything an artifact passes to the ui: options of the widgets, the flow spec, the top-level spec.
-- Used for clear messages ("ui.box: opts.w must be a number, got nil") and by check.lua.
--
-- A spec of a value is one of:
--   "number" / "string" / "boolean" / "function" / "table" / "color" / "any", alternatives with "|" ("string|number")
--   { enum = { "a", "b" } }
--   { list = spec }                          a list of values of that spec
--   { obj = { key = spec }, required = {} }  a table with known keys
--   { union = { spec, ... }, msg = "..." }   any of the specs
--   { check = function(v) -> error text or nil }
local colors = require("artifacts.colors")

local M = {}

local NAMES = { number = "a number", string = "a string", boolean = "true or false", ["function"] = "a function",
  table = "a table", color = "a colour" }
local ALTS = {}

local function show(v)
  local t = type(v)
  if t == "string" then return ("string %q"):format(#v > 24 and (v:sub(1, 21) .. "...") or v) end
  if t == "number" or t == "boolean" then return t .. " " .. tostring(v) end
  return t
end

local function fits(v, alt)
  if alt == "any" then return true end
  if alt == "nil" then return v == nil end
  if alt == "color" then return colors.valid(v) end
  if alt == "number" then return type(v) == "number" and v == v end
  return type(v) == alt
end

local function add(out, path, msg, value, level)
  out[#out + 1] = { level = level or "error", path = path, msg = msg, value = value }
end

local function keys_of(spec)
  if not spec.keys then
    spec.keys = vim.tbl_keys(spec.obj)
    table.sort(spec.keys)
  end
  return spec.keys
end

-- adds the errors of `v` against `spec` to out; unknown keys (typos) go to unk when it is given
local function walk(v, spec, path, out, unk)
  if type(spec) == "string" then
    local alts = ALTS[spec]
    if not alts then
      alts = vim.split(spec, "|", { plain = true })
      ALTS[spec] = alts
    end
    for _, a in ipairs(alts) do
      if fits(v, a) then return end
    end
    if spec == "color" and type(v) == "string" then
      add(out, path, ('must be a palette colour (%s) or "#rrggbb", got %s'):format(table.concat(colors.names, " "), show(v)), v)
    else
      local words = {}
      for i, a in ipairs(alts) do words[i] = NAMES[a] or a end
      add(out, path, "must be " .. table.concat(words, " or ") .. ", got " .. show(v), v)
    end
  elseif spec.enum then
    if not vim.tbl_contains(spec.enum, v) then
      local q = vim.tbl_map(function(x) return ('"%s"'):format(x) end, spec.enum)
      add(out, path, "must be one of " .. table.concat(q, ", ") .. ", got " .. show(v), v)
    end
  elseif spec.list then
    if type(v) ~= "table" then return add(out, path, "must be a list (a table { ... }), got " .. show(v), v) end
    for i, item in ipairs(v) do walk(item, spec.list, path .. "[" .. i .. "]", out, unk) end
  elseif spec.obj then
    if type(v) ~= "table" then return add(out, path, "must be a table { ... }, got " .. show(v), v) end
    for _, k in ipairs(spec.required or {}) do
      if v[k] == nil then add(out, path .. "." .. k, "is required") end
    end
    for _, k in ipairs(keys_of(spec)) do
      if v[k] ~= nil then walk(v[k], spec.obj[k], path .. "." .. k, out, unk) end
    end
    if unk then
      local extra = {}
      for k in pairs(v) do
        if type(k) == "string" and spec.obj[k] == nil then extra[#extra + 1] = k end
      end
      table.sort(extra)
      for _, k in ipairs(extra) do
        add(unk, path .. "." .. k, "is not a known option (typo? known: " .. table.concat(keys_of(spec), " ") .. ")", nil, "warn")
      end
    end
  elseif spec.union then
    for _, s in ipairs(spec.union) do
      local tmp = {}
      walk(v, s, path, tmp, nil)
      if #tmp == 0 then return end
    end
    add(out, path, "must be " .. spec.msg .. ", got " .. show(v), v)
  elseif spec.check then
    local m = spec.check(v)
    if m then add(out, path, m, v) end
  end
end

-- errors, unknown-key warnings of value `v` against `spec`; `root` is the name used in the paths
function M.check(v, spec, root)
  local errs, unk = {}, {}
  walk(v, spec, root or "opts", errs, unk)
  return errs, unk
end

-- Validate the options table of ui.<fname>: raises an error with a clear message; typos go to warn(text).
function M.opts(fname, opts, spec, warn, ui)
  if type(opts) ~= "table" then
    error(("%s: expected an options table like %s({ x = 1, y = 1, ... }), got %s"):format(fname, fname, show(opts)), 0)
  end
  if ui and opts == ui then
    error(("%s: called with a colon (ui:%s(...)): use a dot, ui.%s({ ... })"):format(fname, fname:match("[^.]+$"), fname:match("[^.]+$")), 0)
  end
  local errs, unk = M.check(opts, spec, "opts")
  if errs[1] then error(("%s: %s %s"):format(fname, errs[1].path, errs[1].msg), 0) end
  if warn then
    for _, u in ipairs(unk) do warn(("%s: %s %s"):format(fname, u.path, u.msg)) end
  end
end

-- Validate one argument of a ui function: ui.trunc("w", w, "number")
function M.arg(fname, argname, v, spec)
  local errs = {}
  walk(v, spec, "`" .. argname .. "`", errs, nil)
  if errs[1] then error(("%s: %s %s"):format(fname, errs[1].path, errs[1].msg), 0) end
end

-- ---------- widgets ----------
local N, S, B, F, C, T = "number", "string", "boolean", "function", "color", "string|number"

-- a chunk of colored text: { "text", "green" }
local function chunks(v)
  if type(v) == "string" then return nil end
  if type(v) ~= "table" then return "must be a string or a list of { text, colour } chunks, got " .. show(v) end
  for i, c in ipairs(v) do
    if type(c) ~= "table" or type(c[1]) ~= "string" then
      return ("text chunk %d must be { \"text\", \"colour\" }, got %s"):format(i, show(c))
    end
    if c[2] ~= nil and not colors.valid(c[2]) then
      return ("text chunk %d has a bad colour %s (palette name or \"#rrggbb\")"):format(i, show(c[2]))
    end
  end
end

local function obj(fields, required) return { obj = fields, required = required } end

M.widgets = {
  text = obj({ x = N, y = N, text = T, w = N, max_lines = N, wrap = B, trunc = { enum = { "end", "start" } },
    align = { enum = { "left", "center", "right" } }, color = C, bold = B, hl = S }),
  box = obj({ x = N, y = N, w = N, h = N, title = T, color = C, title_color = C, fill = C, tint = N, bold = B,
    on_click = F, label = T, id = T }, { "x", "y", "w", "h" }),
  stat = obj({ x = N, y = N, w = N, h = N, label = T, value = N, color = C, frame = N, delay = N, duration = N,
    fmt = F, suffix = S, on_click = F, hint = T }, { "x", "y" }),
  bars = obj({ x = N, y = N, w = N, max = N, max_rows = N, label_w = N, trunc = { enum = { "end", "start" } },
    frame = N, delay = N, stagger = N, duration = N, empty = S,
    rows = { list = obj({ label = T, segments = { list = obj({ value = N, color = C }, { "value" }) },
      text = { check = chunks }, hint = T, on_click = F, dim = B }) } }, { "x", "y", "w" }),
  columns = obj({ x = N, y = N, w = N, h = N, max = N, gap = N, col_w = N, frame = N, delay = N, stagger = N,
    duration = N, tip_y = N, default_tip = "string|boolean",
    items = { list = obj({ value = N, color = C, tip = T, on_click = F }, { "value" }) } }, { "x", "y", "w", "h" }),
  progress = obj({ x = N, y = N, w = N, value = N, color = C, label = S, percent = B }, { "x", "y", "w" }),
}

M.region = obj({ on_click = F, label = T, id = T, hover_hl = "string|boolean" })

-- ---------- flow ----------
local node = obj({
  id = T, col = N, row = N, x = N, y = N, w = N, h = N, title = T, color = C,
  lines = { union = { { list = T }, S }, msg = "a list of strings or one string" },
  open = { union = { S, obj({ file = S, line = N }, { "file" }) }, msg = '"path:line" or { file = "path", line = 12 }' },
}, { "id" })

M.flow = obj({
  nodes = { list = node },
  steps = { list = obj({ from = T, to = T, text = T, color = C }, { "from", "to" }) },
  edges = { list = obj({ from = T, to = T, color = C }, { "from", "to" }) },
  cols = N, rows = N, travel = N, hold = N, auto = B, loop = B,
}, { "nodes" })

-- ---------- top level of an artifact file ----------
M.spec = obj({ title = S, fps = N, setup = F, draw = F, flow = "table" })

return M
