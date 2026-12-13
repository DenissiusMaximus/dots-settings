-- bars(cv, opts): one row per item = label + coloured segments (e.g. added / removed) + value text.
-- opts: x, y, w, rows, max (scale; default: the biggest row), max_rows (default: down to the hint line),
--       label_w (default: the longest label, at most 40% of w), trunc ("end" | "start": which part of a long label to keep),
--       frame, delay, stagger (frames between rows, default 2), duration (default 30), empty (text when there are no rows)
-- row:  { label = "src/a.js",
--         segments = { { value = 10, color = "green" }, { value = 3, color = "red" } },
--         text = "+10 -3"  or  { { "+10", "green" }, { " " }, { "-3", "red" } }   (shown after the bar),
--         hint = "text for the hint line when hovered (default: the full label)",
--         on_click = function(ctx) end,  dim = true }
-- Returns the next free row and the number of rows that did not fit.
local colors = require("artifacts.colors")
local util = require("artifacts.util")

local function chunks(t)
  if type(t) == "table" then return t end
  return t and { { tostring(t), "dim" } } or {}
end

return function(cv, o)
  local x, y, w, p = o.x, o.y, o.w, colors.p
  local rows = o.rows or {}
  if #rows == 0 then
    if o.empty then cv:text(x, y, o.empty, colors.hl(p.dim)); return y + 1, 0 end
    return y, 0
  end
  local shown = math.min(#rows, o.max_rows or math.max(1, cv.h - y - 1))
  local longest, vw, maxv = 0, 0, o.max or 0
  for i, r in ipairs(rows) do
    local total = 0
    for _, s in ipairs(r.segments or {}) do total = total + s.value end
    if not o.max then maxv = math.max(maxv, total) end
    if i <= shown then
      longest = math.max(longest, util.len(r.label or ""))
      local n = 0
      for _, c in ipairs(chunks(r.text)) do n = n + util.len(c[1]) end
      vw = math.max(vw, n)
    end
  end
  maxv = math.max(maxv, 1)
  local lw = math.max(4, math.min(o.label_w or longest, o.label_w or math.floor(w * 0.4)))
  local bx = x + lw + 2
  local bar_w = math.max(3, w - lw - 2 - vw - (vw > 0 and 1 or 0))

  for i = 1, shown do
    local r, ry = rows[i], y + i - 1
    local state
    if r.on_click or r.hint then
      state = cv:region(x, ry, w, 1, { on_click = r.on_click, label = r.hint or r.label })
    end
    local label_hl = state and colors.hl(p.fg, nil, true) or colors.hl(r.dim and p.dim or p.fg)
    cv:text(x, ry, util.trunc(r.label or "", lw, o.trunc == "start"), label_hl)
    local e = util.ease(util.t(o.frame, (o.delay or 0) + (i - 1) * (o.stagger or 2), o.duration or 30))
    local cum, done = 0, 0
    for _, s in ipairs(r.segments or {}) do
      cum = cum + s.value
      local upto = math.floor(cum / maxv * bar_w * e + 0.5)
      local base = colors.c(s.color or "violet")
      for k = 0, upto - done - 1 do
        cv:set(bx + done + k, ry, "█", colors.hl(colors.mix(base, p.bg, 0.15 + 0.3 * k / bar_w)))
      end
      done = math.max(done, upto)
    end
    if e > 0.95 then
      local tx = bx + done + 1
      for _, c in ipairs(chunks(r.text)) do tx = cv:text(tx, ry, c[1], colors.hl(colors.c(c[2] or "dim"))) end
    end
  end
  local hidden = #rows - shown
  if hidden > 0 then cv:text(x, y + shown, "… and " .. hidden .. " more", colors.hl(p.dim)) end
  return y + shown + (hidden > 0 and 1 or 0), hidden
end
