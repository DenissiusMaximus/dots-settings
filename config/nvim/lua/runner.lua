-- F5: run the PROJECT the current file belongs to (not just the file).
--   .NET   : nearest .sln/.slnx -> its runnable project (Exe/Web/Worker, not libraries/tests)
--   Rust   : nearest Cargo.toml with a binary -> cargo run
--   Node/TS: nearest package.json -> script dev/start (npm/pnpm/yarn/bun by lockfile)
--   Python : project root (pyproject/requirements/.venv) -> manage.py / main.py / app.py / __main__ / script
--   Go, Makefile ("run" target), otherwise the file itself.
-- Shift+F5 stops, Space r c picks another target / your own command (remembered per project).
-- Runs happen in the single terminal panel (Ctrl+'); F5 again restarts; F7 collapses / expands it.
local M = {}
local uv = vim.uv or vim.loop
local state_file = vim.fn.stdpath("data") .. "/runner.json"
local WIN = vim.fn.has("win32") == 1
-- Windows: "python3" is only the Microsoft Store stub, and a venv keeps python in Scripts\
local PYTHON = WIN and "python" or "python3"
local VENV_BIN = WIN and "Scripts" or "bin"
local VENV_PY = VENV_BIN .. (WIN and "/python.exe" or "/python")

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
local HOME = vim.env.HOME and vim.fs.normalize(vim.env.HOME) -- C:\Users\x on Windows, parents() gives C:/Users/x
local function up(dir, fn)
  for d in vim.fs.parents(join(dir, "x")) do
    local r = fn(d)
    if r then return d, r end
    if d == HOME or d == "/" then break end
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
  local py = PYTHON
  for _, v in ipairs({ ".venv", "venv" }) do
    local exe = join(root, v, VENV_PY)
    if exists(exe) then py = exe break end
  end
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
      table.insert(choices, { name = "script " .. name, cmd = #prefix > 0 and c(name) or { join(root, ".venv", VENV_BIN, name) } })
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
-- C / C++: compile into a temp file and run it (Windows: clang from LLVM, there is no sh / cc)
local function compile_and_run(cc, f)
  local o = vim.fn.tempname() .. ".exe"
  if WIN then
    local function q(s) return "'" .. s:gsub("'", "''") .. "'" end
    return { vim.o.shell, "-NoProfile", "-Command", ("& %s %s -o %s; if ($?) { & %s }"):format(cc, q(f), q(o), q(o)) }
  end
  local q = vim.fn.shellescape
  return { "sh", "-c", ("%s %s -o %s && %s"):format(cc, q(f), q(o), q(o)) }
end

local single = {
  python = function(f) return { PYTHON, f } end,
  javascript = function(f) return { "node", f } end,
  typescript = function(f) return { "node", f } end,
  sh = function(f) return { "bash", f } end,
  bash = function(f) return { "bash", f } end,
  zsh = function(f) return { "zsh", f } end,
  fish = function(f) return { "fish", f } end,
  lua = function(f) return { "nvim", "-l", f } end,
  php = function(f) return { "php", f } end,
  c = function(f) return compile_and_run(WIN and "clang" or "cc", f) end,
  cpp = function(f) return compile_and_run(WIN and "clang++" or "c++", f) end,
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

-- ---------- the terminal panel ----------
-- ONE panel at the bottom with tabs, like VS Code:
--   Ctrl+'  show / focus / hide the panel      Ctrl+Shift+'  new terminal tab
--   F5      run the project in the "Run" tab (restarts the previous run)
--   F7      collapse the panel to a thin bar / expand it
--   Ctrl+PageDown / Ctrl+PageUp  next / previous tab, click a tab with the mouse, `exit` closes a tab
local P = { win = nil, tabs = {}, cur = 0, collapsed = false }
local FULL, SMALL = 0.3, 2
local running_label

local function alive(pid) return pid and uv.kill(pid, 0) == 0 end
-- the whole process tree under pid; built into nvim (no PowerShell / pgrep process per level)
local function children(pid, out)
  out = out or {}
  local ok, kids = pcall(vim.api.nvim_get_proc_children, pid)
  for _, n in ipairs(ok and kids or {}) do
    table.insert(out, n)
    children(n, out)
  end
  return out
end

local function win_ok() return P.win and vim.api.nvim_win_is_valid(P.win) end
local function code_win()
  local prev = vim.fn.win_getid(vim.fn.winnr("#"))
  for _, w in ipairs({ prev, unpack(vim.api.nvim_tabpage_list_wins(0)) }) do
    if w ~= 0 and vim.api.nvim_win_is_valid(w) and w ~= P.win and vim.api.nvim_win_get_config(w).relative == "" then
      local b = vim.api.nvim_win_get_buf(w)
      if vim.bo[b].buftype == "" then return w end
    end
  end
end
local function leave_panel()
  vim.cmd("stopinsert")
  local w = code_win()
  if w then vim.api.nvim_set_current_win(w) end
end
local function tab_index(kind)
  for i, t in ipairs(P.tabs) do if t.kind == kind then return i end end
end

function _G.RunnerTabClick(i, _, button)
  if i == 0 then return M.new_terminal() end
  if button == "m" then return M.close_tab(i) end
  M.select(i, true)
end

local function render()
  if not win_ok() then return end
  local parts = {}
  for i, t in ipairs(P.tabs) do
    local name = t.kind == "run" and (running_label and ("▶ " .. running_label) or "Run") or t.name
    local hl = i == P.cur and "%#TabLineSel#" or "%#TabLine#"
    table.insert(parts, ("%s%%%d@v:lua.RunnerTabClick@ %d: %s %%X"):format(hl, i, i, name))
  end
  table.insert(parts, "%#TabLine#%0@v:lua.RunnerTabClick@  +  %X%#TabLineFill#")
  local hint = "Ctrl+' hide · Ctrl+Shift+' new · F7 " .. (P.collapsed and "expand" or "collapse")
  if running_label then hint = hint .. " · Shift+F5 stop" end
  vim.wo[P.win].winbar = table.concat(parts) .. "%=%#Comment# " .. hint .. " "
end

local function scroll_end()
  if win_ok() then
    pcall(vim.api.nvim_win_set_cursor, P.win, { vim.api.nvim_buf_line_count(vim.api.nvim_win_get_buf(P.win)), 0 })
  end
end

local function apply_size()
  if not win_ok() then return end
  vim.api.nvim_win_set_height(P.win, P.collapsed and SMALL or math.floor(vim.o.lines * FULL))
  scroll_end()
end

local function open_win()
  if win_ok() then return end
  local from = vim.api.nvim_get_current_win()
  vim.cmd("botright split")
  P.win = vim.api.nvim_get_current_win()
  local wo = vim.wo[P.win]
  wo.winfixheight, wo.number, wo.relativenumber, wo.signcolumn = true, false, false, "no"
  wo.foldcolumn, wo.statuscolumn, wo.cursorline, wo.spell = "0", "", false, false
  if vim.api.nvim_win_is_valid(from) then vim.api.nvim_set_current_win(from) end
end

local function remove(buf)
  for i, t in ipairs(P.tabs) do
    if t.buf == buf then
      table.remove(P.tabs, i)
      if t.kind == "run" then running_label = nil end
      if #P.tabs == 0 then
        if win_ok() then pcall(vim.api.nvim_win_close, P.win, true) end
        P.win, P.cur = nil, 0
      else
        -- keep the same tab selected; if it was the closed one, take its right neighbour (or the last)
        if P.cur > i then P.cur = P.cur - 1 end
        P.cur = math.max(1, math.min(P.cur, #P.tabs))
        if win_ok() then vim.api.nvim_win_set_buf(P.win, P.tabs[P.cur].buf) end
      end
      vim.schedule(function() if vim.api.nvim_buf_is_valid(buf) then pcall(vim.api.nvim_buf_delete, buf, { force = true }) end end)
      render()
      return
    end
  end
end

local function add_tab(kind, cwd)
  open_win()
  local buf = vim.api.nvim_create_buf(false, true)
  vim.bo[buf].bufhidden = "hide"
  vim.api.nvim_win_set_buf(P.win, buf)
  local job
  vim.api.nvim_win_call(P.win, function()
    -- "-i" also keeps Neovim from deleting the buffer (and closing the panel) on `exit`: we handle that
    job = vim.fn.jobstart({ vim.o.shell, WIN and "-NoLogo" or "-i" }, {
      term = true,
      cwd = cwd,
      on_exit = function() vim.schedule(function() remove(buf) end) end,
    })
  end)
  vim.bo[buf].buflisted = false
  local n = 0
  for _, t in ipairs(P.tabs) do if t.kind == "shell" then n = n + 1 end end
  local name = kind == "run" and "Run" or (vim.fn.fnamemodify(vim.o.shell, ":t") .. (n > 0 and (" " .. (n + 1)) or ""))
  table.insert(P.tabs, { buf = buf, job = job, kind = kind, name = name })
  P.cur = #P.tabs
  -- follow the output while you are in the code
  vim.api.nvim_create_autocmd("TextChangedT", {
    buffer = buf,
    callback = function()
      if win_ok() and vim.api.nvim_win_get_buf(P.win) == buf and vim.api.nvim_get_current_win() ~= P.win then scroll_end() end
    end,
  })
  render()
  return P.cur
end

--- show the panel; focus = put the cursor (insert mode) in it
local function show(focus)
  if #P.tabs == 0 then add_tab("shell", LazyVim.root()) end
  open_win()
  vim.api.nvim_win_set_buf(P.win, P.tabs[P.cur].buf)
  render()
  apply_size()
  if focus and not P.collapsed then
    vim.api.nvim_set_current_win(P.win)
    vim.cmd("startinsert")
  elseif vim.api.nvim_get_current_win() == P.win then
    leave_panel()
  end
end

function M.select(i, focus)
  if not P.tabs[i] then return end
  P.cur = i
  show(focus ~= false)
end

function M.next_tab(d)
  if #P.tabs == 0 then return end
  M.select((P.cur - 1 + d) % #P.tabs + 1, true)
end

function M.close_tab(i)
  local t = P.tabs[i or P.cur]
  if t then pcall(vim.fn.jobstop, t.job) end
end

function M.new_terminal()
  local cwd = LazyVim.root()
  add_tab("shell", cwd)
  show(true)
end

--- Ctrl+': hidden → show and focus; shown but you are in the code → focus it; focused → hide
function M.panel_toggle()
  if win_ok() then
    if vim.api.nvim_get_current_win() == P.win then
      leave_panel()
      pcall(vim.api.nvim_win_close, P.win, true) -- fails only when it is the last window
      if not win_ok() then P.win = nil end
    else
      vim.api.nvim_set_current_win(P.win)
      vim.cmd("startinsert")
    end
  else
    show(true)
  end
end

--- Shift+F5: stop what runs in the Run tab (its shell stays)
function M.stop(quiet)
  local i = tab_index("run")
  if not i then return end
  local t = P.tabs[i]
  local ok, pid = pcall(vim.fn.jobpid, t.job)
  if not ok then return end
  local kids = children(pid)
  if #kids > 0 then
    pcall(vim.fn.chansend, t.job, "\003") -- Ctrl+C, like pressing it yourself
    local function gone() for _, p in ipairs(kids) do if alive(p) then return false end end return true end
    if not vim.wait(2000, gone, 50) then
      for i2 = #kids, 1, -1 do
        if alive(kids[i2]) then
          if WIN then vim.fn.system({ "taskkill", "/PID", tostring(kids[i2]), "/T", "/F" }) else pcall(uv.kill, kids[i2], "sigterm") end
        end
      end
      if not vim.wait(1500, gone, 50) then
        for _, p in ipairs(kids) do if alive(p) then pcall(uv.kill, p, "sigkill") end end
      end
    end
  end
  running_label = nil
  render()
  if not quiet and #kids > 0 then vim.notify("Stopped", vim.log.levels.INFO, { title = "Run" }) end
end

local function launch(t, choice)
  local i = tab_index("run")
  if i then M.stop(true) else i = add_tab("run", t.root) end
  P.cur = i
  local cmd = {}
  -- Windows: PowerShell syntax ('…' quoting, & to call); elsewhere POSIX-like shells (bash/zsh/fish)
  local function quote(a) return WIN and ("'" .. a:gsub("'", "''") .. "'") or vim.fn.shellescape(a) end
  for _, a in ipairs(choice.cmd) do table.insert(cmd, quote(a)) end
  running_label = t.kind .. ": " .. choice.name
  local line = WIN and ("Clear-Host; Set-Location -LiteralPath " .. quote(t.root) .. "; & " .. table.concat(cmd, " "))
    or ("clear; cd " .. quote(t.root) .. " && " .. table.concat(cmd, " "))
  vim.fn.chansend(P.tabs[i].job, line .. "\r")
  show(true)
end

--- F7: collapse the panel to a thin bar / expand it back
function M.toggle()
  P.collapsed = not P.collapsed
  show(not P.collapsed)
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
  local t
  if vim.bo.buftype ~= "" then
    local w = code_win()
    if w then
      local b = vim.api.nvim_win_get_buf(w)
      t = M.detect(vim.api.nvim_buf_get_name(b), vim.bo[b].filetype)
    end
  else
    t = M.detect()
  end
  if not t then
    return vim.notify("Nothing to run for this file. Space r c — set your own command.", vim.log.levels.WARN)
  end
  local st = load_state()
  local saved = st[t.root]
  if saved and saved.custom and not opts.choose then
    return launch(t, { name = "custom command", cmd = { vim.o.shell, WIN and "-Command" or "-c", saved.custom } })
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
        launch(t, { name = "custom command", cmd = { vim.o.shell, WIN and "-Command" or "-c", cmd } })
      end)
      return
    end
    st[t.root] = { choice = c.name }
    save_state(st)
    launch(t, c)
  end)
end

return M
