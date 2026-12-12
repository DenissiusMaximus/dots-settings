-- Pretty Markdown:
--   in the editor (render-markdown): headings with icons and background, tables, checkboxes, code blocks
--   Space m v — reading view (full screen, no line numbers),  Space m p — preview in the browser
--   Space u m — raw text / pretty toggle
return {
  {
    "MeanderingProgrammer/render-markdown.nvim",
    opts = {
      render_modes = { "n", "c", "t" },
      anti_conceal = { enabled = true }, -- the line under the cursor shows raw text for editing
      heading = {
        sign = false,
        icons = { "󰲡  ", "󰲣  ", "󰲥  ", "󰲧  ", "󰲩  ", "󰲫  " },
        width = "full",
        left_pad = 1,
        border = true,
        border_virtual = true,
      },
      code = { sign = false, width = "block", left_pad = 2, right_pad = 2, border = "thick", language_name = true },
      bullet = { icons = { "●", "○", "◆", "◇" } },
      checkbox = {
        enabled = true,
        unchecked = { icon = "󰄱 " },
        checked = { icon = "󰱒 " },
      },
      pipe_table = { preset = "round", cell = "padded" },
      quote = { icon = "▋" },
      dash = { width = "full" },
      link = { enabled = true },
    },
  },
  -- Preview like VS Code: rendered page in the browser, updates as you type, scrolls with the cursor
  {
    "iamcco/markdown-preview.nvim",
    init = function()
      vim.g.mkdp_theme = "dark"
      vim.g.mkdp_auto_close = 1          -- close the page when you leave the file
      vim.g.mkdp_refresh_slow = 0        -- update while typing
      vim.g.mkdp_echo_preview_url = 0
      vim.g.mkdp_page_title = "${name}"
      vim.g.mkdp_preview_options = { sync_scroll_type = "middle", disable_sync_scroll = 0, hide_yaml_meta = 1 }
    end,
  },
}
