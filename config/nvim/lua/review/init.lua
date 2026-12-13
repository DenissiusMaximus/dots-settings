-- Review marks: the parts of a change an AI agent (or you) flagged as important, read from
-- <git root>/.nvim/review.json (format: REVIEW.md next to init.lua). Shown in diff views only
-- (optionally also in the editor); nothing is written into the source files.
-- Marks of files without uncommitted changes are dropped by themselves (after a commit).
local M = {}
local uv = vim.uv or vim.loop
local api = vim.api
local win32 = vim.fn.has("win32") == 1

-- Levels, most important first. A new level (e.g. "critical") = one more entry here.
--   label        section title in the diff file list
--   color        "auto" (a violet from the theme, see auto_color) or a fixed "#rrggbb"
--   sign         sign on the first marked line; stale = sign when the marked code is gone
--   enabled      false: the level is ignored completely
--   diff_section files with this level are listed once more in their own group on top of the diff file list
--   explorer     neo-tree Git tab: "none" | "mark" (sign next to the file) | "top" (sign + listed first)
--   editor       also show the marks in normal (non-diff) windows
--   diff_tint    stronger diff background on marked hunks (false: off); alphas of the diff colours
--   number       coloured bold line numbers on marked lines
--   note         the mark's note: "above" (lines above the mark, wrapped to the window) | "eol" (at the end of
--                its first line, cut at note_width characters) | false
--   float_on_hold the whole note pops up by itself when the cursor rests on a mark's first line (K always works)
--   tint         background of marked lines in normal windows (only with editor = true; false: off)
-- enabled / diff_section / explorer / editor can also be changed in Ctrl+, (Settings).
M.levels = {
  {
    name = "important", label = "Important", color = "auto", sign = "◆", stale = "◇",
    enabled = true, diff_section = true, explorer = "none", editor = false,
    diff_tint = { add = 0.40, delete = 0.42, change = 0.30, text = 0.55, context = 0.10 },
    number = true, note = "above", note_width = 50, float_on_hold = false, tint = false,
  },
}
M.default_level = "important" -- marks without "level"

local by_name = {}
for i, l in ipairs(M.levels) do
  l.rank = i
  l.hl = "Review" .. l.name:gsub("^%l", string.upper) -- highlight group prefix
  by_name[l.name] = l
end

-- level option, overridden in Ctrl+, (settings key review_<level>_<field>)
function M.opt(level, field)
  local v = require("usersettings").get("review_" .. level.name .. "_" .. field)
  if v == nil then return level[field] end
  return v
end
local opt = M.opt
local function on(level) return level and opt(level, "enabled") end

-- ---------- colours ----------
local function rgb(n) return { math.floor(n / 65536) % 256, math.floor(n / 256) % 256, n % 256 } end
local function hex(c) return string.format("#%02x%02x%02x", c[1], c[2], c[3]) end
local function parse_hex(s) return rgb(tonumber(s:sub(2), 16)) end
local function mix(fg, bg, a)
  local r = {}
  for i = 1, 3 do r[i] = math.max(0, math.min(255, math.floor(fg[i] * a + bg[i] * (1 - a) + 0.5))) end
  return r
end
local function lum(c)
  local t = {}
  for i = 1, 3 do
    local v = c[i] / 255
    t[i] = v <= 0.03928 and v / 12.92 or ((v + 0.055) / 1.055) ^ 2.4
  end
  return 0.2126 * t[1] + 0.7152 * t[2] + 0.0722 * t[3]
end
local function contrast(a, b)
  local x, y = lum(a), lum(b)
  return (math.max(x, y) + 0.05) / (math.min(x, y) + 0.05)
end
local function hue_chroma(c)
  local r, g, b = c[1] / 255, c[2] / 255, c[3] / 255
  local mx, mn = math.max(r, g, b), math.min(r, g, b)
  local d = mx - mn
  if d == 0 then return 0, 0 end
  local h
  if mx == r then h = ((g - b) / d) % 6 elseif mx == g then h = (b - r) / d + 2 else h = (r - g) / d + 4 end
  return h * 60, d -- hue in degrees, chroma 0..1 (how far from grey)
end
local function hl_color(name, key)
  local ok, h = pcall(api.nvim_get_hl, 0, { name = name, link = false })
  return ok and h[key or "fg"] and rgb(h[key or "fg"]) or nil
