-- columns(cv, opts): vertical columns (a bar chart / sparkline) with 1/8 cell precision.
-- opts: x, y, w, h (rows of the chart), items, max (scale; default: the biggest value), gap (default 1),
--       col_w (default 1), frame, delay, stagger (frames between columns, default 1), duration (default 30),
--       tip_y (row for the text of the hovered / focused column; without it the text goes to the hint line only),
--       default_tip ("last": with no column hovered show the last one's text, default; false: nothing)
-- item: { value = 12, color = "violet", tip = "text shown when hovered / focused", on_click = function(ctx) end }
-- Returns the next free row and the number of items that did not fit.
local colors = require("artifacts.colors")
local util = require("artifacts.util")

local BLOCKS = { "▁", "▂", "▃", "▄", "▅", "▆", "▇" }

return function(cv, o)
  local x, y, w, h, p = o.x, o.y, o.w, o.h, colors.p
  local items = o.items or {}
  local gap, cw = o.gap or 1, o.col_w or 1
  local fit = math.max(1, math.floor((w + gap) / (cw + gap)))
  local n = math.min(#items, fit)
  local maxv = o.max or 0
  if not o.max then
    for _, it in ipairs(items) do maxv = math.max(maxv, it.value) end
  end
  maxv = math.max(maxv, 1)
  local active
  for i = 1, n do
    local it, cx = items[i], x + (i - 1) * (cw + gap)
    local state
    if it.on_click or it.tip then
      state = cv:region(cx, y, cw, h, { on_click = it.on_click, label = it.tip })
      if state then active = it end
    end
    local e = util.ease(util.t(o.frame, (o.delay or 0) + (i - 1) * (o.stagger or 1), o.duration or 30))
    local eighths = it.value > 0 and math.max(1, math.floor(it.value / maxv * h * 8 * e + 0.5)) or 0
    local hl = colors.hl(colors.c(it.color or "violet"), nil, state and true or nil)
    for r = 0, h - 1 do
      local left = eighths - r * 8
      if left <= 0 then break end
      local ch = left >= 8 and "█" or BLOCKS[left]
      for dx = 0, cw - 1 do cv:set(cx + dx, y + h - 1 - r, ch, hl) end
    end
  end
  if o.tip_y then
    local it = active
    if not it and o.default_tip ~= false then it = items[n] end
    if it and it.tip then cv:text(x, o.tip_y, util.trunc(it.tip, w), colors.hl(active and p.fg or p.dim)) end
  end
  return y + h, #items - n
end
