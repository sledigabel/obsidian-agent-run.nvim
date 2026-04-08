if vim.g.loaded_obsidian_agent_run then
  return
end
vim.g.loaded_obsidian_agent_run = true

vim.api.nvim_create_user_command("ObsidianAgentRun", function(opts)
  local args = vim.split(opts.args, "%s+", { trimempty = true })

  if #args == 0 then
    vim.notify("ObsidianAgentRun: command name required (e.g. :ObsidianAgentRun summary)", vim.log.levels.ERROR)
    return
  end

  local command_name = args[1]
  local runtime_vars = {}

  for i = 2, #args do
    local key, value = args[i]:match("^([%w_]+)=(.+)$")
    if not key then
      vim.notify("ObsidianAgentRun: invalid argument '" .. args[i] .. "' (expected key=value)", vim.log.levels.ERROR)
      return
    end
    runtime_vars[key] = value
  end

  require("obsidian-agent-run").run(command_name, runtime_vars)
end, {
  desc = "Run an AI agent prompt and capture output into the current buffer",
  nargs = "+",
  complete = function()
    local config = require("obsidian-agent-run.config")
    local keys = vim.tbl_keys(config.options.commands)
    table.sort(keys)
    return keys
  end,
})
