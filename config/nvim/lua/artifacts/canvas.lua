-- Canvas: a grid of cells (one character + a highlight group each) drawn into a normal, listed buffer
-- `artifact://<name>` (a tab in bufferline, shown in the main editor window). One extmark per run of
-- the same colour. The animation timer runs only while the buffer is visible.
local api = vim.api
local colors = require("artifacts.colors")
local util = require("artifacts.util")
local input = require("artifacts.input")
local diag = require("artifacts.diag")

local M = {}
local Canvas = {}
Canvas.__index = Canvas

local by_name, by_buf = {}, {}

-- window options of the buffer's windows (local to the buffer in that window: other buffers shown
-- there later keep their own)
local WIN_OPTS = {
  number = false, relativenumber = false, signcolumn = "no", cursorline = false, cursorcolumn = false,
  list = false, wrap = false, statuscolumn = "", foldcolumn = "0", colorcolumn = "", spell = false,
  fillchars = "eob: ",
}

local function apply_win_opts(win)
  for k, v in pairs(WIN_OPTS) do pcall(api.nvim_set_option_value, k, v, { win = win, scope = "local" }) end
end

local function is_empty_buf(b)
  return api.nvim_buf_is_valid(b) and api.nvim_buf_is_loaded(b) and vim.bo[b].buftype == "" and not vim.bo[b].modified
    and api.nvim_buf_get_name(b) == "" and api.nvim_buf_line_count(b) <= 1
    and (api.nvim_buf_get_lines(b, 0, 1, false)[1] or "") == ""
end

-- the window where artifacts open: the current one or the previous one when they hold a normal file
-- (not the explorer, a terminal or the Claude panel), else any such window, else a new one
local function main_win()
  local function ok(w)
    if api.nvim_win_get_config(w).relative ~= "" then return false end
    local b = api.nvim_win_get_buf(w)
    return vim.bo[b].buftype == "" or vim.b[b].artifact == true
  end
  local cur = api.nvim_get_current_win()
  if ok(cur) then return cur end
  local prev = vim.fn.win_getid(vim.fn.winnr("#"))
  if prev ~= 0 and ok(prev) then return prev end
  for _, w in ipairs(api.nvim_tabpage_list_wins(0)) do
    if ok(w) then return w end
  end
  vim.cmd("vnew")
  return api.nvim_get_current_win()
end

-- ---------- lifecycle ----------
local function create(name)
  colors.setup()
  local bufname = "artifact://" .. name
  for _, b in ipairs(api.nvim_list_bufs()) do
    if api.nvim_buf_get_name(b) == bufname then pcall(api.nvim_buf_delete, b, { force = true }) end
  end
  local buf = api.nvim_create_buf(true, true) -- listed scratch buffer: stays when another buffer is shown
  api.nvim_buf_set_name(buf, bufname)
  local bo = vim.bo[buf]
  bo.bufhidden, bo.swapfile, bo.undolevels, bo.modifiable = "hide", false, -1, false
  bo.filetype = "artifact"
  vim.b[buf].artifact = true
  vim.b[buf].snacks_indent = false
  local self = setmetatable({
    name = name, buf = buf, ns = api.nvim_create_namespace("artifacts"), w = 0, h = 0,
    chs = {}, hls = {}, bgs = {}, offs = {}, regions = {}, order = {}, maps = {}, on_restart = {}, ms = 0,
  }, Canvas)
  by_name[name], by_buf[buf] = self, self

  local g = api.nvim_create_augroup("artifacts_buf_" .. buf, { clear = true })
  local function on(events, fn) api.nvim_create_autocmd(events, { group = g, buffer = buf, callback = fn }) end
  on("BufWinEnter", function() self:entered() end)
  on({ "BufWinLeave", "BufHidden" }, function()
    self:pause()
    vim.schedule(function() if by_buf[buf] then self:sync() end end) -- still shown in another window?
  end)
  on("BufEnter", function() vim.schedule(function() if api.nvim_get_current_buf() == buf then input.enter(self) end end) end)
  on("BufLeave", function() input.leave(self) end)
  on({ "BufUnload", "BufWipeout" }, function() self:destroy() end)
  return self
end

-- the canvas of an artifact name (nil when it is not open)
function M.find(name)
  local cv = by_name[name]
  return cv and api.nvim_buf_is_valid(cv.buf) and cv or nil
