local config = require("obsidian-agent-run.config")

local M = {}

--- Compose the full prompt for a given command name.
--- Resolves the base prompt: per-command override > global config > default.
---@param command_name string Name of the command from config
---@return string|nil prompt The composed prompt, or nil on error
---@return string|nil error Error message if command not found
function M.compose(command_name)
  local cmd = config.options.commands[command_name]
  if not cmd then
    return nil, "unknown command: " .. command_name
  end

  local base = cmd.base_prompt or config.options.base_prompt
  return base .. "\n" .. cmd.prompt, nil
end

return M
