-- Watches <git root or cwd>/.nvim/artifacts: an agent writes <name>.lua there and it opens as an artifact tab
-- (or reloads when it is open already). Cheap: one fs_event handle, the heavy modules load only on a file event.
-- While the folder does not exist, the closest existing parent is watched (.nvim, then the root, not recursive)
-- and the watch moves down once the folder appears.
local uv = vim.uv
local M = {}
local st = { seen = {} }

local function isdir(p)
  local s = uv.fs_stat(p)
  return s ~= nil and s.type == "directory"
end

local function stamp(p)
  local s = uv.fs_stat(p)
  return s and (s.mtime.sec .. "." .. s.mtime.nsec .. "." .. s.size)
end

local function close_handle()
  local h = st.handle
  st.handle = nil
  if h and not h:is_closing() then h:stop(); h:close() end
end

function M.stop()
  close_handle()
  local t = st.timer
  st.timer = nil
  if t and not t:is_closing() then t:stop(); t:close() end
end

-- *.lua files of the folder whose size / time changed since the last look
local function scan(dir, silent)
  local changed, req = {}, uv.fs_scandir(dir)
  while req do
    local name, kind = uv.fs_scandir_next(req)
    if not name then break end
    if name:sub(1, 1) ~= "." and name:match("%.lua$") and kind ~= "directory" then
      local p, s = dir .. "/" .. name, stamp(dir .. "/" .. name)
      if s and st.seen[p] ~= s then
        st.seen[p] = s
        if not silent then changed[#changed + 1] = p end
      end
    end
  end
  table.sort(changed)
  return changed
end

local function watch(dir, mode)
  close_handle()
  local h = uv.new_fs_event()
  if not h then return end
  local ok = h:start(dir, {}, function(err, fname)
    if err or (st.mode == "art" and fname and (fname:sub(1, 1) == "." or not fname:match("%.lua$"))) then return end
    -- a writer causes several events: react once, after they settled
    st.timer = st.timer or uv.new_timer()
    st.timer:stop()
    st.timer:start(200, 0, vim.schedule_wrap(M.tick))
  end)
  if not ok then return h:close() end
  st.handle, st.mode = h, mode
end

function M.tick()
  if st.mode == "root" and isdir(st.root .. "/.nvim") then watch(st.root .. "/.nvim", "nvim") end
  if st.mode == "nvim" and isdir(st.dir) then watch(st.dir, "art") end
  if st.mode ~= "art" then return end
  for _, path in ipairs(scan(st.dir)) do require("artifacts").on_file(path) end
end

-- (re)start for the current directory; the files that are already there are not opened
function M.start()
  M.stop()
  local cwd = vim.fn.getcwd()
  st.root = vim.fs.normalize(vim.fs.root(cwd, ".git") or cwd)
  st.dir, st.seen, st.mode = st.root .. "/.nvim/artifacts", {}, nil
  if isdir(st.dir) then
    scan(st.dir, true)
    watch(st.dir, "art")
  elseif isdir(st.root .. "/.nvim") then
    watch(st.root .. "/.nvim", "nvim")
  else
    watch(st.root, "root")
  end
end

return M
