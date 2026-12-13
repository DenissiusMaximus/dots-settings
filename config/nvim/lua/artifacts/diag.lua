-- Errors of artifacts: loading a file with its real path as chunk name (errors carry file:line), calling artifact code
-- through xpcall so an error is attributed to the line of the artifact file that caused it (even when it is raised deep
-- inside Neovim's runtime, e.g. vim.validate in vim.system), and showing an error once.
--
-- An error object is { diag = true, msg, file, line, trace }; file / line are the first frame of the traceback that
-- belongs to an artifact file (nil when there is none).
local M = {}

local WIN = vim.fn.has("win32") == 1
local files = {} -- normalized paths of the loaded artifact files
local reported = {} -- artifact name -> { [error key] = true }

local function norm(p) return (vim.fs.normalize(p)) end
local function key(p) return WIN and p:lower() or p end
M.normalize = norm

function M.register(path) files[key(norm(path))] = true end

-- the artifact file of a chunk source ("@path"), or nil
local function artifact_file(src)
  if src:sub(1, 1) ~= "@" then return nil end
  local p = norm(src:sub(2))
  if files[key(p)] or p:find("/lua/artifacts/builtin/", 1, true) then return p end
end

-- "file:12: message" -> file, 12, message
function M.parse(msg)
  local f, l, rest = tostring(msg):match("^(.-):(%d+): (.*)$")
  if f then return f, tonumber(l), rest end
end

-- the first artifact frame of the current stack: file, line (nil when the caller is not artifact code)
function M.here(level)
  for lv = (level or 1) + 1, 80 do
    local i = debug.getinfo(lv, "Sl")
    if not i then return nil end
    if i.currentline and i.currentline > 0 then
      local f = artifact_file(i.source)
      if f then return f, i.currentline end
    end
  end
end

-- Lua shortens long chunk names in messages to "...tail": does `short` name the file `full`?
local function same_file(short, full)
  short, full = key(short:gsub("\\", "/")), key(full)
  if short:sub(1, 3) == "..." then
    local tail = short:sub(4)
    return full:sub(-#tail) == tail
  end
  return short == full
end

local function handler(err)
  if type(err) == "table" and err.diag then return err end
  local msg = err
  if type(err) ~= "string" then
    msg = (type(err) == "table" and err.message) and tostring(err.message) or vim.inspect(err)
  end
  local e = { diag = true, msg = msg }
  local file, line = M.here(2)
  -- error(msg) / runtime errors inside the artifact carry their position in the message itself
  local f, l, rest = M.parse(msg)
  if f and file and same_file(f, file) then
    e.file, e.line, e.msg = file, l, rest
  else
    e.msg = msg:gsub('^%[string "%?"%]:%d+: ', "") -- a chunk of Neovim's runtime without a name
    e.file, e.line = file, line
  end
  e.trace = debug.traceback("", 2)
  return e
end

-- xpcall with the handler above: true, results... | false, error object
function M.call(fn, ...) return xpcall(fn, handler, ...) end

local function read(path)
  local f = io.open(path, "rb")
  if not f then return nil end
  local s = f:read("*a")
  f:close()
  return (s:gsub("^\239\187\191", ""))
end

local function lines_of(path)
  local s = read(path)
  return s and vim.split(s, "\r?\n") or nil
end

-- Load an artifact file: spec table, or nil + error object. Third result: the normalized absolute path.
function M.load(path)
  local abs = norm(vim.fn.fnamemodify(path, ":p"))
  local src = read(abs)
  if not src then return nil, { diag = true, msg = "cannot read the file", file = abs, line = 1 }, abs end
  M.register(abs)
  local chunk, err = loadstring(src, "@" .. abs)
  if not chunk then
    local _, l, rest = M.parse(err) -- the file in the message can be shortened to "...tail"
    return nil, { diag = true, msg = rest or err, file = abs, line = l or 1 }, abs
  end
  local ok, res = M.call(chunk)
  if not ok then return nil, res, abs end
  if type(res) ~= "table" then
    local last = 1
    for i, l in ipairs(vim.split(src, "\r?\n")) do
      if l:match("^return%f[%W]") then last = i end
    end
    return nil, { diag = true, msg = "the file must end with `return { ... }` (a table), it returned " .. type(res),
      file = abs, line = last }, abs
  end
  return res, nil, abs
end

-- ---------- finding a line for something that has no traceback (data of a declarative spec) ----------
local function quoted(l, v) return l:find('"' .. v .. '"', 1, true) or l:find("'" .. v .. "'", 1, true) end

-- first line (1-based) that contains the string `text` in quotes, or nil
function M.find_text(path, text)
  for i, l in ipairs(lines_of(path) or {}) do
    if quoted(l, text) then return i end
  end
end

-- the line of the n-th `{` item in the list assigned to `container = {`
local function find_item(lines, container, n)
  local start
  for i, l in ipairs(lines) do
    if l:find("%f[%w_]" .. container .. "%s*=%s*{") then start = i; break end
  end
  if not start then return nil end
  local indent, count = nil, 0
  for i = start + 1, #lines do
    local ind = lines[i]:match("^(%s*){")
    if ind then
      indent = indent or #ind
      if #ind == indent then
        count = count + 1
        if count == n then return i, indent end
      end
    elseif indent and lines[i]:match("^%s*}") and #lines[i]:match("^(%s*)") < indent then
      return nil
    end
  end
end

-- Best guess of the line of a spec issue ({ path = "flow.steps[2].to", value = "dbb" }) in the artifact file.
function M.locate(path, issue)
  local lines = path and lines_of(path)
  if not lines then return 1 end
  local p = issue.path or ""
  local k = p:gsub("%[%d+%]", ""):match("([%w_]+)$")
  local container, n = p:match("([%w_]+)%[(%d+)%][^%[]*$")
  local item = container and find_item(lines, container, tonumber(n))
  local v = issue.value
  if type(v) == "string" then
    for pass = 1, 2 do
      for i = item or 1, #lines do
        local l = lines[i]
        if quoted(l, v) and (pass == 2 or not k or l:find("%f[%w_]" .. k .. "%s*=")) then return i end
      end
    end
  end
  if item then
    if k then
      for i = item, math.min(#lines, item + 40) do
        if i > item and lines[i]:match("^%s*{") then break end
        if lines[i]:find("%f[%w_]" .. k .. "%s*=") then return i end
      end
    end
    return item
  end
  if k then
    for i, l in ipairs(lines) do
      if l:find("^%s*" .. k .. "%s*=") then return i end
    end
    for i, l in ipairs(lines) do
      if l:find("%f[%w_]" .. k .. "%s*=") then return i end
    end
  end
  return 1
end

-- ---------- showing ----------
-- "Artifact <name>: <message>" and, when known, "  at <file>:<line>"
function M.format(name, e)
  local s = "Artifact" .. (name and (" " .. name) or "") .. ": " .. e.msg
  if e.file then s = s .. ("\n  at %s:%d"):format(e.file, e.line or 1) end
  return s
end

local function error_key(e) return ("%s|%s:%s"):format(e.msg, e.file or "", e.line or "") end

-- notify an error once per distinct error until clear(name) (a reload of the artifact)
function M.report(name, e)
  if type(e) == "string" then e = { diag = true, msg = e } end
  local seen = reported[name or ""] or {}
  reported[name or ""] = seen
  local k = error_key(e)
  if seen[k] then return false end
  seen[k] = true
  vim.notify(M.format(name, e), vim.log.levels.ERROR, { title = "Artifact" })
  return true
end

function M.clear(name) reported[name or ""] = nil end

return M
