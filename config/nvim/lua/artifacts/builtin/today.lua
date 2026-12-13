-- Built-in dashboard: what changed in the current git repo today (committed since midnight).
-- Clicking a file opens its diff since the start of the day, a commit column opens that commit (Diffview).
local EMPTY_TREE = "4b825dc642cb6eb9a060e54bf8d69288fbee4904"

local function load(ui)
  local d = { commits = {}, files = {}, list = {}, add = 0, del = 0, uncommitted = 0 }
  d.git = ui.git({ "rev-parse", "--is-inside-work-tree" }):match("true") ~= nil
  if not d.git then return d end
  local cur, files = nil, {}
  local out = ui.git({ "log", "--since=midnight", "--no-renames", "--numstat", "--format=@%H|%P|%ad|%s", "--date=format:%H:%M" })
  for line in out:gmatch("[^\r\n]+") do
    local hash, parents, time, subj = line:match("^@(%x+)|([%x ]*)|([^|]*)|(.*)$")
    if hash then
      -- parent = nil for the root commit
      cur = { hash = hash, parent = parents:match("%x+"), time = time, subj = subj, add = 0, del = 0 }
      table.insert(d.commits, 1, cur) -- oldest first
    elseif cur then
      local a, r, path = line:match("^(%S+)%s+(%S+)%s+(.+)$")
      if path then
        a, r = tonumber(a) or 0, tonumber(r) or 0 -- "-" for binary files
        local f = files[path] or { path = path, add = 0, del = 0 }
        files[path] = f
        f.add, f.del = f.add + a, f.del + r
        cur.add, cur.del = cur.add + a, cur.del + r
      end
    end
  end
  for _, f in pairs(files) do
    table.insert(d.list, f)
    d.add, d.del = d.add + f.add, d.del + f.del
  end
  table.sort(d.list, function(a, b)
    if a.add + a.del ~= b.add + b.del then return a.add + a.del > b.add + b.del end
    return a.path < b.path
  end)
  -- the state of the repo before the first commit of the day
  local first = d.commits[1]
  if first then d.base = first.parent or EMPTY_TREE end
  d.uncommitted = #vim.split(vim.trim(ui.git({ "status", "--porcelain" })), "\n", { trimempty = true })
  return d
end

-- Diffview command (a new tab); without Diffview the file itself is opened
local function diffview(ui, rev, file)
  if vim.fn.exists(":DiffviewOpen") ~= 2 then
    if file then ui.open(file) end
    return
  end
  local cwd = vim.fs.normalize(vim.fn.getcwd())
  local c = cwd == ui.root and "" or (" -C" .. vim.fn.fnameescape(ui.root))
  vim.cmd("DiffviewOpen " .. rev .. c .. (file and (" -- " .. vim.fn.fnameescape(file)) or ""))
end

local function file_diff(ui, d, f)
  return function() diffview(ui, d.base, f.path) end
end

local function commit_diff(ui, c)
  return function() diffview(ui, c.parent and (c.hash .. "^!") or (EMPTY_TREE .. ".." .. c.hash)) end
end

return {
  title = "Changes today",
  fps = 30,

  setup = function(ui)
    ui.state.d = load(ui)
  end,

  draw = function(ui, frame)
    local d, cv, p = ui.state.d, ui.canvas, ui.p
    ui.text({ x = 3, y = 1, text = "Changes today", color = "violet", bold = true })
    ui.text({ x = 18, y = 1, text = vim.fn.fnamemodify(ui.root, ":t"), color = "blue" })
    if not d.git then
      ui.text({ x = 3, y = 3, text = "The current directory is not a git repository.", color = "dim" })
      return false
    end
    if cv.h < 22 or cv.w < 50 then
      ui.text({ x = 3, y = 3, text = "The window is too small for this dashboard (50 x 22 at least).", color = "dim" })
      return false
    end
    if d.uncommitted > 0 then
      ui.text({ x = 3, y = 2, text = ("uncommitted: %d file%s"):format(d.uncommitted, d.uncommitted == 1 and "" or "s"), color = "yellow" })
    end

    local sw = math.max(14, math.min(22, math.floor((cv.w - 4 - 6) / 4)))
    local cards = {
      { "commits", #d.commits, "violet" }, { "files", #d.list, "blue" },
      { "lines added", d.add, "green" }, { "lines removed", d.del, "red" },
    }
    for i, c in ipairs(cards) do
      ui.stat({ x = 3 + (i - 1) * (sw + 2), y = 3, w = sw, label = c[1], value = c[2], color = c[3], frame = frame })
    end

    ui.text({ x = 3, y = 8, text = "Files (most changed first, click for the diff since this morning)", bold = true })
    local rows = {}
    for i, f in ipairs(d.list) do
      rows[i] = {
        label = f.path, dim = i > 3,
        segments = { { value = f.add, color = "green" }, { value = f.del, color = "red" } },
        text = { { "+" .. f.add, "green" }, { " " }, { "−" .. f.del, "red" } },
        hint = ("diff of %s since this morning   +%d −%d"):format(f.path, f.add, f.del),
        on_click = file_diff(ui, d, f),
      }
    end
    if #rows == 0 then
      ui.text({ x = 3, y = 10, text = "No commits in this repo today yet.", color = "dim" })
    else
      ui.bars({ x = 3, y = 9, w = cv.w - 4, rows = rows, max_rows = cv.h - 18, trunc = "start", frame = frame, delay = 0 })
    end

    ui.text({ x = 3, y = cv.h - 8, text = "Commits today (height = size, click for the commit)", bold = true })
    local items = {}
    local biggest = 1
    for _, c in ipairs(d.commits) do biggest = math.max(biggest, c.add + c.del) end
    for i, c in ipairs(d.commits) do
      local lvl = math.max(1, math.ceil((c.add + c.del) / biggest * 8))
      items[i] = {
        value = c.add + c.del, color = ui.mix(p.violet, p.yellow, lvl / 8),
        tip = ("%s  %s   +%d −%d"):format(c.time, c.subj, c.add, c.del),
        on_click = commit_diff(ui, c),
      }
    end
    ui.columns({ x = 3, y = cv.h - 7, w = cv.w - 4, h = 4, items = items, tip_y = cv.h - 2, frame = frame })
    ui.hint()
    return frame < 120
  end,
}
