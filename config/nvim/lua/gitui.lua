-- Git like VS Code Source Control: commit with a message written by Claude, branches, push / pull
local M = {}

-- repo of the current file, else of the working folder; outside git a short note instead of an error
function M.root()
  local r = vim.fs.root(0, ".git") or vim.fs.root(vim.fn.getcwd(), ".git")
  if not r then vim.notify("Not a git repository", vim.log.levels.INFO, { title = "Git" }) end
  return r
end
local root = M.root

local function git(args, cwd, stdin)
  local r = vim.system(vim.list_extend({ "git" }, args), { cwd = cwd, text = true, stdin = stdin }):wait()
  return r.code == 0, vim.trim((r.stdout or "") .. (r.code ~= 0 and ("\n" .. (r.stderr or "")) or ""))
end

local function refresh()
  pcall(function() require("neo-tree.sources.manager").refresh("git_status") end)
  pcall(function() require("neo-tree.sources.manager").refresh("filesystem") end)
  vim.cmd("silent! checktime")
end

local function in_terminal(cmd, cwd, title)
  Snacks.terminal(cmd, { cwd = cwd, interactive = true, auto_close = false, win = { position = "float", width = 0.6, height = 0.4, title = " " .. title .. " " } })
end

function M.push()
  local cwd = root(); if not cwd then return end
  local ok = git({ "rev-parse", "--abbrev-ref", "--symbolic-full-name", "@{u}" }, cwd)
  in_terminal(ok and { "git", "push" } or { "git", "push", "-u", "origin", "HEAD" }, cwd, "git push")
end

function M.pull()
  local cwd = root(); if not cwd then return end
  in_terminal({ "git", "pull", "--ff-only" }, cwd, "git pull")
end

-- ---------- commit ----------
local function generate(cwd, diff, cb)
  local s = require("usersettings")
  if s.get("commit_ai") ~= "claude" or vim.fn.executable("claude") == 0 then return cb("") end
  local _, log = git({ "log", "-10", "--pretty=%s" }, cwd)
  local lang = s.get("commit_lang") == "uk" and "Ukrainian" or "English"
  local prompt = table.concat({
    "Write a git commit message for the staged diff given on stdin.",
    "Language: " .. lang .. ". Imperative mood. First line at most 72 characters, no trailing period.",
    "Add a short body (bullet points) only if the change is not obvious from the subject.",
    "Match the style of the recent commit subjects if they share one:",
    log ~= "" and log or "(no commits yet)",
    "Output only the commit message, no quotes, no code fences, no explanations.",
  }, "\n")
  if #diff > 80000 then diff = diff:sub(1, 80000) .. "\n[diff truncated]" end
  local note = vim.notify("Claude is writing the commit message…", vim.log.levels.INFO, { title = "Git", timeout = false })
  -- pcall: vim.system throws when claude is a .cmd shim (npm install on Windows) it cannot start
  local started = pcall(vim.system, { "claude", "-p", "--model", "haiku", prompt }, { cwd = cwd, stdin = diff, text = true }, vim.schedule_wrap(function(r)
    pcall(function() Snacks.notifier.hide(note) end)
    if r.code ~= 0 then
      vim.notify("Claude could not write the message:\n" .. (r.stderr or ""), vim.log.levels.WARN, { title = "Git" })
      return cb("")
    end
    cb(vim.trim((r.stdout or ""):gsub("^```%w*\n", ""):gsub("\n```$", "")))
  end))
  if not started then
    pcall(function() Snacks.notifier.hide(note) end)
    cb("")
  end
end

