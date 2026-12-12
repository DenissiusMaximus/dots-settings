-- F5: run the PROJECT the current file belongs to (not just the file).
--   .NET   : nearest .sln/.slnx -> its runnable project (Exe/Web/Worker, not libraries/tests)
--   Rust   : nearest Cargo.toml with a binary -> cargo run
--   Node/TS: nearest package.json -> script dev/start (npm/pnpm/yarn/bun by lockfile)
--   Python : project root (pyproject/requirements/.venv) -> manage.py / main.py / app.py / __main__ / script
--   Go, Makefile ("run" target), otherwise the file itself.
-- Shift+F5 stops, Space r c picks another target / your own command (remembered per project).
-- F5 again restarts (the old process tree is stopped first); F7 collapses / expands the output.
local M = {}
local uv = vim.uv or vim.loop
local state_file = vim.fn.stdpath("data") .. "/runner.json"

-- ---------- helpers ----------
local function read(path)
  local f = io.open(path, "r")
  if not f then return nil end
  local s = f:read("*a")
  f:close()
  return s
end
local function exists(p) return uv.fs_stat(p) ~= nil end
local function join(...) return table.concat({ ... }, "/") end
local function dirname(p) return vim.fs.dirname(p) end
local function glob(dir, pat) return vim.fn.glob(join(dir, pat), false, true) end
local function has(cmd) return vim.fn.executable(cmd) == 1 end

local function load_state()
  local ok, t = pcall(vim.json.decode, read(state_file) or "{}")
  return ok and type(t) == "table" and t or {}
end
local function save_state(t) vim.fn.writefile({ vim.json.encode(t) }, state_file) end

-- walk up from dir, return first dir where fn(dir) is truthy
local function up(dir, fn)
  for d in vim.fs.parents(join(dir, "x")) do
    local r = fn(d)
    if r then return d, r end
    if d == vim.env.HOME or d == "/" then break end
  end
end

-- ---------- .NET ----------
local function sln_projects(sln)
  local text, dir, out = read(sln) or "", dirname(sln), {}
  for p in text:gmatch('Project%("[^"]*"%)%s*=%s*"[^"]*",%s*"([^"]+%.[cf]sproj)"') do
    table.insert(out, vim.fs.normalize(join(dir, (p:gsub("\\", "/")))))
  end
  for p in text:gmatch('<Project%s+Path="([^"]+%.[cf]sproj)"') do -- .slnx
    table.insert(out, vim.fs.normalize(join(dir, (p:gsub("\\", "/")))))
  end
  return out
end

local function is_runnable_proj(proj)
  local x = read(proj)
  if not x then return false end
  if x:find("<IsTestProject>%s*true") or x:find('Include="Microsoft%.NET%.Test%.Sdk"') then return false end
  local otype = x:match("<OutputType>%s*(%w+)%s*</OutputType>")
  if otype then return otype == "Exe" or otype == "WinExe" end
  return x:find('Sdk="Microsoft%.NET%.Sdk%.Web') ~= nil or x:find('Sdk="Microsoft%.NET%.Sdk%.Worker') ~= nil
    or x:find('Sdk="Aspire%.AppHost') ~= nil
end

