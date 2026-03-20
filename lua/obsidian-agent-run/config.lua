local M = {}

---@class ObsidianAgentRunConfig
M.defaults = {}

---@type ObsidianAgentRunConfig
M.options = {}

--- Merge user options with defaults.
---@param opts? ObsidianAgentRunConfig
function M.setup(opts)
  M.options = vim.tbl_deep_extend("force", {}, M.defaults, opts or {})
end

return M
