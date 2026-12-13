-- Terminal artifacts (lua/artifacts, ARTIFACTS.md). Not a plugin: a spec only to define :Artifact / :ArtifactCheck at startup
-- (config/autocmds.lua is loaded later, after `nvim -c "Artifact x"` would run) and to start the folder watcher.
-- Nothing heavy is required here: the modules load when an artifact is opened.
return {
  {
    dir = vim.fn.stdpath("config") .. "/lua/artifacts",
    name = "artifacts",
    virtual = true,
    init = function()
      vim.api.nvim_create_user_command("Artifact", function(o) require("artifacts").run(o.args) end, {
        nargs = "?",
        complete = function(lead) return require("artifacts").complete(lead) end,
        desc = "Show an artifact (diagram / dashboard): built-in name, project name or file path",
      })
      vim.api.nvim_create_user_command("ArtifactCheck", function(o) require("artifacts.check").command(o.args) end, {
        nargs = "?",
        complete = function(lead) return require("artifacts").complete(lead) end,
        desc = "Check an artifact (no argument: all of the project): errors with file:line, warnings",
      })
      local function watch() vim.schedule(function() require("artifacts.watch").start() end) end
      watch()
      local g = vim.api.nvim_create_augroup("artifacts_watch", { clear = true })
      vim.api.nvim_create_autocmd("DirChanged", { group = g, callback = watch })
      vim.api.nvim_create_autocmd("VimLeavePre", {
        group = g,
        callback = function() if package.loaded["artifacts.watch"] then require("artifacts.watch").stop() end end,
      })
    end,
  },
}