local function dotnet_target(file)
  local proj_dir = up(dirname(file), function(d) return #glob(d, "*.[cf]sproj") > 0 end)
  local own = proj_dir and glob(proj_dir, "*.[cf]sproj")[1]
  local sln_dir = up(proj_dir or dirname(file), function(d)
    return #glob(d, "*.sln") > 0 or #glob(d, "*.slnx") > 0
  end)
  if not own and not sln_dir then return nil end
  local sln = sln_dir and (glob(sln_dir, "*.sln")[1] or glob(sln_dir, "*.slnx")[1])
  local candidates = {}
  if sln then
    for _, p in ipairs(sln_projects(sln)) do
      if is_runnable_proj(p) then table.insert(candidates, p) end
    end
  elseif own and is_runnable_proj(own) then
    candidates = { own }
  end
  local root = sln_dir or proj_dir
  local function cmd(p) return { "dotnet", "run", "--project", p } end
  local names = vim.tbl_map(function(p) return vim.fn.fnamemodify(p, ":t:r") end, candidates)
  return {
    kind = ".NET",
    root = root,
    label = sln and vim.fn.fnamemodify(sln, ":t") or vim.fn.fnamemodify(own, ":t"),
    choices = vim.tbl_map(function(p) return { name = vim.fn.fnamemodify(p, ":t:r"), cmd = cmd(p) } end, candidates),
    -- several runnable projects: the one the file belongs to, if it is runnable
    prefer = own and vim.tbl_contains(candidates, vim.fs.normalize(own)) and vim.fn.fnamemodify(own, ":t:r") or nil,
    empty = "No runnable project in the solution (Exe / Web / Worker)",
    names = names,
  }
end

-- ---------- Rust ----------
local function rust_target(file)
  local crate = up(dirname(file), function(d) return exists(join(d, "Cargo.toml")) end)
  if not crate then return nil end
  local function has_bin(d)
    local t = read(join(d, "Cargo.toml")) or ""
    return exists(join(d, "src/main.rs")) or t:find("%[%[bin%]%]") or #glob(d, "src/bin/*.rs") > 0
  end
  if has_bin(crate) then
    return { kind = "Rust", root = crate, label = vim.fn.fnamemodify(crate, ":t"), choices = { { name = "cargo run", cmd = { "cargo", "run" } } } }
  end
  -- library crate: run a binary package of the workspace
  local ws = up(dirname(crate), function(d) return (read(join(d, "Cargo.toml")) or ""):find("%[workspace%]") end)
  local root = ws or crate
  local choices = {}
  local members = (read(join(root, "Cargo.toml")) or ""):match("members%s*=%s*(%b[])") or ""
  for m in members:gmatch('"([^"]+)"') do
    for _, d in ipairs(vim.fn.glob(join(root, m), false, true)) do
      local name = (read(join(d, "Cargo.toml")) or ""):match('%[package%][^%[]-name%s*=%s*"([^"]+)"')
      if name and has_bin(d) then table.insert(choices, { name = "cargo run -p " .. name, cmd = { "cargo", "run", "-p", name } }) end
    end
  end
  if #choices == 0 then choices = { { name = "cargo run", cmd = { "cargo", "run" } } } end
  return { kind = "Rust", root = root, label = vim.fn.fnamemodify(root, ":t"), choices = choices, ask = #choices > 1 }
end

-- ---------- Node / TypeScript ----------
local function node_target(file)
  local root = up(dirname(file), function(d) return exists(join(d, "package.json")) end)
  if not root then return nil end
  local ok, pkg = pcall(vim.json.decode, read(join(root, "package.json")) or "{}")
  local scripts = ok and type(pkg) == "table" and pkg.scripts or {}
  local pm = (exists(join(root, "pnpm-lock.yaml")) and "pnpm") or (exists(join(root, "yarn.lock")) and "yarn")
    or ((exists(join(root, "bun.lock")) or exists(join(root, "bun.lockb"))) and "bun") or "npm"
  local choices = {}
  for _, s in ipairs({ "dev", "start", "serve", "watch" }) do
    if scripts[s] then table.insert(choices, { name = pm .. " run " .. s, cmd = { pm, "run", s } }) end
  end
  for s in pairs(scripts) do
    if not vim.tbl_contains({ "dev", "start", "serve", "watch" }, s) then
      table.insert(choices, { name = pm .. " run " .. s, cmd = { pm, "run", s } })
    end
  end
  local main = ok and type(pkg) == "table" and pkg.main
  if main and exists(join(root, main)) then table.insert(choices, { name = "node " .. main, cmd = { "node", main } }) end
  table.insert(choices, { name = "this file only", cmd = { "node", file } })
  return { kind = "Node", root = root, label = (ok and pkg.name) or vim.fn.fnamemodify(root, ":t"), choices = choices }
end

-- ---------- Python ----------
local function python_target(file)
  local markers = { "pyproject.toml", "setup.py", "requirements.txt", "manage.py", ".venv", "venv", "uv.lock", "Pipfile" }
  local root = up(dirname(file), function(d)
    for _, m in ipairs(markers) do if exists(join(d, m)) then return true end end
  end)
  if not root then return nil end
  local py = (exists(join(root, ".venv/bin/python")) and join(root, ".venv/bin/python"))
    or (exists(join(root, "venv/bin/python")) and join(root, "venv/bin/python")) or "python3"
  local prefix = (exists(join(root, "uv.lock")) and has("uv")) and { "uv", "run" } or {}
  local function c(...) return vim.list_extend(vim.deepcopy(prefix), { ... }) end
  local P = #prefix > 0 and "python" or py
  local choices = {}
  if exists(join(root, "manage.py")) then table.insert(choices, { name = "Django runserver", cmd = c(P, "manage.py", "runserver") }) end
  for _, f in ipairs({ "main.py", "app.py", "run.py", "src/main.py" }) do
    if exists(join(root, f)) then table.insert(choices, { name = f, cmd = c(P, f) }) end
  end
  local pyproject = read(join(root, "pyproject.toml")) or ""
  local scripts = pyproject:match("%[project%.scripts%]([^%[]*)")
  if scripts then
    for name in scripts:gmatch("\n%s*([%w_%-]+)%s*=") do
      table.insert(choices, { name = "script " .. name, cmd = #prefix > 0 and c(name) or { join(root, ".venv/bin", name) } })
    end
  end
  for _, pkgmain in ipairs(glob(root, "*/__main__.py")) do
    local mod = vim.fn.fnamemodify(pkgmain, ":h:t")
    table.insert(choices, { name = "-m " .. mod, cmd = c(P, "-m", mod) })
  end
  table.insert(choices, { name = "this file only", cmd = c(P, file) })
  return { kind = "Python", root = root, label = vim.fn.fnamemodify(root, ":t"), choices = choices }
end

-- ---------- Go / Make ----------
local function go_target(file)
  local root = up(dirname(file), function(d) return exists(join(d, "go.mod")) end)
  if not root then return nil end
  return { kind = "Go", root = root, label = vim.fn.fnamemodify(root, ":t"), choices = { { name = "go run .", cmd = { "go", "run", "." } } } }
end
local function make_target(file)
  local root = up(dirname(file), function(d) return exists(join(d, "Makefile")) and (read(join(d, "Makefile")) or ""):find("\nrun:") end)
  if not root then return nil end
  return { kind = "Make", root = root, label = vim.fn.fnamemodify(root, ":t"), choices = { { name = "make run", cmd = { "make", "run" } } } }
end

-- ---------- single file fallback ----------
local single = {
  python = function(f) return { "python3", f } end,
  javascript = function(f) return { "node", f } end,
  typescript = function(f) return { "node", f } end,
  sh = function(f) return { "bash", f } end,
  bash = function(f) return { "bash", f } end,
  zsh = function(f) return { "zsh", f } end,
  fish = function(f) return { "fish", f } end,
  lua = function(f) return { "nvim", "-l", f } end,
  php = function(f) return { "php", f } end,
  c = function(f) return { "sh", "-c", ("cc %q -o /tmp/a.out && /tmp/a.out"):format(f) } end,
  cpp = function(f) return { "sh", "-c", ("c++ %q -o /tmp/a.out && /tmp/a.out"):format(f) } end,
  cs = function(f) return { "dotnet", "run", f } end, -- .NET 10 file-based apps
}

local by_ft = {
  cs = { dotnet_target }, fsharp = { dotnet_target }, razor = { dotnet_target }, xml = { dotnet_target },
  json = { dotnet_target, node_target, python_target },
  rust = { rust_target }, toml = { rust_target, python_target },
  javascript = { node_target }, typescript = { node_target }, javascriptreact = { node_target },
  typescriptreact = { node_target }, vue = { node_target }, svelte = { node_target },
  python = { python_target }, go = { go_target },
}

function M.detect(file, ft)
  file = file or vim.api.nvim_buf_get_name(0)
  ft = ft or vim.bo.filetype
  local order = by_ft[ft] or { dotnet_target, rust_target, node_target, python_target, go_target }
  for _, fn in ipairs(order) do
    local t = fn(file)
    if t then return t end
  end
  local t = make_target(file)
  if t then return t end
  if single[ft] then
    return { kind = "File", root = dirname(file), label = vim.fn.fnamemodify(file, ":t"), choices = { { name = "this file only", cmd = single[ft](file) } } }
  end
end

-- ---------- running ----------
-- One run terminal at the bottom. F7 collapses it to a thin bar (title + last output line)
-- or expands it again; a new run keeps whatever size you chose.
local term
local collapsed = false
local FULL, SMALL = 0.35, 2

local function alive(pid) return pid and vim.uv.kill(pid, 0) == 0 end

-- the whole process tree (dotnet run / npm / cargo start child processes that keep ports busy)
local function tree(pid, out)
  out = out or {}
  table.insert(out, pid)
  local ok, kids = pcall(vim.fn.systemlist, { "pgrep", "-P", tostring(pid) })
  if ok and vim.v.shell_error == 0 then
    for _, k in ipairs(kids) do
      local n = tonumber(k)
      if n then tree(n, out) end
    end
  end
  return out
end

function M.stop()
  if term and term:buf_valid() then
    local job = vim.b[term.buf].terminal_job_id
    local ok, pid = pcall(vim.fn.jobpid, job)
    local pids = ok and tree(pid) or {}
    for i = #pids, 1, -1 do pcall(vim.uv.kill, pids[i], "sigterm") end
    -- wait (max 3 s) until everything is gone, then force
    vim.wait(3000, function()
      for _, p in ipairs(pids) do if alive(p) then return false end end
      return true
    end, 50)
    for _, p in ipairs(pids) do if alive(p) then pcall(vim.uv.kill, p, "sigkill") end end
    if job then pcall(vim.fn.jobstop, job) end
    term:close()
  end
  term = nil
end

local function title(t, choice)
  return " ▶ " .. t.kind .. ": " .. choice.name .. "   F7 " .. (collapsed and "expand" or "collapse") .. " · Shift+F5 stop "
end

local function apply_size()
  if not (term and term:win_valid()) then return end
  vim.api.nvim_win_set_height(term.win, collapsed and SMALL or math.floor(vim.o.lines * FULL))
  vim.wo[term.win].winfixheight = true
  -- keep showing the newest output
  local buf = term.buf
  pcall(vim.api.nvim_win_set_cursor, term.win, { vim.api.nvim_buf_line_count(buf), 0 })
end

local last
local function launch(t, choice)
  M.stop()
  last = { t = t, choice = choice }
  local from = vim.api.nvim_get_current_win()
  term = Snacks.terminal(choice.cmd, {
    cwd = t.root,
    interactive = not collapsed,
    auto_close = false,
    win = {
      position = "bottom",
      height = collapsed and SMALL or FULL,
      title = title(t, choice),
      wo = { winfixheight = true },
    },
  })
  if collapsed then
    -- stay where you were; the bar follows the output
    vim.schedule(function()
      if vim.api.nvim_win_is_valid(from) then vim.api.nvim_set_current_win(from) end
      vim.cmd("stopinsert")
      apply_size()
    end)
  else
    vim.notify(("▶ %s · %s\n%s"):format(t.kind, t.label, table.concat(choice.cmd, " ")), vim.log.levels.INFO, { title = "Run" })
  end
  -- scroll the bar along with new output
  vim.api.nvim_create_autocmd("TextChangedT", {
    buffer = term.buf,
    callback = function()
      if collapsed and term and term:win_valid() and vim.api.nvim_get_current_win() ~= term.win then
        pcall(vim.api.nvim_win_set_cursor, term.win, { vim.api.nvim_buf_line_count(term.buf), 0 })
      end
    end,
  })
end

--- F7: collapse the run terminal to a bar / expand it back (or reopen it if it was closed)
function M.toggle()
  if not (term and term:buf_valid()) then
    return vim.notify("Nothing is running. F5 — run the project.", vim.log.levels.INFO)
  end
  collapsed = not collapsed
  if not term:win_valid() then term:show() end
  if last then
    pcall(function() term:set_title(title(last.t, last.choice)) end)
  end
  apply_size()
  if collapsed then
    if vim.api.nvim_get_current_win() == term.win then vim.cmd("stopinsert | wincmd p") end
  else
    vim.api.nvim_set_current_win(term.win)
  end
end

local function pick(t, cb)
  vim.ui.select(t.choices, {
    prompt = t.kind .. " · " .. t.label .. ": what to run?",
    format_item = function(c) return c.name .. "   " .. table.concat(c.cmd, " ") end,
  }, cb)
end

function M.run(opts)
  opts = opts or {}
  vim.cmd("silent! wall")
  local t = M.detect()
  if not t then
    return vim.notify("Nothing to run for this file. Space r c — set your own command.", vim.log.levels.WARN)
  end
  local st = load_state()
  local saved = st[t.root]
  if saved and saved.custom and not opts.choose then
    return launch(t, { name = "custom command", cmd = { vim.o.shell, "-c", saved.custom } })
  end
  if #t.choices == 0 then return vim.notify(t.empty or "Nothing to run", vim.log.levels.WARN) end
  if not opts.choose then
    if saved and saved.choice then
      for _, c in ipairs(t.choices) do
        if c.name == saved.choice then return launch(t, c) end
      end
    end
    if t.prefer then
      for _, c in ipairs(t.choices) do
        if c.name == t.prefer then return launch(t, c) end
      end
    end
    if #t.choices == 1 or (t.kind ~= ".NET" and not t.ask) then return launch(t, t.choices[1]) end
  end
  local choices = vim.deepcopy(t.choices)
  if opts.choose then table.insert(choices, { name = "✎ custom command…", cmd = {}, custom = true }) end
  pick(vim.tbl_extend("force", t, { choices = choices }), function(c)
    if not c then return end
    if c.custom then
      vim.ui.input({ prompt = "Command (runs in " .. vim.fn.fnamemodify(t.root, ":~") .. "): ", default = saved and saved.custom or "" }, function(cmd)
        if not cmd or cmd == "" then return end
        st[t.root] = { custom = cmd }
        save_state(st)
        launch(t, { name = "custom command", cmd = { vim.o.shell, "-c", cmd } })
      end)
      return
    end
    st[t.root] = { choice = c.name }
    save_state(st)
    launch(t, c)
  end)
end

return M
