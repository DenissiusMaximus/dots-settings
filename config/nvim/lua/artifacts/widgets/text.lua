-- text(cv, opts): text with word wrap or truncation ("…"). One character = one cell (no wide characters).
-- opts: x, y, text ("\n" allowed), w (max width, default: to the right edge), max_lines,
--       wrap (default false: cut with "…"), trunc ("end" | "start"), align ("left" | "center" | "right"),
--       color (palette name or "#rrggbb", default fg), bold, hl (a highlight group instead of color / bold)
-- Returns the next free row and the width of the longest line.
local colors = require("artifacts.colors")
local util = require("artifacts.util")

return function(cv, o)
  local x, y = o.x or 1, o.y or 1
  local w = o.w or (cv.w - x + 1)
  local hl = o.hl or colors.hl(colors.c(o.color) or colors.p.fg, nil, o.bold)
  local lines = {}
  if o.wrap then
    lines = util.wrap(o.text or "", w)
  else
    for _, l in ipairs(util.split_lines(o.text or "")) do lines[#lines + 1] = l end
  end
  if o.max_lines and #lines > o.max_lines then
    lines = { unpack(lines, 1, o.max_lines) }
    lines[#lines] = util.trunc(lines[#lines], w - 1) .. "…" -- the last line shows that there is more
  end
  local used = 0
  for i, l in ipairs(lines) do
    l = util.trunc(l, w, o.trunc == "start")
    local n = util.len(l)
    used = math.max(used, n)
    local dx = o.align == "right" and (w - n) or o.align == "center" and math.floor((w - n) / 2) or 0
    cv:text(x + dx, y + i - 1, l, hl)
  end
  return y + #lines, used
end
