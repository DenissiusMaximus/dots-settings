-- The `ui` object handed to artifacts (setup / draw): the canvas, the palette, helpers and the widgets bound to it.
-- Every function checks its arguments and fails with a message that says what was expected (ARTIFACTS.md has the types).
local colors = require("artifacts.colors")
local util = require("artifacts.util")
local schema = require("artifacts.schema")
local diag = require("artifacts.diag")

local WIDGETS = { "text", "box", "stat", "bars", "columns", "progress" }

-- git arguments: a list { "diff", "HEAD" } or a string "diff HEAD" (quotes keep spaces inside one argument)
local function git_args(args)
  if type(args) == "string" then
    args = util.split_args(args)
    if args[1] == "git" then table.remove(args, 1) end
    return args
  end
  if type(args) ~= "table" then
    error('ui.git: args must be a list { "diff", "HEAD" } or a string "diff HEAD", got ' .. type(args), 0)
  end
  local out = {}
  for i, a in ipairs(args) do
    if type(a) ~= "string" and type(a) ~= "number" then
      error(("ui.git: args[%d] must be a string, got %s"):format(i, type(a)), 0)
    end
    out[i] = tostring(a)
  end
  return out
end

return function(cv, root)
  local ui = {
    canvas = cv, root = root, state = {}, -- state: free table of the artifact (data loaded in setup)
    p = colors.p, color = colors.c, tint = colors.tint,
    ease = util.ease, t = util.t, len = util.len,
  }
  local function warn(msg) if cv.on_warn then cv.on_warn(msg) end end

  ui.hl = function(fg, bg, bold)
    return colors.hl(colors.c(fg), colors.c(bg), bold)
  end
  ui.mix = function(a, b, t)
    schema.arg("ui.mix", "t", t, "number")
    return colors.mix(colors.c(a), colors.c(b), t)
  end
  ui.trunc = function(s, w, from_start)
    schema.arg("ui.trunc", "w", w, "number")
    return util.trunc(s, w, from_start)
  end
  ui.wrap = function(s, w)
    schema.arg("ui.wrap", "w", w, "number")
    return util.wrap(s, w)
  end

  for _, name in ipairs(WIDGETS) do
    local fn, spec, fname = require("artifacts.widgets." .. name), schema.widgets[name], "ui." .. name
    ui[name] = function(opts)
      schema.opts(fname, opts, spec, warn, ui)
      return fn(cv, opts)
    end
  end
  local flow = require("artifacts.widgets.flow")
  ui.flow = function(spec)
    schema.opts("ui.flow", spec, schema.flow, warn, ui)
    return flow(cv, spec)
  end

  ui.region = function(x, y, w, h, opts)
    for i, v in ipairs({ x, y, w, h }) do schema.arg("ui.region", ({ "x", "y", "w", "h" })[i], v, "number") end
    if opts ~= nil then schema.opts("ui.region", opts, schema.region, warn) end
    return cv:region(x, y, w, h, opts)
  end
  ui.hint = function(default)
    schema.arg("ui.hint", "default", default, "string|number|boolean|nil")
    return cv:hint(default or nil)
  end
  ui.map = function(lhs, fn, desc)
    schema.arg("ui.map", "lhs", lhs, "string")
    schema.arg("ui.map", "fn", fn, "function|string")
    if type(fn) == "string" then return cv:map(lhs, fn, desc) end
    cv:map(lhs, function()
      local ok, e = diag.call(fn)
      if not ok then diag.report(cv.name, e) end
    end, desc)
  end
  -- ui.open("src/a.js", 12), ui.open("src/a.js:12"), ui.open({ file = "src/a.js", line = 12 })
  ui.open = function(file, line)
    if type(file) == "table" then file, line = file.file, file.line end
    schema.arg("ui.open", "file", file, "string")
    if line == nil then
      local f, l = file:match("^(.+):(%d+)$")
      if f then file, line = f, tonumber(l) end
    end
    line = tonumber(line)
    cv:open_file(file, line)
  end
  ui.close = function() cv:close() end
  ui.restart = function() cv:restart() end
  -- stdout of `git <args>` in the project root ("" on failure)
  ui.git = function(args) return util.git(root, git_args(args)) end
  return ui
end
