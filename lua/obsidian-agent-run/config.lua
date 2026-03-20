local M = {}

---@class ObsidianAgentRunCommand
---@field prompt string The prompt to send to the agent
---@field tag string The HTML comment tag name in the buffer

---@class ObsidianAgentRunConfig
---@field agent_cmd string CLI command to invoke
---@field commands table<string, ObsidianAgentRunCommand> Named command definitions
M.defaults = {
  agent_cmd = "opencode",
  commands = {},
}

---@type ObsidianAgentRunConfig
M.options = {}

--- Merge user options with defaults.
---@param opts? ObsidianAgentRunConfig
function M.setup(opts)
  M.options = vim.tbl_deep_extend("force", {}, M.defaults, opts or {})
end

return M
