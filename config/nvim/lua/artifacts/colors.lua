-- Palette of an artifact, taken from the current colorscheme (with fallbacks), plus dynamic highlight groups.
-- M.p is one live table: it is refilled in place on :colorscheme, so references to it stay valid.
local M = {}
local api = vim.api

M.p = {}
M.names = { "bg", "fg", "dim", "surface", "border", "green", "red", "blue", "violet", "yellow", "peach", "cyan" }
local is_name = {}
for _, n in ipairs(M.names) do is_name[n] = true end

local hl_cache, specs, with_bg_cache = {}, {}, {}
local listeners = {}

local function rgb(h) return tonumber(h:sub(2, 3), 16), tonumber(h:sub(4, 5), 16), tonumber(h:sub(6, 7), 16) end

-- mix two "#rrggbb" colours: t = 0 gives a, t = 1 gives b
function M.mix(a, b, t)
  if not a then return b end
  if not b then return a end
  local r1, g1, b1 = rgb(a)
  local r2, g2, b2 = rgb(b)
  local f = function(x, y) return math.floor(x + (y - x) * t + 0.5) end
  return string.format("#%02x%02x%02x", f(r1, r2), f(g1, g2), f(b1, b2))
end

local function hex(n) return string.format("#%06x", n) end

local function get(name)
  local ok, h = pcall(api.nvim_get_hl, 0, { name = name, link = false })
  return ok and h or nil
end

local function pick(key, groups)
  for _, g in ipairs(groups) do
    local h = get(g)
    if h and h[key] then return hex(h[key]) end
  end
end

local function lum(h)
  local t = {}
  local r, g, b = rgb(h)
  for i, v in ipairs({ r, g, b }) do
    v = v / 255
    t[i] = v <= 0.03928 and v / 12.92 or ((v + 0.055) / 1.055) ^ 2.4
  end
  return 0.2126 * t[1] + 0.7152 * t[2] + 0.0722 * t[3]
end

local function contrast(a, b)
  local x, y = lum(a), lum(b)
  return (math.max(x, y) + 0.05) / (math.min(x, y) + 0.05)
end

local function hue_chroma(h)
  local r, g, b = rgb(h)
  r, g, b = r / 255, g / 255, b / 255
  local mx, mn = math.max(r, g, b), math.min(r, g, b)
  local d = mx - mn
  if d == 0 then return 0, 0 end
  local hue
  if mx == r then hue = ((g - b) / d) % 6 elseif mx == g then hue = (b - r) / d + 2 else hue = (r - g) / d + 4 end
  return hue * 60, d
end

-- hue in [lo, hi] degrees (the range may wrap around 360)
local function in_hue(h, lo, hi)
  if lo <= hi then return h >= lo and h <= hi end
  return h >= lo or h <= hi
end

-- first theme colour of the groups whose hue is in range (the colour keeps its meaning: green is green; Neovim's
-- own unthemed defaults like Added / Removed come last);
-- `target` makes it pick the closest hue instead of the first. Nudged until it reads on the background.
local function accent(bg, light, groups, lo, hi, fallback, target)
  local best, dist
  for _, g in ipairs(groups) do
    local c = pick("fg", { g })
    if c then
      local h, chroma = hue_chroma(c)
      if chroma >= 0.2 and in_hue(h, lo, hi) then
        local d = target and math.abs(h - target) or 0
        if not best or d < dist then best, dist = c, d end
        if not target then break end
      end
    end
  end
  local c = best or fallback
  local toward = light and "#000000" or "#ffffff"
  for _ = 1, 8 do
    if contrast(c, bg) >= 3.2 then break end
    c = M.mix(c, toward, 0.12)
  end
  return c
end

