if vim.g.loaded_obsidian_agent_run then
  return
end
vim.g.loaded_obsidian_agent_run = true

vim.api.nvim_create_user_command("ObsidianAgentRun", function(opts)
  vim.notify("ObsidianAgentRun: not yet implemented", vim.log.levels.INFO)
end, {
  desc = "Run an AI agent prompt and capture output into the current buffer",
  nargs = "?",
})