end

function M.get(name)
  M.setup()
  return M.find(name) or create(name)
end

function M.all()
  return vim.tbl_values(by_buf)
end

function Canvas:destroy()
  if by_buf[self.buf] ~= self then return end
  by_buf[self.buf] = nil
  if by_name[self.name] == self then by_name[self.name] = nil end
  self:stop_timer()
  input.leave(self)
  pcall(api.nvim_del_augroup_by_name, "artifacts_buf_" .. self.buf)
  -- :bdelete only unloads the buffer; wipe it so the name is free again
  local buf = self.buf
  vim.schedule(function() pcall(api.nvim_buf_delete, buf, { force = true }) end)
end

-- forget everything of the previous artifact (reload in the same buffer)
function Canvas:reset()
  self:stop_timer()
  for lhs in pairs(self.maps) do pcall(vim.keymap.del, "n", lhs, { buffer = self.buf }) end
  self.maps, self.on_restart = {}, {}
  self.draw_fn, self.ms = nil, 0
  self.regions, self.order, self.focus_id, self.mouse = {}, {}, nil, nil
  self.frame, self.last, self.finished, self.failed = 0, nil, false, false
  diag.clear(self.name) -- a reload may report the same error again
  input.attach(self)
end

function Canvas:map(lhs, fn, desc)
  -- Space is the leader key (all menus start with it): never take it in an artifact
  if util.is_leader(lhs) then
    vim.notify("artifact: Space is the leader key, not mapped: " .. lhs, vim.log.levels.WARN)
    return
  end
  self.maps[lhs] = true
  vim.keymap.set("n", lhs, fn, { buffer = self.buf, nowait = true, silent = true, desc = desc })
end

-- ---------- windows ----------
-- the window of this buffer in the current tab (the current one first)
function Canvas:find_win()
  local cur, tab, first = api.nvim_get_current_win(), api.nvim_get_current_tabpage(), nil
  for _, w in ipairs(vim.fn.win_findbuf(self.buf)) do
    if api.nvim_win_get_tabpage(w) == tab then
      if w == cur then self.win = w; return w end
      first = first or w
    end
  end
  self.win = first
  return first
end

function Canvas:visible() return self:find_win() ~= nil end

-- size = the window size; true when it changed
function Canvas:fit()
  local win = self.win
  if not (win and api.nvim_win_is_valid(win)) then return false end
  local w, h = api.nvim_win_get_width(win), api.nvim_win_get_height(win)
  if w == self.w and h == self.h then return false end
  self.w, self.h = w, h
  self.chs, self.hls = {}, {}
  for y = 1, h do self.chs[y], self.hls[y] = {}, {} end
  return true
end

function Canvas:entered()
  for _, w in ipairs(vim.fn.win_findbuf(self.buf)) do apply_win_opts(w) end
  self:resume()
end

-- show in the main editor window (or go to the window that already shows it)
function Canvas:show()
  local win = self:find_win()
  if win then return api.nvim_set_current_win(win) end
  win = main_win()
  api.nvim_set_current_win(win)
  local old = api.nvim_win_get_buf(win)
  api.nvim_win_set_buf(win, self.buf)
  if #vim.fn.win_findbuf(old) == 0 and is_empty_buf(old) then pcall(api.nvim_buf_delete, old, {}) end
  self:entered()
end

-- no other file is open: q quits nvim
local function alone(self)
  if #api.nvim_list_tabpages() > 1 then return false end
  for _, b in ipairs(api.nvim_list_bufs()) do
    if b ~= self.buf and vim.bo[b].buflisted and not is_empty_buf(b) then return false end
  end
  return true
end

function Canvas:close()
  if alone(self) then return vim.cmd("qa!") end
  local snacks = rawget(_G, "Snacks")
  if snacks and snacks.bufdelete then
    snacks.bufdelete({ buf = self.buf, force = true, wipe = true })
  else
    pcall(vim.cmd, "bdelete! " .. self.buf)
  end
end

