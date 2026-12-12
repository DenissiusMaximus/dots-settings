-- Editor font size (kitty): Ctrl+= / Ctrl+- / Ctrl+0, Ctrl+mouse wheel.
-- Only this kitty window changes; the size is remembered and restored to default on exit.
local M = {}
local sock = vim.env.KITTY_LISTEN_ON

local function send(value, sync)
  if not sock or vim.fn.executable("kitty") == 0 then return false end
  local cmd = { "kitty", "@", "--to", sock, "set-font-size", "--", value }
  if sync then vim.system(cmd):wait(1000) else vim.system(cmd) end
  return true
end

local function delta() return require("usersettings").get("font_delta") or 0 end

function M.change(d)
  if not sock then
    if vim.env.WEZTERM_PANE or vim.fn.has("win32") == 1 then return end -- WezTerm / Windows terminals change the font size themselves
    return vim.notify("Font size can be changed only when nvim runs in kitty", vim.log.levels.WARN)
  end
  local new = math.max(-8, math.min(30, delta() + d))
  if new == delta() then return end
  require("usersettings").set("font_delta", new)
  send(d > 0 and ("+" .. d) or tostring(d))
  vim.notify(("Font size: %s%d"):format(new >= 0 and "+" or "", new), vim.log.levels.INFO, { title = "Editor", id = "fontsize", timeout = 1200 })
end

function M.reset()
  require("usersettings").set("font_delta", 0)
  send("0")
  vim.notify("Font size: default", vim.log.levels.INFO, { title = "Editor", id = "fontsize", timeout = 1200 })
end

function M.setup()
  if not sock then return end
  local function apply()
    if delta() ~= 0 then
      send("0", true)
      send("+" .. delta())
    end
  end
  vim.api.nvim_create_autocmd({ "VimEnter", "VimResume" }, { callback = apply })
  vim.api.nvim_create_autocmd({ "VimLeavePre", "VimSuspend" }, {
    callback = function() if delta() ~= 0 then send("0", true) end end,
  })
end

return M
