-- Review marks in diffview's file list (Space g d): files with marks are listed once more in their own
-- group on top ("◆ Important (2)" with the number of marks and the first note), and get the sign in
-- their usual place too. diffview has no API for extra sections, so its file panel is extended here:
-- one more component on top, filled after diffview has drawn its own sections. diffview has not
-- changed since 2024; every step is guarded, so a different version just shows no group.
local review = require("review")
local M = {}

local function short(s, n)
  return vim.fn.strchars(s) > n and (vim.fn.strcharpart(s, 0, n - 1) .. "…") or s
end

-- marked files of the panel by level: { { level, files = { { entry, count, note } } } }
local function groups(panel)
  local root = panel.adapter and panel.adapter.ctx and panel.adapter.ctx.toplevel
  if not root then return {}, {} end
  local c = review.get(root)
  local by_level, marked = {}, {}
  for _, list in ipairs({ panel.files.conflicting, panel.files.working, panel.files.staged }) do
    for _, f in ipairs(list or {}) do
      local entries = c.files[review.key(f.path)]
      local l = entries and review.file_level(c, f.path)
      if l then
        marked[f] = l
        if review.opt(l, "diff_section") then
          local n, note = 0, nil
          for _, e in ipairs(entries) do
            if e.level == l then
              n = n + 1
              note = note or e.note or (e.whole and "whole file" or "(no note)")
            end
          end
          by_level[l] = by_level[l] or {}
          table.insert(by_level[l], { entry = f, count = n, note = note })
        end
      end
    end
  end
  local out = {}
  for _, l in ipairs(review.levels) do
    if by_level[l] then
      table.sort(by_level[l], function(a, b) return a.entry.path < b.entry.path end) -- stable order
      table.insert(out, { level = l, files = by_level[l] })
    end
  end
  return out, marked, c
end

function M.patch()
  local ok, fp = pcall(require, "diffview.scene.views.diff.file_panel")
  if not ok or fp.FilePanel.review_patched then return end
  local FilePanel = fp.FilePanel
  local renderer, hl, utils = require("diffview.renderer"), require("diffview.hl"), require("diffview.utils")
  FilePanel.review_patched = true
  local update, render, highlight = FilePanel.update_components, FilePanel.render, FilePanel.highlight_file
  local redraw = FilePanel.redraw
  local ns = vim.api.nvim_create_namespace("review_diffview_notes")

  -- the note under each file of the group: virtual lines, so the cursor never lands on them;
  -- they do not wrap, whatever does not fit the panel is just cut off
  function FilePanel:redraw()
    redraw(self)
    pcall(vim.api.nvim_buf_clear_namespace, self.bufid, ns, 0, -1)
    local r = self.review
    if not (r and r.struct) then return end
    pcall(function()
      for i, grp in ipairs(r.groups) do
        local s = r.struct["group" .. i]
        for j, f in ipairs(grp.files) do
          local comp = s.files[j].comp
          if comp.lstart >= 0 then
            vim.api.nvim_buf_set_extmark(self.bufid, ns, comp.lstart, 0, {
              virt_lines = { { { "    " .. f.note, grp.level.hl .. "Note" } } },
            })
          end
        end
      end
    end)
  end

  -- one more component right after the repository path, with a group per level
  function FilePanel:update_components()
    update(self)
    self.review = nil
    local ok2, err = pcall(function()
      local g, marked, c = groups(self)
      if not next(marked) then return end
      self.review = { groups = g, marked = marked, focus = c.data and c.data.focus }
      if #g == 0 then return end
      local schema = { name = "review" }
      for i, grp in ipairs(g) do
        local files = { name = "files" }
        for _, f in ipairs(grp.files) do table.insert(files, { name = "file", context = f.entry }) end
        table.insert(schema, { name = "group" .. i, { name = "title" }, files, { name = "margin" } })
      end
      local top = self.components.comp
      local struct = top:create_component(schema)
      table.insert(top.components, 2, table.remove(top.components)) -- move it on top
      self.review.struct = struct
      local lists = {}
      for i in ipairs(g) do table.insert(lists, struct["group" .. i].files.comp) end
      vim.list_extend(lists, { self.components.conflicting.files.comp, self.components.working.files.comp, self.components.staged.files.comp })
      self.constrain_cursor = renderer.create_cursor_constraint(lists)
    end)
    if not ok2 then self.review = nil; vim.notify_once("review marks: " .. tostring(err), vim.log.levels.DEBUG) end
  end

  function FilePanel:render()
    render(self)
    local r = self.review
    if not r or not self.render_data then return end
    pcall(function()
      -- the sign after every marked file in diffview's own sections
      for _, sec in ipairs({ "conflicting", "working", "staged" }) do
        self.components[sec].files.comp:deep_some(function(comp)
          local l = comp.name == "file" and r.marked[comp.context]
          if l and comp.lines[1] then
            local from = #comp.lines[1]
            comp.lines[1] = comp.lines[1] .. " " .. l.sign
            comp:add_hl(l.hl .. "Sign", 0, from + 1, #comp.lines[1])
          end
        end)
      end
      for i, grp in ipairs(r.groups) do
        local s = r.struct["group" .. i]
        local l, comp = grp.level, s.title.comp
        comp:add_text(l.sign .. " " .. l.label .. " ", l.hl .. "Name")
        comp:add_text("(" .. #grp.files .. ")", "DiffviewFilePanelCounter")
        comp:ln()
        -- topics the user asked to always mark (review.json "focus")
        if i == 1 and type(r.focus) == "table" and #r.focus > 0 then
          comp:add_line(short("focus: " .. table.concat(vim.tbl_map(tostring, r.focus), ", "), 40), "DiffviewFilePanelPath")
        end
        for j, f in ipairs(grp.files) do
          local fc, file = s.files[j].comp, f.entry
          fc:add_text(file.status .. " ", hl.get_git_hl(file.status))
          local icon, icon_hl = hl.get_file_icon(file.basename, file.extension)
          fc:add_text(icon, icon_hl)
          fc:add_text(file.basename, file.active and "DiffviewFilePanelSelected" or l.hl .. "Name")
          fc:add_text(" " .. f.count .. " " .. l.sign, l.hl .. "Sign")
          if file.kind == "staged" then fc:add_text(" staged", "DiffviewFilePanelPath") end
          fc:add_text(" " .. file.parent_path, "DiffviewFilePanelPath")
          fc:ln()
        end
        s.margin.comp:add_line()
      end
    end)
  end

  -- choosing a file in the group keeps the cursor there (diffview would jump to its usual place)
  function FilePanel:highlight_file(file)
    local r = self.review
    if r and r.struct and self:is_open() then
      local ok2, comp = pcall(function()
        return self.components.comp:get_comp_on_line(vim.api.nvim_win_get_cursor(self.winid)[1])
      end)
      if ok2 and comp and comp.context == file and comp.parent and comp.parent.parent and comp.parent.parent.parent == r.struct.comp then
        return utils.update_win(self.winid)
      end
    end
    return highlight(self, file)
  end
end

return M
