if vim.g.loaded_obsidian_agent_run then
  return
end
vim.g.loaded_obsidian_agent_run = true

vim.api.nvim_create_user_command("ObsidianAgentRun", function(opts)
  local command_name = opts.args
  if command_name == "" then
    vim.notify("ObsidianAgentRun: command name required (e.g. :ObsidianAgentRun summary)", vim.log.levels.ERROR)
    return
  end
  require("obsidian-agent-run").run(command_name)
end, {
  desc = "Run an AI agent prompt and capture output into the current buffer",
  nargs = 1,
  complete = function()
    local config = require("obsidian-agent-run.config")
    local keys = vim.tbl_keys(config.options.commands)
    table.sort(keys)
    return keys
  end,
})
