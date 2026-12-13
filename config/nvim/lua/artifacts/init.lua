-- Terminal artifacts: diagrams and dashboards drawn in a buffer (see ARTIFACTS.md next to init.lua).
-- This file stays tiny: the heavy modules load when an artifact is opened.
local M = {}

M.builtin = { "today", "review-marks" }

local function notify(msg, level)
  vim.notify(msg, level or vim.log.levels.INFO, { title = "Artifact" })
end

local function name_of(path) return vim.fn.fnamemodify(path, ":t:r") end

local function artifacts_dir() return require("artifacts.util").root() .. "/.nvim/artifacts" end

-- the table an artifact file returns, or nil + error text
local function load_file(path)
  local chunk, err = loadfile(path)
  if not chunk then return nil, err end
  local ok, res = pcall(chunk)
  if not ok then return nil, tostring(res) end
  if type(res) ~= "table" then return nil, path .. ": the file must return a table" end
  return res
end

local function validate(spec)
  if type(spec.draw) == "function" and spec.flow then return "an artifact has either `draw` or `flow`, not both" end
  if type(spec.draw) ~= "function" and type(spec.flow) ~= "table" then return "an artifact needs `draw = function(ui, frame)` or `flow = {...}`" end
end

-- name / path -> spec, name; or nil, error text
local function resolve(arg)
  local p = vim.fn.expand(arg)
  if arg:match("%.lua$") or arg:find("[/\\]") then
    p = vim.fn.fnamemodify(p, ":p")
    if not vim.uv.fs_stat(p) then return nil, "File not found: " .. arg end
    local spec, err = load_file(p)
    if not spec then return nil, err end
    return spec, name_of(p)
  end
  local proj = artifacts_dir() .. "/" .. arg .. ".lua"
  if vim.uv.fs_stat(proj) then
    local spec, err = load_file(proj)
    if not spec then return nil, err end
    return spec, arg
  end
  if vim.tbl_contains(M.builtin, arg) then return require("artifacts.builtin." .. arg), arg end
  return nil, ("No artifact named %q (project folder: %s)"):format(arg, artifacts_dir())
end

-- { { name, builtin = bool } } of everything that can be opened by name
function M.list()
  local out, seen = {}, {}
  for _, f in ipairs(vim.fn.glob(artifacts_dir() .. "/*.lua", false, true)) do
    local n = name_of(f)
    if n:sub(1, 1) ~= "." then out[#out + 1] = { name = n }; seen[n] = true end
  end
  for _, n in ipairs(M.builtin) do
    if not seen[n] then out[#out + 1] = { name = n, builtin = true } end
  end
  return out
end

function M.complete(lead)
  local res = {}
  if lead:find("[/\\]") or lead:match("%.lua$") or lead:match("^[~.]") then
    return vim.fn.getcompletion(lead, "file")
  end
  for _, it in ipairs(M.list()) do
    if it.name:sub(1, #lead) == lead then res[#res + 1] = it.name end
  end
  return res
end

local function build(cv, ui, spec)
  if spec.setup then spec.setup(ui) end
  local draw
  if spec.flow then
    local f = ui.flow(spec.flow)
    draw = function(frame)
      ui.text({ x = 3, y = 1, text = spec.title or "", color = "violet", bold = true })
      local more = f:draw(frame)
      ui.hint("Left / Right / Space step   r replay   Tab focus   q close")
      return more
    end
  else
    draw = function(frame) return spec.draw(ui, frame) end
  end
  local fps = spec.fps or 25
  cv:animate(fps > 0 and math.floor(1000 / fps) or 0, draw)
end

-- Show an artifact: a spec table, a path to a .lua file, or a name (project file or built-in).
-- opts: name (buffer name for a table), focus (false: reload in the background when it is already open).
-- Returns the canvas.
function M.open(what, opts)
  opts = opts or {}
  local spec, name
  if type(what) == "table" then
    spec, name = what, opts.name or (what.title or "artifact"):lower():gsub("[^%w]+", "-")
  else
    spec, name = resolve(vim.trim(what))
    if not spec then return notify(name, vim.log.levels.ERROR) end
  end
  local err = validate(spec)
  if err then return notify(name .. ": " .. err, vim.log.levels.ERROR) end

  local canvas = require("artifacts.canvas")
  local existing = canvas.find(name)
  local cv = canvas.get(name)
  cv:reset()
  cv.root = require("artifacts.util").root()
  local ok, e = pcall(build, cv, require("artifacts.ui")(cv, cv.root), spec)
  if not ok then -- shown on the canvas and as a notification
    cv:reset()
    cv:animate(0, function() error(e, 0) end)
  end
  if opts.focus ~= false or not existing then cv:show() end
  return cv
end

-- :Artifact [name|path]
function M.run(arg)
  arg = vim.trim(arg or "")
  if arg ~= "" then return M.open(arg) end
  vim.ui.select(M.list(), {
    prompt = "Artifact",
    format_item = function(i) return i.name .. (i.builtin and "  (built-in)" or "") end,
  }, function(i) if i then M.open(i.name) end end)
end

-- a file of <root>/.nvim/artifacts was created or changed (see watch.lua): open or reload it.
-- A half-written file fails to load: it is tried once more shortly after.
function M.on_file(path, retried)
  local spec, err = load_file(path)
  if not spec then
    if not retried then return vim.defer_fn(function() M.on_file(path, true) end, 300) end
    return notify(name_of(path) .. ": " .. tostring(err), vim.log.levels.ERROR)
  end
  local name = name_of(path)
  local fresh = require("artifacts.canvas").find(name) == nil
  if M.open(spec, { name = name, focus = fresh }) and fresh then notify("Artifact: " .. name) end
end

return M
