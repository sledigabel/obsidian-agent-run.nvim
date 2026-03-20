local config = require("obsidian-agent-run.config")

local M = {}

local BASE_PROMPT = [[You are an assistant integrated into a Neovim plugin.
Your response MUST be wrapped in the following delimiters exactly as shown.
Do NOT include anything outside these delimiters in your response.

---BEGIN OUTPUT---
(your response here)
---END OUTPUT---

Now, follow the instruction below:
]]

--- Compose the full prompt for a given command name.
---@param command_name string Name of the command from config
---@return string|nil prompt The composed prompt, or nil on error
---@return string|nil error Error message if command not found
function M.compose(command_name)
  local cmd = config.options.commands[command_name]
  if not cmd then
    return nil, "unknown command: " .. command_name
  end

  return BASE_PROMPT .. "\n" .. cmd.prompt, nil
end

return M
