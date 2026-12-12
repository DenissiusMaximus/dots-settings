-- F5: run the current file (or the project) in a terminal at the bottom
local M = {}

local by_ft = {
  python = function(f) return { "python3", f } end,
  javascript = function(f) return { "node", f } end,
  typescript = function(f) return { "node", f } end, -- node runs .ts directly (type stripping)
  sh = function(f) return { "bash", f } end,
  bash = function(f) return { "bash", f } end,
  zsh = function(f) return { "zsh", f } end,
  fish = function(f) return { "fish", f } end,
  lua = function(f) return { "nvim", "-l", f } end,
  php = function(f) return { "php", f } end,
  rust = function() return { "cargo", "run" } end,
  go = function(f) return { "go", "run", f } end,
  c = function(f) return { "sh", "-c", ("cc %q -o /tmp/a.out && /tmp/a.out"):format(f) } end,
  cpp = function(f) return { "sh", "-c", ("c++ %q -o /tmp/a.out && /tmp/a.out"):format(f) } end,
}

function M.run()
  vim.cmd("silent! write")
  local file = vim.api.nvim_buf_get_name(0)
  local mk = by_ft[vim.bo.filetype]
  if not mk then
    return vim.notify("Не знаю, як запустити файл типу «" .. vim.bo.filetype .. "»", vim.log.levels.WARN)
  end
  Snacks.terminal(mk(file), { cwd = LazyVim.root(), interactive = false, auto_close = false, win = { position = "bottom" } })
end

return M