local function edit_message(cwd, msg, files)
  local lines = vim.split(msg, "\n")
  local win = Snacks.win({
    text = lines,
    width = 0.6, height = math.max(8, math.min(#lines + 6, 20)),
    border = "rounded", title = " Commit: " .. files .. " ",
    footer = " Ctrl+S — commit   Ctrl+P — commit & push   Esc — cancel ",
    footer_pos = "center",
    bo = { filetype = "gitcommit", modifiable = true, buftype = "nofile" },
    wo = { wrap = true, spell = false },
    enter = true,
  })
  local function commit(push)
    local text = table.concat(vim.api.nvim_buf_get_lines(win.buf, 0, -1, false), "\n")
    text = vim.trim(text)
    if text == "" then return vim.notify("Empty message — commit cancelled", vim.log.levels.WARN) end
    win:close()
    vim.cmd("stopinsert")
    local ok, out = git({ "commit", "-F", "-" }, cwd, text)
    vim.notify(out, ok and vim.log.levels.INFO or vim.log.levels.ERROR, { title = ok and "Committed" or "Commit failed" })
    refresh()
    -- marks of the committed files are dropped
    if ok then pcall(function() require("review").check(cwd) end) end
    if ok and push then M.push() end
  end
  for _, mode in ipairs({ "n", "i" }) do
    vim.keymap.set(mode, "<C-s>", function() commit(false) end, { buffer = win.buf })
    vim.keymap.set(mode, "<C-p>", function() commit(true) end, { buffer = win.buf })
    vim.keymap.set(mode, "<C-і>", function() commit(false) end, { buffer = win.buf })
    vim.keymap.set(mode, "<C-з>", function() commit(true) end, { buffer = win.buf })
  end
  vim.keymap.set("n", "<Esc>", function() win:close() end, { buffer = win.buf })
  vim.keymap.set("n", "q", function() win:close() end, { buffer = win.buf })
end

function M.commit()
  local cwd = root(); if not cwd then return end
  vim.cmd("silent! wall")
  local _, staged = git({ "diff", "--cached", "--name-only" }, cwd)
  local function go()
    local _, names = git({ "diff", "--cached", "--name-only" }, cwd)
    local list = vim.split(names, "\n", { trimempty = true })
    local n = #list
    -- review marks on the staged files: a reminder to look at them (never blocks the commit)
    pcall(function() require("review").commit_note(cwd, list) end)
    local _, diff = git({ "diff", "--cached" }, cwd)
    generate(cwd, diff, function(msg) edit_message(cwd, msg, n .. (n == 1 and " file" or " files")) end)
  end
  if staged == "" then
    local _, changes = git({ "status", "--porcelain" }, cwd)
    if changes == "" then return vim.notify("Nothing to commit", vim.log.levels.INFO, { title = "Git" }) end
    vim.ui.select({ "Stage all changes and commit", "Cancel (pick files in the Git panel)" }, { prompt = "Nothing is staged" }, function(c, i)
      if i ~= 1 then return end
      git({ "add", "-A" }, cwd)
      refresh()
      go()
    end)
  else
    go()
  end
end

-- ---------- branches ----------
function M.branches()
  local cwd = root(); if not cwd then return end
  local _, cur = git({ "branch", "--show-current" }, cwd)
  local _, out = git({ "for-each-ref", "--sort=-committerdate", "--format=%(refname:short)", "refs/heads", "refs/remotes" }, cwd)
  local items = { { name = "+ New branch…", new = true } }
  local seen = {}
  for b in out:gmatch("[^\n]+") do
    local short = b:gsub("^origin/", "")
    if not b:match("HEAD$") and not seen[short] and b ~= "origin" then
      seen[short] = true
      table.insert(items, { name = short, remote = b:match("^origin/") ~= nil, current = short == cur })
    end
  end
  vim.ui.select(items, {
    prompt = "Branch (current: " .. cur .. ")",
    format_item = function(i) return (i.current and "● " or "  ") .. i.name .. (i.remote and "  (origin)" or "") end,
  }, function(item)
    if not item then return end
    if item.new then
      vim.ui.input({ prompt = "New branch name: " }, function(name)
        if not name or name == "" then return end
        local ok, msg = git({ "switch", "-c", name }, cwd)
        vim.notify(ok and ("Created and switched to " .. name) or msg, ok and vim.log.levels.INFO or vim.log.levels.ERROR, { title = "Git" })
        refresh()
      end)
      return
    end
    local ok, msg = git({ "switch", item.name }, cwd)
    vim.notify(ok and ("Switched to " .. item.name) or msg, ok and vim.log.levels.INFO or vim.log.levels.ERROR, { title = "Git" })
    refresh()
  end)
end

function M.panel()
  if not root() then return end
  require("neo-tree.command").execute({ source = "git_status", position = "left", action = "focus" })
  -- git status is read asynchronously: move into the panel once it is there
  local tries = 0
  local function focus()
    tries = tries + 1
    for _, w in ipairs(vim.api.nvim_tabpage_list_wins(0)) do
      local b = vim.api.nvim_win_get_buf(w)
      if vim.b[b].neo_tree_source == "git_status" then return vim.api.nvim_set_current_win(w) end
    end
    if tries < 20 then vim.defer_fn(focus, 100) end
  end
  vim.defer_fn(focus, 50)
end

return M