end

-- "auto": the theme's own violet / purple (keywords, constants…) when it has one, else a fixed violet.
-- Violet stays apart from the red / green diff colours, the yellow warnings and the blue gitsigns,
-- also for colour-blind eyes; it is lightened / darkened until it reads well on the background.
local function auto_color(bg, light)
  local best, dist, from
  for _, g in ipairs({ "@keyword", "Keyword", "Statement", "Conditional", "@keyword.function", "Constant",
    "Number", "Boolean", "@constant.builtin", "Special", "Type", "Function", "PreProc", "Include", "Title" }) do
    local c = hl_color(g)
    if c then
      local h, chroma = hue_chroma(c)
      if h >= 245 and h <= 320 and chroma >= 0.25 and math.abs(h - 280) < (dist or math.huge) then best, dist, from = c, math.abs(h - 280), g end
    end
  end
  local c = best or parse_hex(light and "#7c3aed" or "#b48cff")
  local toward = light and { 0, 0, 0 } or { 255, 255, 255 }
  for _ = 1, 10 do
    if contrast(c, bg) >= 4.5 then break end
    c = mix(toward, c, 0.12)
  end
  return c, from or "fallback"
end

function M.colors()
  local bg = hl_color("Normal", "bg") or parse_hex(vim.o.background == "light" and "#ffffff" or "#1e1e2e")
  local light = vim.o.background == "light"
  local red, green = parse_hex("#f14c4c"), parse_hex("#4ec96a") -- the diff colours of autocmds.lua
  local boost = light and 1.35 or 1 -- pale tints disappear on a light background
  local set = function(name, v) api.nvim_set_hl(0, name, v) end
  local comment = hl_color("Comment") or mix({ 128, 128, 128 }, bg, 1)
  for _, l in ipairs(M.levels) do
    local c, from = parse_hex(l.color ~= "auto" and l.color or "#000000"), "fixed"
    if l.color == "auto" then c, from = auto_color(bg, light) end
    l.rgb, l.color_from = c, from -- color_from: which theme colour was used (for checking themes)
    local p = l.hl
    set(p .. "Sign", { fg = hex(c) })
    set(p .. "Number", { fg = hex(c), bold = true })
    set(p .. "Name", { fg = hex(c), bold = true })
    set(p .. "Note", { fg = hex(mix(c, bg, 0.7)), italic = true })
    set(p .. "Stale", { fg = hex(comment) })
    set(p .. "StaleNote", { fg = hex(comment), italic = true })
    local a = l.diff_tint or {}
    local function tint(col, x) return x and { bg = hex(mix(col, bg, math.min(0.85, x * boost))) } or {} end
    set(p .. "DiffAdd", tint(green, a.add))
    set(p .. "DiffDelete", tint(red, a.delete))
    set(p .. "DiffChange", tint(red, a.change))
    set(p .. "DiffText", tint(red, a.text))
    set(p .. "DiffContext", tint(c, a.context))
    set(p .. "Tint", tint(c, l.tint or nil))
  end
end

-- ---------- review.json ----------
local cache = {} -- key(root) -> { root, file, stamp, checked, data, files, entries }

-- path key: forward slashes, case-insensitive on Windows
local function key(p)
  p = p:gsub("\\", "/"):gsub("^%./", "")
  return win32 and p:lower() or p
end
M.key = key
local function norm(p) return (vim.fs.normalize(p):gsub("/$", "")) end

