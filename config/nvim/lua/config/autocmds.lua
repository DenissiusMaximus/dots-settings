-- Open the explorer on start (without stealing focus from the file)
vim.api.nvim_create_autocmd("VimEnter", {
  callback = function()
    if vim.bo.filetype == "gitcommit" or vim.o.diff then return end
    vim.schedule(function() vim.cmd("Neotree show") end)
  end,
})

-- In kitty: small padding while nvim is open, the usual one restored afterwards.
-- Needs in kitty.conf: allow_remote_control socket-only + listen_on unix:@kitty-{kitty_pid}
local sock, win = vim.env.KITTY_LISTEN_ON, vim.env.KITTY_WINDOW_ID
if sock and win and vim.fn.executable("kitty") == 1 then
  local function spacing(v)
    vim.fn.jobstart({ "kitty", "@", "--to", sock, "set-spacing", "--match", "id:" .. win, "padding=" .. v }, { detach = true })
  end
  vim.api.nvim_create_autocmd({ "VimEnter", "VimResume" }, { callback = function() spacing(4) end })
  vim.api.nvim_create_autocmd({ "VimLeavePre", "VimSuspend" }, { callback = function() spacing("default") end })
end
