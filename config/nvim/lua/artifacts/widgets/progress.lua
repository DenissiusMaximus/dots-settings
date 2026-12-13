-- progress(cv, opts): a thin progress bar on one row.
-- opts: x, y, w, value (0..1), color (default "violet"), label (text before the bar), percent (default true: "42%" after it)
-- Returns the next free row: y + 1.
local colors = require("artifacts.colors")
local util = require("artifacts.util")

return function(cv, o)
  local x, y = o.x, o.y
  local v = util.clamp(o.value or 0, 0, 1)
  if o.label then x = cv:text(x, y, o.label .. " ", colors.hl(colors.p.dim)) end
  local tail = o.percent == false and "" or string.format(" %3d%%", math.floor(v * 100 + 0.5))
  local bar_w = math.max(1, o.x + o.w - x - #tail)
  local done = math.floor(v * bar_w + 0.5)
  local on, off = colors.hl(colors.c(o.color or "violet")), colors.hl(colors.mix(colors.p.bg, colors.p.fg, 0.2))
  for i = 0, bar_w - 1 do cv:set(x + i, y, i < done and "━" or "─", i < done and on or off) end
  if tail ~= "" then cv:text(x + bar_w, y, tail, colors.hl(colors.p.dim)) end
  return y + 1
end
