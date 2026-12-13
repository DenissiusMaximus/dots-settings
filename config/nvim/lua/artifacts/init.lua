-- Terminal artifacts: diagrams and dashboards drawn in a buffer (see ARTIFACTS.md next to init.lua).
-- This file stays tiny: the heavy modules load when an artifact is opened.
local M = {}

M.builtin = { "today", "review-marks" }

local diag = require("artifacts.diag")

local function notify(msg, level)
  vim.notify(msg, level or vim.log.levels.INFO, { title = "Artifact" })
end

local function name_of(path) return vim.fn.fnamemodify(path, ":t:r") end

local function artifacts_dir() return require("artifacts.util").root() .. "/.nvim/artifacts" end

-- name / path -> spec, name, path (path: nil for a built-in); or nil, error (text or diag error object), name
local function resolve(arg)
  local p = vim.fn.expand(arg)
  if arg:match("%.lua$") or arg:find("[/\\]") then
    p = vim.fn.fnamemodify(p, ":p")
    if not vim.uv.fs_stat(p) then return nil, "File not found: " .. arg end
    local spec, err, abs = diag.load(p)
    if not spec then return nil, err, name_of(p) end
    return spec, name_of(p), abs
  end
  local proj = artifacts_dir() .. "/" .. arg .. ".lua"
  if vim.uv.fs_stat(proj) then
    local spec, err, abs = diag.load(proj)
    if not spec then return nil, err, arg end
    return spec, arg, abs
  end
  if vim.tbl_contains(M.builtin, arg) then return require("artifacts.builtin." .. arg), arg end
  return nil, ("No artifact named %q (project folder: %s)"):format(arg, artifacts_dir())
end

-- absolute path of the file of an artifact given by name or path (project file, else built-in), or nil + error text
function M.path_of(arg)
  local p = vim.fn.expand(arg)
  if arg:match("%.lua$") or arg:find("[/\\]") then
    p = vim.fn.fnamemodify(p, ":p")
    if vim.uv.fs_stat(p) then return vim.fs.normalize(p) end
    return nil, "File not found: " .. arg
  end
  local proj = artifacts_dir() .. "/" .. arg .. ".lua"
  if vim.uv.fs_stat(proj) then return proj end
  if vim.tbl_contains(M.builtin, arg) then
    local f = vim.api.nvim_get_runtime_file("lua/artifacts/builtin/" .. arg .. ".lua", false)[1]
    if f then return vim.fs.normalize(f) end
  end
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

-- The draw function of a spec and the frame time in ms: draw, ms; or nil + error object (setup / flow failed).
function M.compile(cv, ui, spec)
  if spec.setup then
    local ok, e = diag.call(spec.setup, ui)
    if not ok then return nil, e end
  end
  local draw
  if spec.flow then
    local ok, f = diag.call(ui.flow, spec.flow)
    if not ok then return nil, f end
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
  return draw, fps > 0 and math.floor(1000 / fps) or 0
end

-- Show an artifact: a spec table, a path to a .lua file, or a name (project file or built-in).
-- opts: name (buffer name for a table), focus (false: reload in the background when it is already open).
-- Returns the canvas.
function M.open(what, opts)
  opts = opts or {}
  local spec, name, path
  if type(what) == "table" then
    spec, name, path = what, opts.name or (what.title or "artifact"):lower():gsub("[^%w]+", "-"), opts.path
  else
    spec, name, path = resolve(vim.trim(what))
    if not spec then
      diag.report(path, name) -- on failure: nil, the error, the artifact name (when the file was found)
      return
    end
  end
  local errors = vim.tbl_filter(function(i) return i.level == "error" end, require("artifacts.spec").validate(spec))
  if #errors > 0 then
    local e = { diag = true, msg = errors[1].msg, file = path, line = path and diag.locate(path, errors[1]) or nil }
    if #errors > 1 then e.msg = e.msg .. ("  (+%d more: run :ArtifactCheck)"):format(#errors - 1) end
    diag.report(name, e)
    return
  end

  local canvas = require("artifacts.canvas")
  local existing = canvas.find(name)
  local cv = canvas.get(name)
  cv:reset()
  cv.root = require("artifacts.util").root()
  local draw, ms = M.compile(cv, require("artifacts.ui")(cv, cv.root), spec)
  if draw then
    cv:animate(ms, draw)
  else -- shown on the canvas and as a notification
    diag.report(name, ms)
    cv:animate(0, function() error(ms, 0) end)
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
  local spec, err = diag.load(path)
  if not spec then
    if not retried then return vim.defer_fn(function() M.on_file(path, true) end, 300) end
    return diag.report(name_of(path), err)
  end
  local name = name_of(path)
  local fresh = require("artifacts.canvas").find(name) == nil
  if M.open(spec, { name = name, path = path, focus = fresh }) and fresh then notify("Artifact: " .. name) end
end

return M