-- open a file in the artifact's window (relative paths: from the project root); the artifact stays as a tab
function Canvas:open_file(file, line)
  if type(file) ~= "string" then error("open: the file must be a string, got " .. type(file), 0) end
  local path = file
  if not (path:match("^%a:[/\\]") or path:match("^[/~]")) then path = (self.root or util.root()) .. "/" .. path end
  path = vim.fs.normalize(path)
  if not vim.uv.fs_stat(path) then
    return vim.notify("File not found: " .. path, vim.log.levels.WARN, { title = "Artifact" })
  end
  local win = self:find_win()
  if win then api.nvim_set_current_win(win) end
  vim.cmd("edit " .. vim.fn.fnameescape(path))
  if line then
    pcall(api.nvim_win_set_cursor, 0, { line, 0 })
    vim.cmd("normal! zz")
  end
end

-- ---------- drawing ----------
function Canvas:clear()
  for y = 1, self.h do
    local cr, hr = self.chs[y], self.hls[y]
    for x = 1, self.w do cr[x], hr[x] = " ", false end
  end
  self.bgs = {}
end

function Canvas:set(x, y, ch, hl)
  x, y = math.floor(x), math.floor(y)
  local cr = self.chs[y]
  if cr and x >= 1 and x <= self.w then
    cr[x] = ch
    self.hls[y][x] = hl or false
  end
end

-- text at x,y; returns the x after it. One character = one cell: wide characters / emoji are not supported
function Canvas:text(x, y, s, hl)
  x, y = math.floor(x), math.floor(y)
  s = (tostring(s):gsub("%c", " "))
  if y < 1 or y > self.h then return x + util.len(s) end
  local cr, hr, w = self.chs[y], self.hls[y], self.w
  hl = hl or false
  for ch in s:gmatch(util.CHAR) do
    if x >= 1 and x <= w then cr[x], hr[x] = ch, hl end
    x = x + 1
  end
  return x
end

function Canvas:fill(x, y, w, h, ch, hl)
  for yy = y, y + h - 1 do
    for xx = x, x + w - 1 do self:set(xx, yy, ch, hl) end
  end
end

-- background colour of an area ("#rrggbb"); text drawn there later keeps it
function Canvas:fill_bg(x, y, w, h, bg)
  for yy = math.max(1, y), math.min(self.h, y + h - 1) do
    local row = self.bgs[yy] or {}
    self.bgs[yy] = row
    for xx = math.max(1, x), math.min(self.w, x + w - 1) do row[xx] = bg end
  end
end

-- region(x, y, w, h, opts): clickable area, see input.lua
function Canvas:region(x, y, w, h, opts) return input.region(self, x, y, w, h, opts) end

-- one line at the bottom: the label of the hovered / focused region, else `default`
function Canvas:hint(default) return input.hint(self, default) end