-- path of a file relative to root, or nil when it is not inside
function M.rel(root, path)
  root, path = norm(root), norm(path)
  local kr, kp = key(root), key(path)
  if kp:sub(1, #kr + 1) == kr .. "/" then return path:sub(#root + 2) end
end

local function parse(c)
  local files, entries, nonote = {}, {}, 0
  for _, m in ipairs(type(c.data.marks) == "table" and c.data.marks or {}) do
    local level = type(m) == "table" and type(m.path) == "string" and by_name[m.level or M.default_level]
    if level then -- unknown levels are ignored
      local e = { mark = m, path = m.path, level = level, ranges = {}, whole = m.lines == nil,
        note = type(m.note) == "string" and m.note ~= "" and m.note or nil,
        text = type(m.text) == "string" and vim.trim(m.text) ~= "" and vim.trim(m.text) or nil }
      for _, r in ipairs(type(m.lines) == "table" and m.lines or {}) do
        local a, b
        if type(r) == "number" then a, b = r, r
        elseif type(r) == "table" and type(r[1]) == "number" then a, b = r[1], type(r[2]) == "number" and r[2] or r[1] end
        if a then table.insert(e.ranges, { math.max(1, math.floor(math.min(a, b))), math.max(1, math.floor(math.max(a, b))) }) end
      end
      table.sort(e.ranges, function(x, y) return x[1] < y[1] end)
      if e.whole or #e.ranges > 0 then
        if not e.note then nonote = nonote + 1 end
        local k = key(m.path)
        files[k] = files[k] or {}
        table.insert(files[k], e)
        table.insert(entries, e)
      end
    end
  end
  c.files, c.entries = files, entries
  return nonote
end

local function read(path)
  local f = io.open(path, "rb")
  if not f then return nil end
  local s = f:read("*a")
  f:close()
  return (s:gsub("^\239\187\191", "")) -- UTF-8 BOM
end

-- (re)read the file when it changed; true when the marks changed
local function load(c)
  local st = uv.fs_stat(c.file)
  local stamp = st and (st.mtime.sec .. "." .. st.mtime.nsec .. "." .. st.size) or "none"
  if stamp == c.stamp then return false end
  local had = c.data ~= nil
  c.stamp, c.data, c.files, c.entries = stamp, nil, {}, {}
  if not st then return had end
  local ok, data = pcall(vim.json.decode, read(c.file) or "", { luanil = { object = true, array = true } })
  if not ok or type(data) ~= "table" then
    vim.notify("Not valid JSON, marks ignored until it is fixed:\n" .. c.file, vim.log.levels.WARN, { title = "Review marks" })
    return had
  end
  c.data = data
  local nonote = parse(c)
  if nonote > 0 then
    vim.notify(("%d mark(s) without a note in %s"):format(nonote, c.file), vim.log.levels.WARN, { title = "Review marks" })
  end
  return true
end

-- JSON as people write it: one mark per line, known fields first, slashes not escaped
local function enc(v)
  if type(v) == "table" and vim.islist(v) and next(v) then
    return "[" .. table.concat(vim.tbl_map(enc, v), ", ") .. "]"
  end
  return (vim.json.encode(v):gsub("\\/", "/"))
end
local mark_order = { "path", "level", "lines", "text", "note" }
local function enc_mark(m)
  if type(m) ~= "table" then return enc(m) end
  local parts, seen = {}, {}
  for _, k in ipairs(mark_order) do
    if m[k] ~= nil then table.insert(parts, enc(k) .. ": " .. enc(m[k])); seen[k] = true end
  end
  local rest = vim.tbl_filter(function(k) return not seen[k] end, vim.tbl_keys(m))
  table.sort(rest)
  for _, k in ipairs(rest) do table.insert(parts, enc(k) .. ": " .. enc(m[k])) end
  return "{ " .. table.concat(parts, ", ") .. " }"
end

-- the file is open with unsaved changes: do not touch it
local function edited(c)
  for _, b in ipairs(api.nvim_list_bufs()) do
    if api.nvim_buf_is_loaded(b) and vim.bo[b].modified and key(norm(api.nvim_buf_get_name(b))) == key(c.file) then return true end
  end
end

local function write(c)
  local data, others = c.data, {}
  for k, v in pairs(data) do
    if k ~= "marks" and v ~= nil and not (type(v) == "table" and next(v) == nil) then table.insert(others, k) end
  end
  table.sort(others)
  if #data.marks == 0 and #others == 0 then
    os.remove(c.file)
  else
    local lines = { "{" }
    for _, k in ipairs(others) do table.insert(lines, ("  %s: %s,"):format(enc(k), enc(data[k]))) end
    table.insert(lines, '  "marks": [')
    for i, m in ipairs(data.marks) do table.insert(lines, "    " .. enc_mark(m) .. (i < #data.marks and "," or "")) end
    table.insert(lines, "  ]")
    table.insert(lines, "}")
    vim.fn.writefile(lines, c.file)
  end
  local st = uv.fs_stat(c.file)
  c.stamp = st and (st.mtime.sec .. "." .. st.mtime.nsec .. "." .. st.size) or "none"
end

-- files with uncommitted changes (staged, unstaged, untracked), or nil when git fails
local function changed_files(root)
  local ok, r = pcall(function()
    return vim.system({ "git", "status", "--porcelain", "-z", "--untracked-files=all" }, { cwd = root, text = true }):wait()
  end)
  if not ok or r.code ~= 0 then return nil end
  local set, toks, i = {}, vim.split(r.stdout or "", "\0", { plain = true }), 1
  while i <= #toks do
    local t = toks[i]
    if #t > 3 then
      set[key(t:sub(4))] = true
      if t:sub(1, 2):match("[RC]") then i = i + 1 end -- a rename is followed by the old path
    end
    i = i + 1
  end
  return set
end

-- drop marks of files that have no uncommitted changes any more (they were committed or reverted);
-- line numbers of the kept marks are updated from the buffers (marks move while you edit)
local function prune(c)
  local marks = c.data and c.data.marks
  if type(marks) ~= "table" or #marks == 0 or edited(c) then return false end
  local changed = changed_files(c.root)
  if not changed then return false end
  local keep = {}
  for _, m in ipairs(marks) do
    if not (type(m) == "table" and type(m.path) == "string") or changed[key(m.path)] then table.insert(keep, m) end
  end
  if #keep == #marks then return false end
  if package.loaded["review.buf"] then require("review.buf").store_positions(c) end
  c.data.marks = keep
  write(c)
  parse(c)
  return true
end

local function watch(c)
  if c.watcher then return end
  local dir = c.root .. "/.nvim"
  if not uv.fs_stat(dir) then return end
  local w, timer = uv.new_fs_event(), uv.new_timer()
  if not w then return end
  c.watcher = w
  -- an agent writing the file causes several events: react once, after it settled
  w:start(dir, {}, function()
    timer:stop()
    timer:start(300, 0, vim.schedule_wrap(function() M.check(c.root, false) end))
  end)
end

-- re-read (at most once a second unless forced) and prune; true when the marks changed.
-- mode: nil = throttled, "reload" = read now, "prune" = read now and ask git which files are committed
local function sync(c, mode)
  local now = uv.now()
  if not mode and c.checked and now - c.checked < 1000 then return false end
  c.checked = now
  local changed = load(c)
  if (changed or mode == "prune") and c.data then changed = prune(c) or changed end
  if c.data then watch(c) end
  return changed
end

-- marks of a repository: { root, files = { [key(path)] = { entry… } }, entries = { entry… }, data }
function M.get(root)
  root = norm(root)
  local k = key(root)
  local c = cache[k]
  if not c then
    c = { root = root, file = root .. "/.nvim/review.json", files = {}, entries = {} }
    cache[k] = c
  end
  -- found changed while drawing something: everything else draws again too
  if sync(c) then vim.schedule(function() M.refresh(c) end) end
  return c
end

-- the strongest enabled level of a file's marks (optionally only levels where opt(field) is truthy)
function M.file_level(c, path, field)
  local best
  for _, e in ipairs(c.files[key(path)] or {}) do
    if on(e.level) and (not field or opt(e.level, field)) and (not best or e.level.rank < best.rank) then best = e.level end
  end
  return best
end

local roots = {} -- folder -> git root (false: none)
function M.root_of(path)
  if roots[path] == nil then roots[path] = vim.fs.root(path, ".git") or false end
  return roots[path] or nil
end

-- ---------- showing ----------
-- everything that shows marks of this repository draws again
function M.refresh(c)
  if package.loaded["review.buf"] then require("review.buf").refresh(c) end
  if package.loaded["diffview"] then
    for _, view in ipairs(require("diffview.lib").views) do
      local p = view.panel
      local top = view.adapter and view.adapter.ctx and view.adapter.ctx.toplevel
      if p and p.files and p.files.working and p.render_data and top and key(norm(top)) == key(c.root) then
        pcall(function() p:update_components(); p:render(); p:redraw() end)
      end
    end
  end
  if package.loaded["neo-tree"] then
    pcall(function() require("neo-tree.sources.manager").refresh("git_status") end)
  end
  vim.cmd("redrawstatus!")
end

-- re-read now and prune (after a commit, on focus, after lazygit…); redraws when something changed.
-- prune = false: only re-read (the file itself changed)
function M.check(root, prune_)
  local c = M.get(root)
  if sync(c, prune_ == false and "reload" or "prune") then M.refresh(c) end
end
function M.check_all()
  roots = {}
  for _, c in pairs(cache) do M.check(c.root) end
end
-- settings changed in Ctrl+,
function M.refresh_all()
  for _, c in pairs(cache) do M.refresh(c) end
end

-- ---------- Ctrl+, ----------
function M.menu_items()
  local items = {}
  for _, l in ipairs(M.levels) do
    local p = "review_" .. l.name .. "_"
    vim.list_extend(items, {
      { key = p .. "enabled", default = l.enabled, label = "Review marks: " .. l.label },
      { key = p .. "diff_section", default = l.diff_section, label = "  " .. l.label .. " files on top of the diff list" },
      { key = p .. "editor", default = l.editor, label = "  " .. l.label .. " marks also in the editor" },
      { key = p .. "explorer", default = l.explorer, label = "  " .. l.label .. " in the explorer Git tab",
        values = { "none", "mark", "top" }, names = { none = "not shown", mark = "marked", top = "marked, listed first" } },
    })
  end
  return items
end

-- ---------- statusline, commit reminder, lists ----------
local function buf_root(buf)
  local name = api.nvim_buf_get_name(buf)
  local dir = (name ~= "" and vim.bo[buf].buftype == "") and vim.fs.dirname(name) or vim.fn.getcwd()
  return M.root_of(dir)
end

-- "◆ 7" when the repository of the current file has marks, "◆ 2/7" when 2 of them are in this file
function M.status()
  local buf = api.nvim_get_current_buf()
  local root = buf_root(buf)
  if not root then return "" end
  local c, n, here, top = M.get(root), 0, 0, nil
  local rel = vim.bo[buf].buftype == "" and M.rel(root, api.nvim_buf_get_name(buf))
  local mine = rel and c.files[key(rel)]
  for _, e in ipairs(c.entries) do
    if on(e.level) then
      n = n + 1
      if mine and vim.tbl_contains(mine, e) then here = here + 1 end
      if not top or e.level.rank < top.rank then top = e.level end
    end
  end
  M.status_level = top
  if n == 0 then return "" end
  return top.sign .. " " .. (here > 0 and (here .. "/") or "") .. n
end

-- staged files of a commit have marks: a reminder, never blocks the commit
function M.commit_note(root, files)
  local c, n = M.get(root), 0
  for _, f in ipairs(files) do
    for _, e in ipairs(c.files[key(f)] or {}) do
      if on(e.level) then n = n + 1 end
    end
  end
  if n > 0 then
    vim.notify(("◆ %d marked change%s in this commit — review them (Space g d)"):format(n, n == 1 and "" or "s"),
      vim.log.levels.WARN, { title = "Review marks" })
  end
end

-- all marks of the current repository: { file, lnum, level, note, rel }
local function list()
  local root = buf_root(api.nvim_get_current_buf())
  if not root then return {} end
  local c, out = M.get(root), {}
  local pos = package.loaded["review.buf"] and require("review.buf").positions or function() end
  for _, e in ipairs(c.entries) do
    if on(e.level) then
      local ranges = pos(e) or (e.whole and { { 1, 1 } } or e.ranges)
      for _, r in ipairs(ranges) do
        table.insert(out, { file = c.root .. "/" .. e.path, rel = e.path, lnum = r[1], level = e.level,
          note = (e.whole and "(whole file) " or "") .. (e.note or "(no note)") })
      end
    end
  end
  table.sort(out, function(a, b)
    if a.level.rank ~= b.level.rank then return a.level.rank < b.level.rank end
    if a.rel ~= b.rel then return a.rel < b.rel end
    return a.lnum < b.lnum
  end)
  return out
end
M.list = list

function M.picker()
  local items = {}
  for i, m in ipairs(list()) do
    table.insert(items, { idx = i, text = m.rel .. " " .. m.note, file = m.file, pos = { m.lnum, 0 }, m = m })
  end
  if #items == 0 then return vim.notify("No review marks in this repository", vim.log.levels.INFO, { title = "Review marks" }) end
  Snacks.picker({
    title = "Review marks",
    items = items,
    format = function(item)
      local m = item.m
      return { { m.level.sign .. " ", m.level.hl .. "Sign" }, { m.rel, "SnacksPickerFile" }, { ":" .. m.lnum .. "  ", "SnacksPickerDir" },
        { m.note, "Comment" } }
    end,
    preview = "file",
  })
end

function M.quickfix()
  local qf = {}
  for _, m in ipairs(list()) do
    table.insert(qf, { filename = m.file, lnum = m.lnum, text = m.level.label .. ": " .. m.note })
  end
  vim.fn.setqflist({}, " ", { title = "Review marks", items = qf })
  if #qf > 0 then vim.cmd("copen") else vim.notify("No review marks in this repository", vim.log.levels.INFO, { title = "Review marks" }) end
end

-- ---------- neo-tree Git tab ----------
-- neo-tree has no option for the order of one source: its Git tab sorting is wrapped once
local function patch_neotree()
  if M.neotree_patched then return end
  local ok, items = pcall(require, "neo-tree.sources.git_status.lib.items")
  if not ok or type(items.get_git_status) ~= "function" then return end
  M.neotree_patched = true
  local get = items.get_git_status
  items.get_git_status = function(state)
    local ok2, sort = pcall(M.git_sort, state)
    state.sort_function_override = ok2 and sort or nil
    return get(state)
  end
  -- the tab may already be drawn in the old order
  vim.schedule(function() pcall(function() require("neo-tree.sources.manager").refresh("git_status") end) end)
end

-- sign next to marked files (and folders holding them), shown with the git status on the right
function M.neotree_status(orig, config, node, state)
  patch_neotree()
  local r = orig(config, node, state)
  if node.type ~= "file" and node.type ~= "directory" then return r end
  local root = M.root_of(state.path)
  if not root or (node.type == "directory" and (type(r) ~= "table" or next(r) == nil)) then return r end
  local c, best = M.get(root), nil
  local rel = M.rel(root, node.path)
  if not rel then return r end
  local k = key(rel)
  for path in pairs(c.files) do
    if path == k or (node.type == "directory" and path:sub(1, #k + 1) == k .. "/") then
      local l = M.file_level(c, path, "explorer")
      if l and opt(l, "explorer") ~= "none" and (not best or l.rank < best.rank) then best = l end
    end
  end
  if not best then return r end
  local list_ = (type(r) == "table" and r.text) and { r } or (type(r) == "table" and r or {})
  table.insert(list_, 1, { text = best.sign .. " ", highlight = best.hl .. "Sign" })
  return list_
end

-- "top": marked files (and their folders) first in the Git tab; nil = neo-tree's usual order
function M.git_sort(state)
  local root = state and state.path and M.root_of(state.path)
  if not root then return nil end
  local c, ranks = M.get(root), {}
  for path in pairs(c.files) do
    local l = M.file_level(c, path, "explorer")
    if l and opt(l, "explorer") == "top" then
      local p = path
      while p and p ~= "" and p ~= "." do
        ranks[p] = math.min(ranks[p] or math.huge, l.rank)
        p = p:match("^(.*)/[^/]*$")
      end
    end
  end
  if next(ranks) == nil then return nil end
  local ci = require("neo-tree").config.sort_case_insensitive
  local function rank(item) return ranks[key(M.rel(root, item.path) or "")] or math.huge end
  return function(a, b)
    local ra, rb = rank(a), rank(b)
    if ra ~= rb then return ra < rb end
    if a.type ~= b.type then return a.type < b.type end
    if ci then return a.path:lower() < b.path:lower() end
    return a.path < b.path
  end
end

-- ---------- setup (once, on the first require) ----------
M.colors()
local group = api.nvim_create_augroup("review_marks", { clear = true })
api.nvim_create_autocmd("ColorScheme", { group = group, callback = function() vim.schedule(function() M.colors(); M.refresh_all() end) end })
-- commits / reverts made elsewhere (terminal, lazygit, another app) drop the marks of committed files
api.nvim_create_autocmd({ "FocusGained", "TermClose" }, { group = group, callback = function() vim.schedule(M.check_all) end })
api.nvim_create_autocmd("BufWritePost", {
  group = group,
  callback = function(ev)
    local name = norm(api.nvim_buf_get_name(ev.buf))
    if name:match("/%.nvim/review%.json$") then M.check(name:gsub("/%.nvim/review%.json$", ""), false) end
  end,
})
api.nvim_create_autocmd("DirChanged", { group = group, callback = function() roots = {} end })
return M
