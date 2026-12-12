-- Open the explorer on start (without stealing focus from the file)
vim.api.nvim_create_autocmd("VimEnter", {
  callback = function()
    if vim.bo.filetype == "gitcommit" or vim.o.diff then return end
    vim.schedule(function() vim.cmd("Neotree show") end)
  end,
})
