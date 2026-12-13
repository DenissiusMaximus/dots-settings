-- flow(cv, spec): a diagram of nodes and arrows with a story: steps light up one connection at a time with a packet
-- running along it and a caption under the diagram. Create it once (setup / before the draw function), call
-- :draw(frame) in every frame.
--
-- spec = {
--   nodes = { { id = "api", col = 2, row = 1, title = "API", lines = { "GET /users" }, color = "blue",
--               open = { file = "src/api.js", line = 12 } },   -- open: the node is clickable and opens the file
--                                     -- (also open = "src/api.js:12", lines = "one line")
--             ... },                  -- position: col / row on a small grid (fractions allowed, e.g. row = 1.5),
--                                     -- or explicit x, y (and w, h) in cells; size is taken from the text
--   steps = { { from = "web", to = "api", text = "Caption of the step", color = "violet" } },
--   edges = { { from = "a", to = "b", color = "dim" } },  -- extra arrows that are no step (steps add their own)
--   cols, rows (grid size, default: the biggest col / row), travel (frames the packet runs, 28), hold (frames a step
--   stays, 70), auto (go to the next step by itself, default true), loop (start again after the last step, default true)
-- }
-- keys: Right / l / Space next step, Left / h previous step, r replay.
-- obj:draw(frame, area) draws into area = { x, y, w, h } (default: below the title row, above the caption, which is
-- drawn at the bottom) and returns false when the flow has finished (so it can be the result of a draw function).
local colors = require("artifacts.colors")
local util = require("artifacts.util")
local box = require("artifacts.widgets.box")
local text = require("artifacts.widgets.text")
local progress = require("artifacts.widgets.progress")

local Flow = {}
Flow.__index = Flow

-- start point on the side of box a that faces box b
local function anchor(a, b)
  local ax, ay = a.x + a.w / 2, a.y + a.h / 2
  local bx, by = b.x + b.w / 2, b.y + b.h / 2
  if math.abs(bx - ax) > math.abs(by - ay) * 2.5 then
    return { x = bx > ax and a.x + a.w or a.x - 1, y = math.floor(ay) }, true
  end
  return { x = math.floor(ax), y = by > ay and a.y + a.h or a.y - 1 }, false
end