function M.refresh()
  local p = M.p
  local light = vim.o.background == "light"
  local nbg = pick("bg", { "Normal" })
  p.transparent = nbg == nil
  p.bg = nbg or (light and "#ffffff" or "#1e1e2e") -- when transparent: only used for mixing, cells keep no background
  p.fg = pick("fg", { "Normal" }) or (light and "#1e1e2e" or "#cdd6f4")
  p.dim = pick("fg", { "Comment", "NonText", "LineNr" }) or M.mix(p.fg, p.bg, 0.5)
  local surface = pick("bg", { "CursorLine", "Visual", "ColorColumn", "Pmenu" })
  p.surface = (surface and surface ~= p.bg) and surface or M.mix(p.bg, p.fg, 0.1)
  p.border = pick("fg", { "FloatBorder", "WinSeparator" }) or p.dim
  local bg = p.bg
  p.green = accent(bg, light, { "GitSignsAdd", "String", "@string", "Function", "@function", "DiagnosticOk", "Added" }, 75, 170,
    light and "#2e7d32" or "#a6e3a1")
  p.red = accent(bg, light, { "DiagnosticError", "GitSignsDelete", "ErrorMsg", "Removed" }, 330, 25,
    light and "#c62828" or "#f38ba8")
  p.blue = accent(bg, light, { "Function", "@function", "Directory", "DiagnosticInfo", "Identifier" }, 195, 255,
    light and "#1565c0" or "#89b4fa")
  p.violet = accent(bg, light, { "@keyword", "Keyword", "Statement", "Conditional", "@keyword.function", "Constant",
    "Number", "Boolean", "@constant.builtin", "Special", "Type", "Function", "PreProc", "Include", "Title" },
    245, 320, light and "#7c3aed" or "#cba6f7", 280)
  p.yellow = accent(bg, light, { "DiagnosticWarn", "WarningMsg", "@string.special", "Todo" }, 30, 70,
    light and "#b26a00" or "#f9e2af")
  p.peach = accent(bg, light, { "Number", "Constant", "Boolean", "@number", "DiagnosticHint" }, 8, 40,
    light and "#d84315" or "#fab387")
  p.cyan = accent(bg, light, { "Type", "Special", "@type", "@variable.builtin", "Identifier" }, 160, 195,
    light and "#00838f" or "#94e2d5")
  -- invisible cursor; "bg" is not a valid colour when Normal has no background (transparent theme)
  if not pcall(api.nvim_set_hl, 0, "ArtifactCursor", { blend = 100, nocombine = true, fg = "bg", bg = "bg" }) then
    api.nvim_set_hl(0, "ArtifactCursor", { blend = 100, nocombine = true })
  end
end

-- colour words an agent is likely to write, mapped to the palette
local alias = { orange = "peach", purple = "violet", magenta = "violet", pink = "violet", gray = "dim", grey = "dim",
  muted = "dim", white = "fg", teal = "cyan" }

-- is `spec` something M.c accepts: palette name, alias, "#rrggbb" or "#rgb"
function M.valid(spec)
  if type(spec) ~= "string" then return false end
  return is_name[spec] or alias[spec] ~= nil or spec:match("^#%x%x%x%x%x%x$") ~= nil or spec:match("^#%x%x%x$") ~= nil
end

-- palette name (or alias) or "#rrggbb" ("#rgb" too) -> "#rrggbb" (nil / false stay nil)
function M.c(spec)
  if spec == nil or spec == false then return nil end
  if is_name[spec] then return M.p[spec] end
  if type(spec) == "string" then
    if alias[spec] then return M.p[alias[spec]] end
    if spec:match("^#%x%x%x%x%x%x$") then return spec end
    local r, g, b = spec:match("^#(%x)(%x)(%x)$")
    if r then return "#" .. r .. r .. g .. g .. b .. b end
  end
  error(("unknown colour %s: use a palette name (%s) or \"#rrggbb\""):format(
    type(spec) == "string" and ("%q"):format(spec) or type(spec), table.concat(M.names, " ")), 0)
end

-- `amount` (0..1) of the colour over the background: a tint for fills
function M.tint(color, amount) return M.mix(M.p.bg, M.c(color), amount) end

-- highlight group for fg / bg ("#rrggbb"), created on demand
function M.hl(fg, bg, bold)
  local key = ((fg or "") .. "_" .. (bg or "") .. (bold and "_b" or "")):gsub("#", "")
  local name = hl_cache[key]
  if name then return name end
  name = "Artifact_" .. key
  api.nvim_set_hl(0, name, { fg = fg, bg = bg, bold = bold or nil })
  hl_cache[key] = name
  specs[name] = { fg = fg, bg = bg, bold = bold }
  return name
end

-- the same group with a background (cells inside a filled area keep their fg, bold and the area's bg)
function M.with_bg(name, bg)
  local k = (name or "") .. "|" .. bg
  local r = with_bg_cache[k]
  if r then return r end
  local s = name and specs[name]
  if name and not s then
    local h = get(name) or {}
    s = { fg = h.fg and hex(h.fg), bg = h.bg and hex(h.bg), bold = h.bold }
    specs[name] = s
  end
  s = s or {}
  r = s.bg and name or M.hl(s.fg, bg, s.bold)
  with_bg_cache[k] = r
  return r
end

-- called after the palette changed (colorscheme): redraw open artifacts
function M.on_change(fn) listeners[#listeners + 1] = fn end

local setup_done
function M.setup()
  if setup_done then return end
  setup_done = true
  api.nvim_create_autocmd("ColorScheme", {
    group = api.nvim_create_augroup("artifacts_colors", { clear = true }),
    callback = function()
      -- after the other ColorScheme handlers (they set the Normal / diff groups)
      vim.schedule(function()
        hl_cache, specs, with_bg_cache = {}, {}, {}
        M.refresh()
        for _, fn in ipairs(listeners) do pcall(fn) end
      end)
    end,
  })
end

M.refresh()
return M
