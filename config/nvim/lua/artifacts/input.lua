-- Input of an artifact: clickable regions (mouse click, hover, Tab / Enter focus) and the default keys.
-- A draw function registers its regions every frame with canvas:region(x, y, w, h, opts); the canvas keeps
-- the hover position and the focused region id between frames, so a region only has to be registered
-- in the same order each frame (or have a fixed opts.id).
local api = vim.api
local colors = require("artifacts.colors")
local util = require("artifacts.util")

local M = {}
M.default_hint = "q close   r replay   Tab / j / k focus   Enter or click to open"

-- ---------- cursor and mouse move events, only while an artifact is the current buffer ----------
local saved

function M.enter(cv)
  if saved then return end
  -- coming from the explorer: let its own cursor handling finish first, so we do not save its hidden cursor
  if vim.o.guicursor == "a:HiddenCursor" and rawget(_G, "HiddenCursorCheck") then pcall(_G.HiddenCursorCheck) end
  saved = { guicursor = vim.o.guicursor, mousemoveevent = vim.o.mousemoveevent }
  vim.o.guicursor = "a:ArtifactCursor"
  vim.o.mousemoveevent = true
end

function M.leave(cv)
  if cv then cv.mouse = nil end
  if not saved then return end
  vim.o.guicursor, vim.o.mousemoveevent = saved.guicursor, saved.mousemoveevent
  saved = nil
end

-- ---------- regions ----------
local function hit(r, m)
  return m and m.x >= r.x and m.x < r.x + r.w and m.y >= r.y and m.y < r.y + r.h
end

-- opts: on_click(ctx), label (shown on the hint line), id (stable id when the order of regions can change),
-- hover_hl (palette colour / "#rrggbb" / highlight group of the hover tint, false = no tint)
-- Returns "hover", "focus" or nil, so the widget can draw itself differently.
function M.region(cv, x, y, w, h, opts)
  opts = opts or {}
  local n = #cv.regions + 1
  local r = { x = math.floor(x), y = math.floor(y), w = math.floor(w), h = math.floor(h), opts = opts, seq = n,
    id = opts.id or ("#" .. n) }
  cv.regions[n] = r
  if cv.focus_id == r.id then return "focus" end
  if hit(r, cv.mouse) then return "hover" end
end

local function region_at(cv, m)
  if not m then return nil end
  for i = #cv.regions, 1, -1 do
    if hit(cv.regions[i], m) then return cv.regions[i] end
  end
end

-- the highlighted region: the focused one, else the one under the mouse
local function active(cv)
  if cv.focus_id then
    for _, r in ipairs(cv.regions) do
      if r.id == cv.focus_id then return r, "focus" end
    end
  end
  local r = region_at(cv, cv.mouse)
  if r then return r, "hover" end
end

-- after a frame: reading order (top to bottom, left to right) for Tab
function M.finish(cv)
  local order = vim.list_extend({}, cv.regions)
  table.sort(order, function(a, b)
    if a.y ~= b.y then return a.y < b.y end
    if a.x ~= b.x then return a.x < b.x end
    return a.seq < b.seq
  end)
  cv.order = order
  if cv.focus_id and not vim.tbl_contains(vim.tbl_map(function(r) return r.id end, order), cv.focus_id) then
    cv.focus_id = nil
  end
end

-- tint of the hovered / focused region (and a marker left of the focused one)
function M.overlays(cv)
  local r, kind = active(cv)
  if not r or r.opts.hover_hl == false then return {} end
  local spec, hl = r.opts.hover_hl, nil
  local group = spec and not (spec:match("^#") or vim.tbl_contains(colors.names, spec))
  local c = colors.c(group and "violet" or spec or "violet")
  if group then
    hl = spec -- a highlight group
  else
    hl = colors.hl(nil, colors.mix(colors.p.bg, c, kind == "focus" and 0.3 or 0.18))
  end
  return { { x = r.x, y = r.y, w = r.w, h = r.h, hl = hl, marker = kind == "focus" and colors.hl(c, nil, true) or nil } }
end

-- the hint line: label of the active region, else the default text
function M.hint(cv, default)
  local r = active(cv)
  local label = r and r.opts.label
  local text = util.trunc(label or default or M.default_hint, cv.w - 4)
  cv:text(3, cv.h, text, colors.hl(label and colors.p.fg or colors.p.dim))
  return text
end

local function notify_err(err)
  vim.notify("Artifact: " .. tostring(err), vim.log.levels.ERROR, { title = "Artifact" })
end

function M.activate(cv, r, source)
  local f = r and r.opts.on_click
  if not f then return false end
  local ok, err = pcall(f, { canvas = cv, region = r, source = source })
  if not ok then notify_err(err) end
  vim.schedule(function() if api.nvim_buf_is_valid(cv.buf) then cv:redraw() end end)
  return true
end

-- click at a cell of the canvas (1-based); true when a region took it
function M.click(cv, x, y)
  return M.activate(cv, region_at(cv, { x = x, y = y }), "mouse")
end

function M.focus_move(cv, d)
  local order = cv.order
  if #order == 0 then return end
  local idx
  for i, r in ipairs(order) do
    if r.id == cv.focus_id then idx = i end
  end
  idx = idx and ((idx - 1 + d) % #order) + 1 or (d > 0 and 1 or #order)
  cv.focus_id, cv.mouse = order[idx].id, nil
  cv:redraw()
end

function M.activate_focus(cv)
  for _, r in ipairs(cv.regions) do
    if r.id == cv.focus_id then return M.activate(cv, r, "key") end
  end
end

-- ---------- keys ----------
function M.attach(cv)
  local map = function(keys, fn, desc)
    for _, k in ipairs(type(keys) == "table" and keys or { keys }) do cv:map(k, fn, desc) end
  end
  map({ "q", "<Esc>" }, function() cv:close() end, "Close artifact")
  map("r", function() cv:restart() end, "Replay")
  map({ "<Tab>", "j", "<Down>" }, function() M.focus_move(cv, 1) end, "Next region")
  map({ "<S-Tab>", "k", "<Up>" }, function() M.focus_move(cv, -1) end, "Previous region")
  map({ "<CR>", "<kEnter>" }, function() M.activate_focus(cv) end, "Activate region")

  local function click()
    local pos = vim.fn.getmousepos()
    if pos.winid ~= cv.win then -- the mapping is looked up in the current window: a click in another one works as usual
      if pos.winid ~= 0 and api.nvim_win_is_valid(pos.winid) then
        api.nvim_set_current_win(pos.winid)
        pcall(api.nvim_win_set_cursor, pos.winid, { pos.line, math.max(0, pos.column - 1) })
      end
      return
    end
    M.click(cv, pos.wincol, pos.line)
  end
  map({ "<LeftMouse>", "<2-LeftMouse>", "<3-LeftMouse>" }, click, "Click")
  map({ "<LeftDrag>", "<LeftRelease>", "<RightMouse>", "<ScrollWheelUp>", "<ScrollWheelDown>" }, "<Nop>")

  map("<MouseMove>", function()
    local pos = vim.fn.getmousepos()
    local m = pos.winid == cv.win and { x = pos.wincol, y = pos.line } or nil
    local before, after = region_at(cv, cv.mouse), region_at(cv, m)
    cv.mouse = m
    if (before and before.id) ~= (after and after.id) then
      cv.focus_id = nil
      cv:redraw()
    end
  end, "Hover")
end

return M