-- Z-shaped path between two boxes: half the way, turn, then straight into the target side
local function path(a, b)
  local p, horiz = anchor(a, b)
  local q = anchor(b, a)
  local pts, x, y = {}, p.x, p.y
  local function add() pts[#pts + 1] = { x, y } end
  add()
  local function hx(to) while x ~= to do x = x + (to > x and 1 or -1); add() end end
  local function vy(to) while y ~= to do y = y + (to > y and 1 or -1); add() end end
  if horiz then
    hx(math.floor((p.x + q.x) / 2)); vy(q.y); hx(q.x)
  else
    vy(math.floor((p.y + q.y) / 2)); hx(q.x); vy(q.y)
  end
  return pts
end

local GLYPH = { lr = "─", du = "│", dr = "╭", dl = "╮", ru = "╰", lu = "╯" }
local function dir(p, o)
  if o[1] > p[1] then return "r" elseif o[1] < p[1] then return "l" elseif o[2] > p[2] then return "d" else return "u" end
end

local function draw_path(cv, pts, hl)
  for i, p in ipairs(pts) do
    local prev, nxt = pts[i - 1], pts[i + 1]
    local ch = "·"
    if prev and nxt then
      local k = { dir(p, prev), dir(p, nxt) }
      table.sort(k)
      ch = GLYPH[k[1] .. k[2]] or "┼"
    elseif prev then
      ch = ({ r = "◀", l = "▶", d = "▲", u = "▼" })[dir(p, prev)] -- arrow head at the target
    end
    cv:set(p[1], p[2], ch, hl)
  end
end

local function new(cv, spec)
  local self = setmetatable({ cv = cv, spec = spec, step = 1, t0 = 0, byid = {}, nodes = spec.nodes or {},
    steps = spec.steps or {}, edges = {} }, Flow)
  local ids = {}
  for _, n in ipairs(self.nodes) do
    assert(n.id ~= nil, "flow: a node needs an id")
    self.byid[n.id] = n
    ids[#ids + 1] = tostring(n.id)
    -- shorter forms: lines = "one line", open = "path/file.lua:12"
    if type(n.lines) == "string" then n.lines = util.split_lines(n.lines) end
    if type(n.open) == "string" then
      local file, line = n.open:match("^(.+):(%d+)$")
      n.open = { file = file or n.open, line = line and tonumber(line) or nil }
    end
  end
  local seen = {}
  local function edge(e, from_step)
    for _, k in ipairs({ "from", "to" }) do
      assert(self.byid[e[k]], ("flow: unknown node %q in `%s` of a %s (known ids: %s)"):format(
        tostring(e[k]), k, from_step and "step" or "edge", table.concat(ids, ", ")))
    end
    local key = e.from .. ">" .. e.to
    if not seen[key] then
      seen[key] = true
      self.edges[#self.edges + 1] = { from = e.from, to = e.to, color = e.color, key = key }
    end
  end
  for _, e in ipairs(spec.edges or {}) do edge(e) end
  for _, s in ipairs(self.steps) do edge(s, true) end

  cv.on_restart[#cv.on_restart + 1] = function() self.step, self.t0 = 1, 0 end
  if #self.steps > 0 then
    local function go(d)
      return function()
        self.step = (self.step - 1 + d) % #self.steps + 1
        self.t0 = cv.last or 0
        cv.finished = false
        cv:resume()
        cv:redraw()
      end
    end
    for _, k in ipairs({ "<Right>", "l" }) do cv:map(k, go(1), "Next step") end
    for _, k in ipairs({ "<Left>", "h" }) do cv:map(k, go(-1), "Previous step") end
  end
  return self
end

-- positions and sizes (cells) of all nodes inside area
function Flow:layout(area)
  local cols, rows = self.spec.cols, self.spec.rows
  if not cols or not rows then
    local c, r = 1, 1
    for _, n in ipairs(self.nodes) do c, r = math.max(c, math.ceil(n.col or 1)), math.max(r, math.ceil(n.row or 1)) end
    cols, rows = cols or c, rows or r
  end
  local cw, rh = area.w / cols, area.h / rows
  local geo = {}
  for _, n in ipairs(self.nodes) do
    local lines = n.lines or {}
    local want = util.len(n.title or "") + 6
    for _, l in ipairs(lines) do want = math.max(want, util.len(l) + 4) end
    local g = { node = n }
    g.w = n.w or math.min(math.max(want, 12), math.max(12, math.floor(cw) - 8))
    g.h = n.h or math.min(#lines + 2, math.max(3, math.floor(rh) - 1))
    g.x = n.x or math.floor(area.x + ((n.col or 1) - 0.5) * cw - g.w / 2 + 0.5)
    g.y = n.y or math.floor(area.y + ((n.row or 1) - 0.5) * rh - g.h / 2 + 0.5)
    geo[n.id] = g
  end
  return geo
end

function Flow:draw_node(g, active, story)
  local cv, p = self.cv, colors.p
  local n = g.node
  local c = colors.c(n.color or "blue")
  local on_click, label
  if n.open then
    local o = n.open
    on_click = function() cv:open_file(o.file, o.line) end
    label = "open " .. o.file .. (o.line and (":" .. o.line) or "")
  end
  local title = n.title and (n.title .. (n.open and " ↗" or ""))
  box(cv, { x = g.x, y = g.y, w = g.w, h = g.h, color = active and c or colors.mix(c, p.bg, 0.55), bold = active,
    title = title, title_color = c, fill = (active and story) and c or nil, tint = 0.15, on_click = on_click, label = label })
  local lh = colors.hl(active and p.fg or p.dim)
  for i, l in ipairs(n.lines or {}) do
    if i > g.h - 2 then break end
    cv:text(g.x + 2, g.y + i, util.trunc(l, g.w - 4), lh)
  end
end

function Flow:draw(frame, area)
  local cv, spec, p = self.cv, self.spec, colors.p
  local steps = self.steps
  local story = #steps > 0
  area = area or { x = 3, y = 3, w = cv.w - 4, h = cv.h - (story and 9 or 4) }
  local travel, hold = spec.travel or 28, spec.hold or 70
  local s, f, stop
  if story then
    f = math.max(0, frame - self.t0)
    if spec.auto ~= false and f > travel + hold then
      if self.step == #steps and spec.loop == false then
        f, stop = travel + hold, true
      else
        self.step, self.t0, f = self.step % #steps + 1, frame, 0
      end
    end
    s = steps[self.step]
    if spec.auto == false and f >= travel + 4 then stop = true end
  end

  local geo = self:layout(area)
  local active_key = s and (s.from .. ">" .. s.to)
  for _, e in ipairs(self.edges) do
    if e.key ~= active_key then
      local c = colors.c(e.color or self.byid[e.from].color or "dim")
      draw_path(cv, path(geo[e.from], geo[e.to]), colors.hl(colors.mix(c, p.bg, 0.7)))
    end
  end
  local sc, pts
  if s then
    sc = colors.c(s.color or self.byid[s.from].color or "violet")
    pts = path(geo[s.from], geo[s.to])
    draw_path(cv, pts, colors.hl(sc, nil, true))
  end
  for _, n in ipairs(self.nodes) do
    local active = not s or n.id == s.from or (n.id == s.to and f >= travel)
    self:draw_node(geo[n.id], active, story)
  end
  if s and f < travel + 4 then
    local pos = math.min(#pts, math.floor(f / travel * #pts) + 1)
    for k = 0, 3 do
      local pt = pts[pos - k]
      if pt then cv:set(pt[1], pt[2], k == 0 and "●" or "•", colors.hl(colors.mix(sc, p.bg, k * 0.25), nil, true)) end
    end
  end

  if s then
    local cy = cv.h - 5
    progress(cv, { x = 3, y = cy, w = cv.w - 4, value = f / (travel + hold), color = sc, percent = false,
      label = ("%d/%d"):format(self.step, #steps) })
    text(cv, { x = 3, y = cy + 1, w = cv.w - 6, text = s.text or "", wrap = true, max_lines = 3 })
  end
  return not stop
end

return function(cv, spec) return new(cv, spec) end
