-- The `ui` object handed to artifacts (setup / draw): the canvas, the palette, helpers and the widgets bound to it.
local colors = require("artifacts.colors")
local util = require("artifacts.util")

local WIDGETS = { "text", "box", "stat", "bars", "columns", "progress" }

return function(cv, root)
  local ui = {
    canvas = cv, root = root, state = {}, -- state: free table of the artifact (data loaded in setup)
    p = colors.p, hl = colors.hl, mix = colors.mix, color = colors.c, tint = colors.tint,
    ease = util.ease, t = util.t, trunc = util.trunc, wrap = util.wrap, len = util.len,
  }
  for _, name in ipairs(WIDGETS) do
    local fn = require("artifacts.widgets." .. name)
    ui[name] = function(opts) return fn(cv, opts) end
  end
  local flow = require("artifacts.widgets.flow")
  ui.flow = function(spec) return flow(cv, spec) end
  ui.region = function(x, y, w, h, opts) return cv:region(x, y, w, h, opts) end
  ui.hint = function(default) return cv:hint(default) end
  ui.map = function(lhs, fn, desc) cv:map(lhs, fn, desc) end
  ui.open = function(file, line) cv:open_file(file, line) end
  ui.close = function() cv:close() end
  ui.restart = function() cv:restart() end
  ui.git = function(args) return util.git(root, args) end -- stdout of `git <args>` in the project root ("" on failure)
  return ui
end