function Canvas:render()
  local buf = self.buf
  if not api.nvim_buf_is_valid(buf) then return end
  local lines, marks = {}, {}
  for y = 1, self.h do
    local cr, hr, bg = self.chs[y], self.hls[y], self.bgs[y]
    local offs, byte, run, run_start = {}, 0, false, 0
    for x = 1, self.w do
      local hl = hr[x]
      if bg and bg[x] then hl = colors.with_bg(hl or nil, bg[x]) end
      if hl ~= run then
        if run then marks[#marks + 1] = { y - 1, run_start, byte, run } end
        run, run_start = hl, byte
      end
      offs[x] = byte
      byte = byte + #cr[x]
    end
    offs[self.w + 1] = byte
    if run then marks[#marks + 1] = { y - 1, run_start, byte, run } end
    self.offs[y] = offs
    lines[y] = table.concat(cr, "", 1, self.w)
  end
  vim.bo[buf].modifiable = true
  api.nvim_buf_set_lines(buf, 0, -1, false, lines)
  vim.bo[buf].modifiable = false
  vim.bo[buf].modified = false
  api.nvim_buf_clear_namespace(buf, self.ns, 0, -1)
  for _, m in ipairs(marks) do
    api.nvim_buf_set_extmark(buf, self.ns, m[1], m[2], { end_col = m[3], hl_group = m[4] })
  end
  for _, o in ipairs(input.overlays(self)) do
    local x1, x2 = util.clamp(o.x, 1, self.w), util.clamp(o.x + o.w - 1, 1, self.w)
    for y = math.max(1, o.y), math.min(self.h, o.y + o.h - 1) do
      local offs = self.offs[y]
      api.nvim_buf_set_extmark(buf, self.ns, y - 1, offs[x1], { end_col = offs[x2 + 1], hl_group = o.hl, priority = 200 })
      if o.marker and o.x > 1 and self.chs[y][o.x - 1] == " " then
        api.nvim_buf_set_extmark(buf, self.ns, y - 1, offs[o.x - 1], {
          virt_text = { { "▌", o.marker } }, virt_text_pos = "overlay", virt_text_win_col = o.x - 2,
        })
      end
    end
  end
  local win = self.win
  if win and api.nvim_win_is_valid(win) and api.nvim_win_get_buf(win) == buf then
    local c = api.nvim_win_get_cursor(win)
    if c[1] ~= 1 or c[2] ~= 0 then pcall(api.nvim_win_set_cursor, win, { 1, 0 }) end
  end
end

-- ---------- animation ----------
function Canvas:stop_timer()
  local t = self.timer
  self.timer = nil
  if t then
    t:stop()
    if not t:is_closing() then t:close() end
  end
end

-- one frame: clear, draw, render. Returns what the draw function returned (false = stop).
-- An error stops the animation and is shown on the canvas and (once) as a notification.
function Canvas:paint(f)
  self.last = f
  self:clear()
  self.regions = {}
  local draw = self.draw_fn
  local ok, res = diag.call(function()
    local r = draw(f)
    input.finish(self)
    self:render()
    return r
  end)
  if not ok then
    self.failed = true
    self:clear()
    local red = colors.hl(colors.p.red)
    local row = 2
    local head, loc = unpack(vim.split(diag.format(self.name, res), "\n  at ", { plain = true }))
    for _, w in ipairs(util.wrap(head, math.max(10, self.w - 4))) do
      self:text(3, row, w, red)
      row = row + 1
    end
    if loc then self:text(3, row + 1, "at " .. util.trunc(loc, self.w - 7, true), colors.hl(colors.p.dim)) end
    self:text(3, self.h, "q closes this tab", colors.hl(colors.p.dim))
    pcall(self.render, self)
    vim.schedule(function() diag.report(self.name, res) end)
    return false
  end
  return res
end

function Canvas:tick()
  if not api.nvim_buf_is_valid(self.buf) then return self:stop_timer() end
  if not self:find_win() then return self:stop_timer() end -- not visible (another tab): TabEnter starts it again
  self:fit()
  local f = self.frame
  self.frame = f + 1
  if self:paint(f) == false then
    self.finished = true
    self:stop_timer()
  end
end

-- (re)start the timer when the buffer is visible; a finished or static artifact is just drawn again
function Canvas:resume()
  if not self.draw_fn or not self:find_win() then return end
  self:fit()
  if self.timer or self.failed then return end
  if self.ms > 0 and not self.finished then
    local timer = vim.uv.new_timer()
    self.timer = timer
    timer:start(0, self.ms, vim.schedule_wrap(function()
      if self.timer == timer then self:tick() end
    end))
  else
    self:paint(self.last or 0)
    if self.ms <= 0 then self.finished = true end
  end
end

function Canvas:pause() self:stop_timer() end

function Canvas:sync()
  if self:visible() then self:resume() else self:pause() end
end

-- draw(frame) every `ms` milliseconds (0 = once); it returns false to stop
function Canvas:animate(ms, draw)
  self.draw_fn, self.ms = draw, ms or 0
  self:restart()
end

function Canvas:restart()
  self:stop_timer()
  self.frame, self.last, self.finished, self.failed = 0, nil, false, false
  for _, fn in ipairs(self.on_restart) do fn() end
  self:resume()
end

-- draw the current frame again (after hover / focus / state changes)
function Canvas:redraw()
  if self.draw_fn and not self.failed and self:find_win() then
    self:fit()
    self:paint(self.last or 0)
  end
end

-- ---------- global events ----------
local hooked
function M.setup()
  if hooked then return end
  hooked = true
  local g = api.nvim_create_augroup("artifacts", { clear = true })
  api.nvim_create_autocmd({ "VimResized", "WinResized", "TabEnter" }, {
    group = g,
    callback = function()
      for _, cv in pairs(by_buf) do
        if cv:visible() then
          if cv:fit() then cv:redraw() else cv:resume() end
        end
      end
    end,
  })
  api.nvim_create_autocmd("VimLeavePre", { group = g, callback = function() input.leave() end })
  colors.on_change(function() for _, cv in pairs(by_buf) do cv:redraw() end end)
end

M.Canvas = Canvas -- the class: artifacts/check.lua derives an off-screen canvas from it

return M
