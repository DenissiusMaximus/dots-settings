-- Ukrainian layout -> Latin keys (same physical keys)
local M = {}
M.lower_ua = "йцукенгшщзхїфівапролджєячсмитьбю"
M.lower_en = "qwertyuiop[]asdfghjkl;'zxcvbnm,."
M.upper_ua = "ЙЦУКЕНГШЩЗХЇФІВАПРОЛДЖЄЯЧСМИТЬБЮ"
M.upper_en = 'QWERTYUIOP{}ASDFGHJKL:"ZXCVBNM<>'

M.map = {}
for _, pair in ipairs({ { M.lower_ua, M.lower_en }, { M.upper_ua, M.upper_en } }) do
  local u, e = vim.fn.split(pair[1], "\\zs"), vim.fn.split(pair[2], "\\zs")
  for i, ch in ipairs(u) do M.map[ch] = e[i] end
end

function M.langmap()
  local function esc(s) return (s:gsub('([;,\\"])', "\\%1")) end
  return esc(M.upper_ua) .. ";" .. esc(M.upper_en) .. "," .. esc(M.lower_ua) .. ";" .. esc(M.lower_en)
end

return M
