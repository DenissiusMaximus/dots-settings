-- stat(cv, opts): a card with a label and a number that counts up (ease-out).
-- opts: x, y, w (default 18), h (default 4), label, value (number), color (default "violet"),
--       frame (current frame, nil = no animation), delay, duration (frames, default 45),
--       fmt (function(number) -> string), suffix, on_click(ctx) + hint (clickable card)
-- Returns the next free row and the next free column: y + h, x + w.
local colors = require("artifacts.colors")
local util = require("artifacts.util")
local box = require("artifacts.widgets.box")

return function(cv, o)
  local x, y, w, h = o.x, o.y, o.w or 18, o.h or 4
  box(cv, { x = x, y = y, w = w, h = h, color = "border", on_click = o.on_click, label = o.hint })
  local e = util.ease(util.t(o.frame, o.delay, o.duration or 45))
  local v = (o.value or 0) * e
  local s = o.fmt and o.fmt(v) or tostring(math.floor(v + 0.5))
  cv:text(x + 2, y + 1, util.trunc(o.label or "", w - 4), colors.hl(colors.p.dim))
  cv:text(x + 2, y + 2, util.trunc(s .. (o.suffix or ""), w - 4), colors.hl(colors.c(o.color or "violet"), nil, true))
  return y + h, x + w
end
