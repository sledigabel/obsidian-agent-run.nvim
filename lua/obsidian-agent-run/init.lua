local config = require("obsidian-agent-run.config")

local M = {}

--- Setup the plugin with user options.
---@param opts? ObsidianAgentRunConfig
function M.setup(opts)
  config.setup(opts)
end

return M
