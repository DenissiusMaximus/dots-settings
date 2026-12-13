-- Review marks in buffers: sign, line numbers and note on marked lines, a stronger diff background on
-- marked hunks (both sides of the diff), ]r / [r, K on a marked line. See review/init.lua.
local review = require("review")
local api = vim.api
local M = {}

local ns_track = api.nvim_create_namespace("review_track") -- invisible ranges that move with edits
local ns_diff = api.nvim_create_namespace("review_diff")   -- decorations shown in diff windows only
local ns_edit = api.nvim_create_namespace("review_edit")   -- … in normal windows (levels with editor = true)
local ns_tint = api.nvim_create_namespace("review_tint")   -- backgrounds, drawn per window
local ns_lines = api.nvim_create_namespace("review_lines") -- notes above the code in diff windows + blank lines opposite
local scoped = api.nvim__ns_set ~= nil -- window-scoped namespaces (nvim 0.11+); without: marks show everywhere
local states = {} -- buf -> { c, rel, marks = { { entry, ids, stale } } }
local have = { diff = false, edit = false } -- are there diff / normal windows to draw into

local function trim(s) return vim.trim(s or "") end

-- the line of a mark's "text" near its stored position (the code moved), nil when it is gone
local function relocate(buf, row, text)
  local n = api.nvim_buf_line_count(buf)
  local function at(r)
    if r < 0 or r >= n then return false end
    return (api.nvim_buf_get_lines(buf, r, r + 1, false)[1] or ""):find(text, 1, true) ~= nil
  end
  for d = 0, 50 do
    if at(row + d) then return row + d end
    if d > 0 and at(row - d) then return row - d end
  end
end

-- current ranges of a mark (1-based lines) from its live extmarks, nil when no buffer tracks it
function M.positions(e)
  for buf, ids in pairs(e.live or {}) do
    if states[buf] and api.nvim_buf_is_valid(buf) and not ids.stale then
      local out = {}
      for _, id in ipairs(ids) do
        local m = api.nvim_buf_get_extmark_by_id(buf, ns_track, id, { details = true })
        if m[1] then table.insert(out, { m[1] + 1, (m[3].end_row or m[1]) + 1 }) end
      end
      return out
    end
  end
end

-- before review.json is rewritten: marks keep the lines they moved to while you edited
function M.store_positions(c)
  for _, e in ipairs(c.entries) do
    local pos = not e.whole and M.positions(e)
    if pos and #pos > 0 then
      e.mark.lines = vim.tbl_map(function(r) return r[1] == r[2] and r[1] or { r[1], r[2] } end, pos)
      for buf in pairs(e.live) do
        if api.nvim_buf_is_valid(buf) then
          e.mark.text = trim(api.nvim_buf_get_lines(buf, pos[1][1] - 1, pos[1][1], false)[1])
          if e.mark.text == "" then e.mark.text = nil end
          break
        end
      end
    end
  end
end

local function short(s, n)
  return vim.fn.strchars(s) > n and (vim.fn.strcharpart(s, 0, n - 1) .. "…") or s
end

local function note_text(mk)
  local e = mk.entry
  local note = e.note or "(no note)"
  if e.whole then note = "whole file: " .. note end
  if mk.stale then note = "(outdated) " .. note end
  return note
end

-- the note as virtual lines above the code: the sign, then the text word-wrapped to the window width
-- (virtual lines never wrap by themselves)
local function note_lines(mk, width)
  local l = mk.entry.level
  local sign = mk.stale and l.stale or l.sign
  local hs, hn = l.hl .. (mk.stale and "Stale" or "Sign"), l.hl .. (mk.stale and "StaleNote" or "Note")
  local indent = string.rep(" ", vim.fn.strdisplaywidth(sign) + 1)
  width = math.max(20, width - #indent - 1)
  local out, cur = {}, ""
  for _, para in ipairs(vim.split(note_text(mk), "\n")) do
    for word in para:gmatch("%S+") do
      local try = cur == "" and word or (cur .. " " .. word)
      if cur ~= "" and vim.fn.strdisplaywidth(try) > width then
        table.insert(out, cur)
        cur = word
      else
        cur = try
      end
    end
    table.insert(out, cur)
    cur = ""
  end
  local vl = {}
  for i, t in ipairs(out) do
    table.insert(vl, { { i == 1 and sign .. " " or indent, i == 1 and hs or hn }, { t, hn } })
  end
  return vl
end

-- text width of a window (without number / sign columns)
local function text_width(w)
  local info = vim.fn.getwininfo(w)[1]
  return info and (info.width - info.textoff) or vim.o.columns
end

-- signs, numbers and notes from the tracked ranges, into the diff / editor namespaces.
-- Notes "above" in diff windows are placed by layout() (they need both sides of the diff)
local function draw(buf)
  api.nvim_buf_clear_namespace(buf, ns_diff, 0, -1)
  api.nvim_buf_clear_namespace(buf, ns_edit, 0, -1)
  local st = states[buf]
  if not st then return end
  for _, mk in ipairs(st.marks) do
    local l, e = mk.entry.level, mk.entry
    local targets = {}
    if have.diff or not scoped then table.insert(targets, ns_diff) end
    if scoped and have.edit and review.opt(l, "editor") then table.insert(targets, ns_edit) end
    for _, ns in ipairs(targets) do
      for i, id in ipairs(mk.ids) do
        local m = api.nvim_buf_get_extmark_by_id(buf, ns_track, id, { details = true })
        if m[1] then
          local opts = { priority = 20, sign_text = mk.stale and l.stale or l.sign, sign_hl_group = l.hl .. (mk.stale and "Stale" or "Sign") }
          if l.number and not mk.stale and not e.whole then
            opts.end_row, opts.end_col, opts.number_hl_group = m[3].end_row or m[1], 0, l.hl .. "Number"
          end
          if i == 1 and l.note == "eol" then
            opts.virt_text = { { "  " .. (mk.stale and l.stale or l.sign) .. " " .. short(note_text(mk), l.note_width), l.hl .. (mk.stale and "StaleNote" or "Note") } }
            opts.virt_text_pos, opts.hl_mode = "eol", "combine"
          elseif i == 1 and l.note == "above" and ns == ns_edit then
            local w = vim.iter(vim.fn.win_findbuf(buf)):find(function(x) return not vim.wo[x].diff end)
            opts.virt_lines, opts.virt_lines_above = note_lines(mk, w and text_width(w) or vim.o.columns), true
          end
          pcall(api.nvim_buf_set_extmark, buf, ns, m[1], 0, opts)
        end
      end
    end
  end
end

local function detach(buf)
  local st = states[buf]
  if st then
    for _, mk in ipairs(st.marks) do if mk.entry.live then mk.entry.live[buf] = nil end end
  end
  states[buf] = nil
  if api.nvim_buf_is_valid(buf) then
    for _, ns in ipairs({ ns_track, ns_diff, ns_edit, ns_lines }) do api.nvim_buf_clear_namespace(buf, ns, 0, -1) end
  end
end

-- (re)place the marks of file rel of repository c into the buffer
local function build(buf, c, rel)
  detach(buf)
  local entries = c.files[review.key(rel)]
  if not entries then return end
  local n = api.nvim_buf_line_count(buf)
  local st = { c = c, rel = rel, stamp = c.stamp, marks = {} }
  for _, e in ipairs(entries) do
    local mk = { entry = e, ids = {} }
    local ranges = e.whole and { { 1, 1 } } or e.ranges
    local shift = 0
    if not e.whole and e.text then
      local r = relocate(buf, ranges[1][1] - 1, e.text)
      if r then shift = r - (ranges[1][1] - 1) else mk.stale = true end
    end
    if not e.whole and ranges[1][1] + shift > n then mk.stale = true end
    for i, r in ipairs(ranges) do
      if mk.stale and i > 1 then break end -- outdated: only the note at the old place
      local a = math.max(0, math.min(n - 1, r[1] - 1 + shift))
      local b = math.max(a, math.min(n - 1, r[2] - 1 + shift))
      table.insert(mk.ids, api.nvim_buf_set_extmark(buf, ns_track, a, 0, { end_row = b, end_col = 0 }))
    end
    mk.ids.stale = mk.stale
    e.live = e.live or {}
    e.live[buf] = mk.ids
    table.insert(st.marks, mk)
  end
  states[buf] = st
  draw(buf)
  M.map_k(buf)
  M.relayout()
end

-- normal file buffers; force: place the marks again even if the buffer has them (file re-read)
function M.attach(buf, force)
  if not api.nvim_buf_is_valid(buf) or vim.bo[buf].buftype ~= "" then return end
  local name = api.nvim_buf_get_name(buf)
  local root = name ~= "" and review.root_of(vim.fs.dirname(name))
  local rel = root and review.rel(root, name)
  if not rel then return detach(buf) end
  local c = review.get(root)
  local st = states[buf]
  -- already placed from the same review.json: keep them, they have moved with your edits
  if not force and st and st.c == c and st.stamp == c.stamp then return end
  if not force and not st and not c.files[review.key(rel)] then return end
  build(buf, c, rel)
end

-- diffview's own buffers (the staged version on the right side), from its diff_buf_read hook
function M.attach_diff(buf, ctx)
  if not (ctx and ctx.symbol == "b") then return end
  local gitdir, rel = api.nvim_buf_get_name(buf):gsub("\\", "/"):match("^diffview://(.-/%.git)/:%d+:/(.+)$")
  if not gitdir then return end
  local root = gitdir:gsub("/%.git$", "")
  build(buf, review.get(root), rel)
  if states[buf] then states[buf].diff_root = root end
end

-- marks of repository c changed: redraw its buffers (and pick up files that got marks)
function M.refresh(c)
  for _, buf in ipairs(api.nvim_list_bufs()) do
    if api.nvim_buf_is_loaded(buf) then
      local st = states[buf]
      if st and st.diff_root then
        if st.c == c then build(buf, c, st.rel) end
      elseif vim.bo[buf].buftype == "" then
        M.attach(buf, true)
      end
    end
  end
  M.gen = (M.gen or 0) + 1
  M.relayout()
end

-- ---------- which windows show what ----------
local function update_scope()
  if not scoped then return end
  local diff, edit = {}, {}
  for _, w in ipairs(api.nvim_list_wins()) do
    if api.nvim_win_get_config(w).relative == "" then table.insert(vim.wo[w].diff and diff or edit, w) end
  end
  -- an empty list would mean "all windows": then nothing is drawn into that namespace
  if #diff > 0 then api.nvim__ns_set(ns_diff, { wins = diff }) end
  if #edit > 0 then api.nvim__ns_set(ns_edit, { wins = edit }) end
  local h = { diff = #diff > 0, edit = #edit > 0 }
  if h.diff ~= have.diff or h.edit ~= have.edit then
    have = h
    for buf in pairs(states) do if api.nvim_buf_is_valid(buf) then draw(buf) end end
  end
  M.relayout()
end

-- ---------- diff backgrounds ----------
-- In a diff the marked lines' hunks get a stronger background on both sides: lines of the two windows are
-- matched through the filler lines ("virtual rows"), so it is exactly what the diff shows.
local kinds = {} -- highlight id -> "add" | "change"
local function kind_of(id)
  if id == 0 then return nil end
  if kinds[id] == nil then
    local n = vim.fn.synIDattr(id, "name")
    kinds[id] = (n == "DiffAdd" and "add") or ((n == "DiffChange" or n:match("^DiffText")) and "change") or false
  end
  return kinds[id] or nil
end

local function scan(w)
  return api.nvim_win_call(w, function()
    local n = api.nvim_buf_line_count(0)
    local kind, vrow, fill, v = {}, {}, {}, 0
    for l = 1, n do
      fill[l] = vim.fn.diff_filler(l)
      v = v + fill[l] + 1
      vrow[l] = v
      kind[l] = kind_of(vim.fn.diff_hlID(l, 1))
    end
    return { n = n, kind = kind, vrow = vrow, fill = fill, tail = vim.fn.diff_filler(n + 1) }
  end)
end

-- ---------- notes above the code in diffs ----------
-- Virtual lines are not part of the diff, so the other side gets as many blank virtual lines at the
-- matching place. Virtual lines above a line are drawn above its filler lines; the note goes above
-- the nearest line (going up from the mark) where both sides start a row together, and the blanks
-- above the line of the other side that starts there.
local laid = {} -- buffers with note / blank lines
local function layout()
  for b in pairs(laid) do if api.nvim_buf_is_valid(b) then api.nvim_buf_clear_namespace(b, ns_lines, 0, -1) end end
  laid = {}
  if scoped then
    local wins = vim.tbl_filter(function(w) return api.nvim_win_get_config(w).relative == "" and vim.wo[w].diff end, api.nvim_list_wins())
    if #wins == 0 then return end
    api.nvim__ns_set(ns_lines, { wins = wins })
  end
  for _, tab in ipairs(api.nvim_list_tabpages()) do
    local wins = vim.tbl_filter(function(w) return vim.wo[w].diff end, api.nvim_tabpage_list_wins(tab))
    for _, w in ipairs(wins) do
      local b = api.nvim_win_get_buf(w)
      local st, info = states[b], nil
      local other = #wins == 2 and (wins[1] == w and wins[2] or wins[1]) or nil
      -- K shows the note on both sides of the diff
      if st and other and not vim.b[api.nvim_win_get_buf(other)].review_k then M.map_k(api.nvim_win_get_buf(other)) end
      for _, mk in ipairs(st and st.marks or {}) do
        local l = mk.entry.level
        local m = mk.ids[1] and api.nvim_buf_get_extmark_by_id(b, ns_track, mk.ids[1], {})
        if l.note == "above" and review.opt(l, "enabled") and m and m[1] then
          local vl, row = note_lines(mk, text_width(w)), m[1]
          if other then
            info = info or { mine = scan(w), other = scan(other) }
            local d, o, starts = info.mine, info.other, {}
            for x = 1, o.n do starts[o.vrow[x] - o.fill[x]] = x end
            local r = row + 1
            while r > 1 and not starts[d.vrow[r] - d.fill[r]] do r = r - 1 end
            local ol = starts[d.vrow[r] - d.fill[r]]
            row = r - 1
            if ol then
              local ob = api.nvim_win_get_buf(other)
              local blank = {}
              for _ = 1, #vl do table.insert(blank, { { "", "" } }) end
              pcall(api.nvim_buf_set_extmark, ob, ns_lines, ol - 1, 0, { virt_lines = blank, virt_lines_above = true })
              laid[ob] = true
            end
          end
          pcall(api.nvim_buf_set_extmark, b, ns_lines, row, 0, { virt_lines = vl, virt_lines_above = true })
          laid[b] = true
        end
      end
    end
  end
end

-- once per event loop turn, after the windows have settled
local pending = false
function M.relayout()
  if pending then return end
  pending = true
  vim.schedule(function()
    pending = false
    local ok, err = pcall(layout)
    if not ok then vim.notify_once("review marks: " .. tostring(err), vim.log.levels.DEBUG) end
  end)
end

local plans = {} -- tab -> { key, rows = { [win] = { [row] = { level, kind, mk } } } }
local function plan(win)
  local tab = api.nvim_win_get_tabpage(win)
  local wins, key, marked = {}, { M.gen or 0 }, false
  for _, w in ipairs(api.nvim_tabpage_list_wins(tab)) do
    if vim.wo[w].diff then
      local b = api.nvim_win_get_buf(w)
      table.insert(wins, w)
      table.insert(key, w .. ":" .. b .. ":" .. api.nvim_buf_get_changedtick(b))
      marked = marked or states[b] ~= nil
    end
  end
  if not marked then return nil end
  key = table.concat(key, ",")
  local p = plans[tab]
  if p and p.key == key then return p end
  p = { key = key, rows = {} }
  plans[tab] = p
  local info, hunk_level = {}, {}
  for _, w in ipairs(wins) do info[w] = scan(w) end
  -- hunks touched by a marked range (on the side that has the marks)
  for _, w in ipairs(wins) do
    local st, d = states[api.nvim_win_get_buf(w)], info[w]
    if st then
      local hunks, cur = {}, nil
      local function add(v, b_line)
        if cur and v == cur[2] + 1 then cur[2] = v else cur = { v, v, false }; table.insert(hunks, cur) end
        cur[3] = cur[3] or b_line
      end
      for l = 1, d.n do
        for v = d.vrow[l] - d.fill[l], d.vrow[l] - 1 do add(v, false) end
        if d.kind[l] then add(d.vrow[l], true) end
      end
      for v = d.vrow[d.n] + 1, d.vrow[d.n] + d.tail do add(v, false) end
      p.rows[w] = p.rows[w] or {}
      for _, mk in ipairs(st.marks) do
        local l = mk.entry.level
        if not mk.stale and not mk.entry.whole and review.opt(l, "enabled") and l.diff_tint then
          for _, id in ipairs(mk.ids) do
            local m = api.nvim_buf_get_extmark_by_id(api.nvim_win_get_buf(w), ns_track, id, { details = true })
            local a, b = m[1] and m[1] + 1, m[1] and (m[3].end_row or m[1]) + 1
            for line = a or 1, b or 0 do
              local v = d.vrow[line]
              for _, h in ipairs(hunks) do
                -- a deletion has no lines on this side: a mark right next to it counts
                if v and ((v >= h[1] and v <= h[2]) or (not h[3] and (v == h[1] - 1 or v == h[2] + 1))) then
                  for x = h[1], h[2] do
                    local old = hunk_level[x]
                    if not old or l.rank < old.level.rank then hunk_level[x] = { level = l, mk = mk } end
                  end
                end
              end
              if not d.kind[line] then p.rows[w][line - 1] = { level = l, kind = "context", mk = mk } end
            end
          end
        end
      end
    end
  end
  -- every diff window: its lines inside marked hunks
  for _, w in ipairs(wins) do
    local d, mine = info[w], states[api.nvim_win_get_buf(w)] ~= nil
    p.rows[w] = p.rows[w] or {}
    for l = 1, d.n do
      local h = d.kind[l] and hunk_level[d.vrow[l]]
      if h then
        -- a line that only the old side has is a deleted line
        p.rows[w][l - 1] = { level = h.level, mk = h.mk, kind = (not mine and d.kind[l] == "add") and "delete" or d.kind[l] }
      end
    end
  end
  return p
end

-- changed words inside a changed line keep their stronger colour: { { from, to } } byte columns
local function text_parts(win, row, line)
  if #line > 1000 then return {} end
  return api.nvim_win_call(win, function()
    local parts, start = {}, nil
    for col = 1, #line + 1 do
      local id = col <= #line and vim.fn.diff_hlID(row + 1, col) or 0
      local t = id ~= 0 and vim.fn.synIDattr(id, "name"):match("^DiffText") ~= nil
      if t and not start then start = col - 1 end
      if not t and start then table.insert(parts, { start, col - 1 }); start = nil end
    end
    return parts
  end)
end

local drawing = {} -- win -> rows being drawn now
local suffix = { add = "DiffAdd", delete = "DiffDelete", change = "DiffChange", context = "DiffContext" }
api.nvim_set_decoration_provider(ns_tint, {
  on_win = function(_, win, buf)
    drawing[win] = nil
    if next(states) == nil then return false end
    local ok, rows = pcall(function()
      if vim.wo[win].diff then
        local p = plan(win)
        return p and p.rows[win]
      end
      -- normal window: the optional tint of levels shown in the editor
      local st, rows = states[buf], nil
      for _, mk in ipairs(st and st.marks or {}) do
        local l = mk.entry.level
        if l.tint and not mk.stale and not mk.entry.whole and review.opt(l, "enabled") and review.opt(l, "editor") then
          for _, id in ipairs(mk.ids) do
            local m = api.nvim_buf_get_extmark_by_id(buf, ns_track, id, { details = true })
            for r = m[1] or 1, m[1] and (m[3].end_row or m[1]) or 0 do
              rows = rows or {}
              rows[r] = { level = l, kind = "tint" }
            end
          end
        end
      end
      return rows
    end)
    drawing[win] = ok and rows or nil
    return drawing[win] ~= nil
  end,
  on_line = function(_, win, buf, row)
    local info = drawing[win] and drawing[win][row]
    if not info then return end
    local p = info.level.hl
    local group = info.kind == "tint" and p .. "Tint" or p .. suffix[info.kind]
    api.nvim_buf_set_extmark(buf, ns_tint, row, 0, { end_row = row + 1, end_col = 0, hl_group = group, hl_eol = true, ephemeral = true, priority = 150 })
    if info.kind == "change" then
      if not info.parts then
        local ok, parts = pcall(text_parts, win, row, api.nvim_buf_get_lines(buf, row, row + 1, false)[1] or "")
        info.parts = ok and parts or {}
      end
      for _, t in ipairs(info.parts) do
        api.nvim_buf_set_extmark(buf, ns_tint, row, t[1], { end_col = t[2], hl_group = p .. "DiffText", ephemeral = true, priority = 151 })
      end
    end
  end,
})

-- ---------- navigation ----------
-- first lines of the marks in a buffer, sorted
local function mark_rows(buf)
  local rows = {}
  for _, mk in ipairs(states[buf] and states[buf].marks or {}) do
    if review.opt(mk.entry.level, "enabled") then
      for _, id in ipairs(mk.ids) do
        local m = api.nvim_buf_get_extmark_by_id(buf, ns_track, id, {})
        if m[1] then table.insert(rows, m[1]) end
      end
    end
  end
  table.sort(rows)
  return rows
end

local function first_line(buf, last)
  local rows = mark_rows(buf)
  return rows[1] and ((last and rows[#rows] or rows[1]) + 1) or 1
end

-- ]r / [r: next / previous mark; past the last one of the file into the next marked file
function M.jump(dir)
  local buf, win = api.nvim_get_current_buf(), api.nvim_get_current_win()
  local cur = api.nvim_win_get_cursor(win)[1] - 1
  local rows = mark_rows(buf)
  for i = dir > 0 and 1 or #rows, dir > 0 and #rows or 1, dir do
    if (dir > 0 and rows[i] > cur) or (dir < 0 and rows[i] < cur) then
      return api.nvim_win_set_cursor(win, { rows[i] + 1, 0 })
    end
  end
  -- the files with marks, in the order of the picker
  local files, seen = {}, {}
  for _, m in ipairs(review.list()) do
    if not seen[m.rel] then seen[m.rel] = true; table.insert(files, m) end
  end
  if #files == 0 then return vim.notify("No review marks", vim.log.levels.INFO, { title = "Review marks" }) end
  local st = states[buf]
  local here = 0
  for i, f in ipairs(files) do if st and review.key(f.rel) == review.key(st.rel) then here = i end end
  local nxt = files[(here - 1 + dir) % #files + 1]
  if here == 0 and dir < 0 then nxt = files[#files] end
  local function go()
    local b = api.nvim_get_current_buf()
    if states[b] then api.nvim_win_set_cursor(0, { first_line(b, dir < 0), 0 }) end
  end
  -- inside the diff: switch the diff to that file, then into its right side
  local view = package.loaded["diffview"] and require("diffview.lib").get_current_view()
  if view and view.panel and view.panel.files and view.panel.files.working then
    for _, f in view.panel.files:iter() do
      if review.key(f.path) == review.key(nxt.rel) then
        view:set_file(f, false, true)
        vim.defer_fn(function()
          local layout = view.cur_layout
          local w = layout and layout.b and layout.b.id
          if w and api.nvim_win_is_valid(w) then api.nvim_set_current_win(w); go() end
        end, 200)
        return
      end
    end
  end
  vim.cmd("edit " .. vim.fn.fnameescape(nxt.file))
  go()
end

-- K on a marked line (where the marks are shown): the whole note in a float; false elsewhere.
-- In a diff also on the old side, for hunks that touch a mark. first_only: only on a mark's first line
function M.hover(first_only)
  local buf, win = api.nvim_get_current_buf(), api.nvim_get_current_win()
  local st, row = states[buf], api.nvim_win_get_cursor(win)[1] - 1
  local found = {}
  if st and (not scoped or vim.wo[win].diff or vim.iter(st.marks):any(function(mk) return review.opt(mk.entry.level, "editor") end)) then
    for _, mk in ipairs(st.marks) do
      for i, id in ipairs(mk.ids) do
        local m = api.nvim_buf_get_extmark_by_id(buf, ns_track, id, { details = true })
        local last = first_only and m[1] or (m[1] and (m[3].end_row or m[1]))
        if m[1] and review.opt(mk.entry.level, "enabled") and (not first_only or i == 1) and row >= m[1] and row <= last then
          table.insert(found, mk)
          break
        end
      end
    end
  end
  if #found == 0 and not first_only and vim.wo[win].diff then
    local p = plan(win)
    local info = p and p.rows[win] and p.rows[win][row]
    if info and info.mk then table.insert(found, info.mk) end
  end
  if #found == 0 then return false end
  local lines = {}
  for _, mk in ipairs(found) do
    local e = mk.entry
    table.insert(lines, ("**%s %s**%s%s"):format(e.level.sign, e.level.label, mk.stale and " (outdated: the marked code changed)" or "",
      e.whole and " — whole file" or ""))
    vim.list_extend(lines, vim.split(e.note or "(no note)", "\n"))
    table.insert(lines, "")
  end
  table.remove(lines)
  vim.lsp.util.open_floating_preview(lines, "markdown", { border = "rounded", focus_id = "review_note", max_width = 80 })
  return true
end

-- K on a marked line shows the whole note, elsewhere it stays LSP hover / the usual K.
-- Buffer-local, set again after LspAttach (LazyVim maps its K per buffer there)
function M.map_k(buf)
  vim.keymap.set("n", "K", function()
    if M.hover() then return end
    if #vim.lsp.get_clients({ bufnr = 0, method = "textDocument/hover" }) > 0 then return vim.lsp.buf.hover() end
    vim.cmd("normal! K")
  end, { buffer = buf, desc = "Hover / review note" })
  vim.b[buf].review_k = true
end

local group = api.nvim_create_augroup("review_buf", { clear = true })
api.nvim_create_autocmd({ "WinNew", "WinClosed", "BufWinEnter", "TabEnter", "VimResized" }, { group = group, callback = function() vim.schedule(update_scope) end })
api.nvim_create_autocmd("OptionSet", { group = group, pattern = "diff", callback = function() vim.schedule(update_scope) end })
api.nvim_create_autocmd("DiffUpdated", { group = group, callback = function() M.gen = (M.gen or 0) + 1; M.relayout() end })
-- notes are wrapped to the window width
api.nvim_create_autocmd({ "WinResized", "VimResized" }, {
  group = group,
  callback = function()
    for buf in pairs(states) do if api.nvim_buf_is_valid(buf) then draw(buf) end end
    M.relayout()
  end,
})
-- optional: the note pops up by itself on the first line of a mark (level option float_on_hold)
api.nvim_create_autocmd("CursorHold", {
  group = group,
  callback = function()
    if not states[api.nvim_get_current_buf()] then return end
    for _, l in ipairs(review.levels) do
      if review.opt(l, "float_on_hold") then return M.hover(true) end
    end
  end,
})
api.nvim_create_autocmd("BufWipeout", { group = group, callback = function(ev) detach(ev.buf) end })
api.nvim_create_autocmd("LspAttach", {
  group = group,
  callback = function(ev) vim.schedule(function() if states[ev.buf] then M.map_k(ev.buf) end end) end,
})
update_scope()
return M
