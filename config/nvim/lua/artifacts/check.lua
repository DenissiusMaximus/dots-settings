-- Linter of artifact files, for agents and for :ArtifactCheck.
--
--   nvim --headless -l <config dir>/lua/artifacts/check.lua <artifact.lua> [more files]
--
-- prints, per file, `WARN <file>:<line>: <message>` lines, then `OK <file>` or `ERROR <file>:<line>: <message>` lines;
-- exit code 1 when any file has an ERROR. `-l` does not load init.lua / plugins, nothing here needs them.
--
-- What it does: loads the file, checks the shape of the spec (types, flow references), then runs setup / draw on
-- off-screen canvases (130x36 and 80x24) for frames 0 1 10 40 120 400 and clicks every region it finds, with the side
-- effects stubbed (vim.cmd, opening files, jobs, non-read-only git). Errors carry the line of the artifact file.
local M = {}

local here = debug.getinfo(1, "S").source:sub(2)

-- started as `nvim -l check.lua`, not required from a running Neovim
local function is_script()
  local a = rawget(_G, "arg")
  return type(a) == "table" and type(a[0]) == "string" and vim.fs.normalize(a[0]) == vim.fs.normalize(here)
end

-- `-l` puts the config dir on the runtime path already; make sure the modules next to this file are the ones used
if is_script() then
  local cfg = vim.fs.dirname(vim.fs.dirname(vim.fs.dirname(vim.fs.normalize(here))))
  if vim.fs.normalize(vim.api.nvim_list_runtime_paths()[1]) ~= cfg then vim.opt.rtp:prepend(cfg) end
end

local diag = require("artifacts.diag")
local util = require("artifacts.util")
local Canvas = require("artifacts.canvas").Canvas

M.sizes = { { 130, 36 }, { 80, 24 } }
M.frames = { 0, 1, 10, 40, 120, 400 }
M.slow_ms = 30

-- ---------- side effects stubbed while regions are clicked ----------
local READ_ONLY = { status = true, diff = true, log = true, show = true, ["rev-parse"] = true, ["ls-files"] = true,
  blame = true, ["rev-list"] = true, describe = true, shortlog = true, ["cat-file"] = true, ["diff-tree"] = true,
  ["name-rev"] = true, ["ls-tree"] = true, ["merge-base"] = true, reflog = true, grep = true }
local LIST_ONLY = { branch = true, tag = true, remote = true } -- read-only when called with flags only

-- is this command (list or string) a read-only git command
local function read_only_git(cmd)
  if type(cmd) == "string" then cmd = util.split_args(cmd) end
  if type(cmd) ~= "table" or cmd[1] ~= "git" then return false end
  local i = 2
  while cmd[i] and cmd[i]:sub(1, 1) == "-" do
    i = i + ((cmd[i] == "-c" or cmd[i] == "-C") and 2 or 1)
  end
  local sub = cmd[i]
  if READ_ONLY[sub] then return true end
  if LIST_ONLY[sub] then
    for j = i + 1, #cmd do
      if cmd[j]:sub(1, 1) ~= "-" then return false end
    end
    return true
  end
  return false
end

