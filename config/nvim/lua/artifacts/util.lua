-- Small helpers shared by the artifact modules. Text is handled per character (one character = one cell).
local M = {}

local CHAR = "[\1-\127\194-\244][\128-\191]*"
M.CHAR = CHAR

function M.chars(s)
  local t = {}
  for ch in tostring(s):gmatch(CHAR) do t[#t + 1] = ch end
  return t
end

function M.len(s)
  local n = 0
  for _ in tostring(s):gmatch(CHAR) do n = n + 1 end
  return n
end

function M.clamp(v, lo, hi) return math.max(lo, math.min(hi, v)) end

-- ease-out cubic, t = 0..1
function M.ease(t) return 1 - (1 - M.clamp(t, 0, 1)) ^ 3 end

-- linear progress 0..1 of something that starts at `delay` and lasts `duration` frames (frame nil = finished)
function M.t(frame, delay, duration)
  if not frame then return 1 end
  return M.clamp((frame - (delay or 0)) / math.max(1, duration or 30), 0, 1)
end

-- cut to w characters with "…" (from_start: keep the end of the text, good for paths)
function M.trunc(s, w, from_start)
  s = tostring(s)
  local n = M.len(s)
  if n <= w then return s end
  if w <= 0 then return "" end
  if w == 1 then return "…" end
  local c = M.chars(s)
  if from_start then return "…" .. table.concat(c, "", n - w + 2, n) end
  return table.concat(c, "", 1, w - 1) .. "…"
end

function M.split_lines(s)
  local out = {}
  for line in (tostring(s) .. "\n"):gmatch("(.-)\n") do out[#out + 1] = line end
  return out
end

-- word wrap to w characters; words longer than w are broken
function M.wrap(s, w)
  w = math.max(1, w)
  local out = {}
  for _, para in ipairs(M.split_lines(s)) do
    local line = ""
    for word in para:gmatch("%S+") do
      while M.len(word) > w do
        if line ~= "" then out[#out + 1] = line; line = "" end
        local c = M.chars(word)
        out[#out + 1] = table.concat(c, "", 1, w)
        word = table.concat(c, "", w + 1)
      end
      if line == "" then line = word
      elseif M.len(line) + 1 + M.len(word) <= w then line = line .. " " .. word
      else out[#out + 1] = line; line = word end
    end
    out[#out + 1] = line
  end
  return out
end

-- git root of the current directory, or the directory itself
function M.root()
  local cwd = vim.fn.getcwd()
  return vim.fs.normalize(vim.fs.root(cwd, ".git") or cwd)
end

-- set by artifacts/check.lua: called as on_git_fail(args, stderr) when a git command fails
M.on_git_fail = nil

-- stdout of `git <args>` run in dir, "" when it fails
function M.git(dir, args)
  local cmd = vim.list_extend({ "git", "-c", "core.quotepath=off" }, args)
  local ok, r = pcall(function() return vim.system(cmd, { cwd = dir, text = true }):wait(10000) end)
  if not (ok and r.code == 0) and M.on_git_fail then M.on_git_fail(args, ok and r.stderr or tostring(r)) end
  return (ok and r.code == 0) and r.stdout or ""
end

-- "diff HEAD --numstat" -> { "diff", "HEAD", "--numstat" }. Whitespace separates arguments; "..." and '...' keep
-- spaces inside one argument (the quotes are dropped).
function M.split_args(s)
  local out, cur, quote, has = {}, {}, nil, false
  for ch in tostring(s):gmatch(".") do
    if quote then
      if ch == quote then quote = nil else cur[#cur + 1] = ch end
    elseif ch == '"' or ch == "'" then
      quote, has = ch, true
    elseif ch:match("%s") then
      if has then out[#out + 1] = table.concat(cur); cur, has = {}, false end
    else
      cur[#cur + 1], has = ch, true
    end
  end
  if has then out[#out + 1] = table.concat(cur) end
  return out
end

-- Space is the leader key (all menus start with it): artifacts never take it
function M.is_leader(lhs)
  local l = lhs:lower()
  return l:find("^<space>") ~= nil or l:find("^<leader>") ~= nil or lhs:sub(1, 1) == " "
end

return M
