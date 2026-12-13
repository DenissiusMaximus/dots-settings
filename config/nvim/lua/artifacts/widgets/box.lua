-- box(cv, opts): rounded box with a title and an optional tinted fill.
-- opts: x, y, w, h, title, color (border, palette name or "#rrggbb", default "border"), title_color (default: color),
--       fill (colour of the tint inside, e.g. "violet"), tint (strength of the fill 0..1, default 0.12),
--       bold (bold border), on_click(ctx) + label (makes the box a clickable region)
-- Returns the next free row below the box and the inner area: y + h, ix, iy, iw, ih.
local colors = require("artifacts.colors")

return function(cv, o)
  local x, y, w, h = o.x, o.y, o.w, o.h
  local color = colors.c(o.color or "border")
  local bold = o.bold
  if o.on_click or o.label then
    local state = cv:region(x, y, w, h, { on_click = o.on_click, label = o.label, id = o.id })
    if state then bold = true end
  end
  local hl = colors.hl(color, nil, bold)
  if o.fill then cv:fill_bg(x + 1, y + 1, w - 2, h - 2, colors.tint(o.fill, o.tint or 0.12)) end
  cv:set(x, y, "╭", hl); cv:set(x + w - 1, y, "╮", hl)
  cv:set(x, y + h - 1, "╰", hl); cv:set(x + w - 1, y + h - 1, "╯", hl)
  for xx = x + 1, x + w - 2 do cv:set(xx, y, "─", hl); cv:set(xx, y + h - 1, "─", hl) end
  for yy = y + 1, y + h - 2 do cv:set(x, yy, "│", hl); cv:set(x + w - 1, yy, "│", hl) end
  if o.title and w > 6 then
    local t = require("artifacts.util").trunc(o.title, w - 6)
    cv:text(x + 2, y, " " .. t .. " ", colors.hl(colors.c(o.title_color) or color, nil, true))
  end
  return y + h, x + 2, y + 1, w - 4, h - 2
end