local function stubbed(fn)
  local saved = {}
  local function stub(tbl, key, repl)
    saved[#saved + 1] = { tbl, key, rawget(tbl, key) }
    rawset(tbl, key, repl)
  end
  local noop = function() end
  local fake_job = { wait = function() return { code = 0, stdout = "", stderr = "" } end, kill = noop, is_closing = function() return true end }
  local real_system, real_fn_system, real_systemlist = vim.system, vim.fn.system, vim.fn.systemlist

  stub(vim, "cmd", setmetatable({}, { __call = noop, __index = function() return noop end }))
  stub(vim, "system", function(cmd, ...)
    if read_only_git(cmd) then return real_system(cmd, ...) end
    return fake_job
  end)
  if vim.ui then stub(vim.ui, "open", function() return fake_job end) end
  for _, k in ipairs({ "nvim_command", "nvim_exec2", "nvim_exec", "nvim_feedkeys", "nvim_input", "nvim_cmd" }) do
    if vim.api[k] then stub(vim.api, k, noop) end
  end
  stub(vim.fn, "system", function(cmd, ...)
    if read_only_git(cmd) then return real_fn_system(cmd, ...) end
    return ""
  end)
  stub(vim.fn, "systemlist", function(cmd, ...)
    if read_only_git(cmd) then return real_systemlist(cmd, ...) end
    return {}
  end)
  for _, k in ipairs({ "jobstart", "termopen", "delete", "writefile", "rename", "mkdir", "chdir" }) do
    stub(vim.fn, k, function() return 0 end)
  end
  stub(os, "execute", function() return nil, "stubbed" end)
  stub(os, "remove", function() return nil, "stubbed" end)
  stub(os, "rename", function() return nil, "stubbed" end)
  stub(io, "popen", function() return nil, "stubbed" end)

  local ok, err = pcall(fn)
  for i = #saved, 1, -1 do rawset(saved[i][1], saved[i][2], saved[i][3]) end
  if not ok then error(err, 0) end
end

-- ---------- off-screen canvas ----------
local Off = setmetatable({}, { __index = Canvas })
Off.__index = Off

local function noop() end
Off.render, Off.resume, Off.redraw, Off.pause, Off.sync, Off.show, Off.close, Off.restart, Off.animate =
  noop, noop, noop, noop, noop, noop, noop, noop, noop

local width_cache = {}
local function cell_width(ch)
  local w = width_cache[ch]
  if not w then
    w = vim.fn.strdisplaywidth(ch)
    width_cache[ch] = w
  end
  return w
end

local function offscreen(name, w, h, root, hooks)
  local cv = setmetatable({ name = name, buf = -1, w = w, h = h, chs = {}, hls = {}, bgs = {}, offs = {}, regions = {},
    order = {}, maps = {}, on_restart = {}, ms = 0, frame = 0, root = root, hooks = hooks }, Off)
  for y = 1, h do cv.chs[y], cv.hls[y] = {}, {} end
  cv:clear()
  return cv
end

function Off:map(lhs)
  if type(lhs) == "string" and util.is_leader(lhs) then
    self.hooks.warn(("map %q: Space / <leader> is the leader key of the config, such maps are refused"):format(lhs))
    return
  end
  self.maps[lhs] = true
end

function Off:open_file(file, line)
  if type(file) ~= "string" then error("open: the file must be a string, got " .. type(file), 0) end
  local path = file
  if not (path:match("^%a:[/\\]") or path:match("^[/~]")) then path = (self.root or util.root()) .. "/" .. path end
  path = vim.fs.normalize(vim.fn.expand(path))
  if not vim.uv.fs_stat(path) then
    self.hooks.warn(("opens a file that does not exist: %s (relative paths start at the project root %s)"):format(file, self.root), file)
  end
end

-- far outside the canvas, or a character that is not one cell wide
function Off:probe(x, y, s)
  if type(x) == "number" and type(y) == "number" and (x > self.w + 5 or y > self.h + 5 or x < -5 or y < -5) then
    self.hooks.warn(("draws outside the canvas at %dx%d: x=%d, y=%d"):format(self.w, self.h, x, y))
  end
  s = s ~= nil and tostring(s) or nil
  if s and s:find("[\128-\255]") then
    for ch in s:gmatch(util.CHAR) do
      if #ch > 1 and cell_width(ch) ~= 1 then
        self.hooks.warn(("text has a character that is not 1 cell wide (U+%04X %s, width %d): it breaks the alignment; "
          .. "avoid emoji / wide / combining characters"):format(vim.fn.char2nr(ch), ch, cell_width(ch)))
        break
      end
    end
  end
end

function Off:text(x, y, s, hl)
  self:probe(x, y, s)
  return Canvas.text(self, x, y, s, hl)
end

function Off:set(x, y, ch, hl)
  if type(x) == "number" and type(y) == "number" and (x > self.w + 5 or y > self.h + 5 or x < -5 or y < -5) then
    self:probe(x, y)
  elseif ch and #ch > 1 then
    self:probe(1, 1, ch)
  end
  return Canvas.set(self, x, y, ch, hl)
end

-- ---------- one file ----------
local function trim_msg(s) return (tostring(s):gsub("%s*\n%s*", " ")) end

-- issues of one artifact file: list of { level = "ERROR" | "WARN", file, line, msg }
function M.check_file(path)
  local issues, seen = {}, {}
  local abs = diag.normalize(vim.fn.fnamemodify(path, ":p"))
  -- `ctx` (where it happened) is shown but not compared: the same error at the next size is not repeated
  local function add(level, file, line, msg, ctx)
    local k = ("%s|%s|%s|%s"):format(level, file, line, msg)
    if seen[k] then return end
    seen[k] = true
    issues[#issues + 1] = { level = level, file = file, line = line, msg = trim_msg((ctx or "") .. msg) }
  end
  local flow_line = 1
  local function add_err(e, ctx)
    add("ERROR", e.file or abs, e.line or (e.file and 1 or flow_line), e.msg, ctx)
  end

  if not vim.uv.fs_stat(abs) then
    add("ERROR", abs, 1, "file not found")
    return issues
  end
  local spec, err = diag.load(abs)
  if not spec then
    add_err(err)
    return issues
  end

  flow_line = diag.locate(abs, { path = "flow" })
  local broken = false
  for _, is in ipairs(require("artifacts.spec").validate(spec)) do
    local line = diag.locate(abs, is)
    if is.level == "error" then broken = true end
    add(is.level == "error" and "ERROR" or "WARN", abs, line, is.msg)
  end
  if broken then return issues end

  local root = vim.fs.root(vim.fs.dirname(abs), ".git") or vim.fs.root(vim.fn.getcwd(), ".git") or vim.fn.getcwd()
  root = vim.fs.normalize(root)

  local real_on_git_fail = util.on_git_fail
  local function run_size(w, h)
    local size = ("%dx%d"):format(w, h)
    local hooks = {}
    -- a warning is placed on the artifact line that caused it
    function hooks.warn(msg, text)
      local file, line = diag.here()
      if not line and text then file, line = abs, diag.find_text(abs, text) end
      add("WARN", file or abs, line or flow_line, msg)
    end
    local cv = offscreen(vim.fn.fnamemodify(abs, ":t:r"), w, h, root, hooks)
    cv.on_warn = hooks.warn
    util.on_git_fail = function(args, stderr)
      hooks.warn(("git %s failed: %s"):format(table.concat(args, " "), vim.trim((tostring(stderr):match("[^\n]+")) or "")))
    end
    local ui = require("artifacts.ui")(cv, root)
    local draw, e = require("artifacts").compile(cv, ui, spec)
    if not draw then return add_err(e) end

    local total, clicked, n_clicks = 0, {}, 0
    for _, f in ipairs(M.frames) do
      cv:clear()
      cv.regions, cv.last, cv.frame = {}, f, f
      local t0 = vim.uv.hrtime()
      local ok, res = diag.call(draw, f)
      total = total + (vim.uv.hrtime() - t0)
      if not ok then return add_err(res, ("at %s, frame %d: "):format(size, f)) end
      require("artifacts.input").finish(cv)
      for _, r in ipairs(cv.regions) do
        local k = table.concat({ r.x, r.y, r.w, r.h, tostring(r.opts.label) }, ",")
        if r.opts.on_click and not clicked[k] and n_clicks < 300 then
          clicked[k], n_clicks = true, n_clicks + 1
          stubbed(function()
            local ok2, e2 = diag.call(r.opts.on_click, { canvas = cv, region = r, source = "mouse" })
            if not ok2 then add_err(e2, ("click on a region (%s): "):format(r.opts.label or ("x=" .. r.x .. " y=" .. r.y))) end
          end)
        end
      end
    end
    local avg = total / #M.frames / 1e6
    if avg > M.slow_ms then
      local line = type(spec.draw) == "function" and debug.getinfo(spec.draw, "S").linedefined or flow_line
      add("WARN", abs, line, ("draw takes %.0f ms per frame on average at %s (more than %d ms: load data in setup, keep draw cheap)")
        :format(avg, size, M.slow_ms))
    end
  end

  for _, s in ipairs(M.sizes) do
    local ok, e = pcall(run_size, s[1], s[2])
    if not ok then add("ERROR", abs, 1, "check itself failed: " .. tostring(e)) end
  end
  util.on_git_fail = real_on_git_fail
  return issues
end

-- ---------- reporting ----------
local function has_error(issues)
  for _, i in ipairs(issues) do
    if i.level == "ERROR" then return true end
  end
  return false
end

-- report lines of one file: the warnings, then the errors or `OK <file>`
function M.report_lines(path, issues)
  local abs = diag.normalize(vim.fn.fnamemodify(path, ":p"))
  local out = {}
  for _, level in ipairs({ "WARN", "ERROR" }) do
    for _, i in ipairs(issues) do
      if i.level == level then out[#out + 1] = ("%s %s:%d: %s"):format(level, i.file, i.line or 1, i.msg) end
    end
  end
  if not has_error(issues) then out[#out + 1] = "OK " .. abs end
  return out
end

-- command line: prints the report, returns the exit code (1 when a file has an ERROR)
function M.cli(files)
  if #files == 0 then
    io.stdout:write("usage: nvim --headless -l <config dir>/lua/artifacts/check.lua <artifact.lua> [more files]\n")
    return 2
  end
  local code = 0
  for _, f in ipairs(files) do
    local ok, issues = pcall(M.check_file, f)
    if not ok then issues = { { level = "ERROR", file = diag.normalize(vim.fn.fnamemodify(f, ":p")), line = 1, msg = "check failed: " .. tostring(issues) } } end
    for _, l in ipairs(M.report_lines(f, issues)) do io.stdout:write(l, "\n") end
    if has_error(issues) then code = 1 end
  end
  io.stdout:flush()
  return code
end

-- :ArtifactCheck [name|path]: the same report as a notification and in the quickfix list
function M.command(arg)
  arg = vim.trim(arg or "")
  local artifacts, paths = require("artifacts"), {}
  if arg == "" then
    for _, f in ipairs(vim.fn.glob(require("artifacts.util").root() .. "/.nvim/artifacts/*.lua", false, true)) do
      if vim.fn.fnamemodify(f, ":t"):sub(1, 1) ~= "." then paths[#paths + 1] = f end
    end
    if #paths == 0 then
      return vim.notify("No artifacts in .nvim/artifacts of this project: give a name or a path", vim.log.levels.WARN, { title = "Artifact check" })
    end
  else
    local p, err = artifacts.path_of(arg)
    if not p then return vim.notify(err, vim.log.levels.ERROR, { title = "Artifact check" }) end
    paths[1] = p
  end

  local lines, qf, errors, warns = {}, {}, 0, 0
  for _, p in ipairs(paths) do
    local issues = M.check_file(p)
    vim.list_extend(lines, M.report_lines(p, issues))
    for _, i in ipairs(issues) do
      if i.level == "ERROR" then errors = errors + 1 else warns = warns + 1 end
      qf[#qf + 1] = { filename = i.file, lnum = i.line or 1, text = i.msg, type = i.level == "ERROR" and "E" or "W" }
    end
  end
  local level = errors > 0 and vim.log.levels.ERROR or (warns > 0 and vim.log.levels.WARN or vim.log.levels.INFO)
  vim.notify(table.concat(lines, "\n"), level, { title = "Artifact check" })
  if #qf > 0 then
    vim.fn.setqflist({}, " ", { title = "Artifact check", items = qf })
    vim.cmd("copen")
  end
end

if is_script() then
  local files = {}
  for i = 1, #arg do files[i] = arg[i] end
  os.exit(M.cli(files))
end

return M
