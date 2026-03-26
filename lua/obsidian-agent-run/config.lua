local M = {}

---@class ObsidianAgentRunCommand
---@field prompt string The prompt to send to the agent
---@field tag string The HTML comment tag name in the buffer
---@field base_prompt? string Optional per-command base prompt override
---@field agent_cmd? string Optional per-command agent CLI command override
---@field args_list? string[] Optional per-command extra CLI arguments
---@field vars? table<string, string> Optional per-command variable defaults

---@class ObsidianAgentRunConfig
---@field agent_cmd string CLI command to invoke
---@field base_prompt string Base prompt prepended to every command prompt
---@field args_list string[] Extra CLI arguments appended after agent_cmd
---@field vars table<string, string> Global variable defaults for template expansion
---@field commands table<string, ObsidianAgentRunCommand> Named command definitions
M.defaults = {
  agent_cmd = "opencode",
  base_prompt = "You are an assistant integrated into a Neovim plugin.\n"
    .. "Your response MUST be wrapped in the following delimiters exactly as shown.\n"
    .. "Do NOT include anything outside these delimiters in your response.\n"
    .. "\n"
    .. "---BEGIN OUTPUT---\n"
    .. "(your response here)\n"
    .. "---END OUTPUT---\n"
    .. "\n"
    .. "Now, follow the instruction below:",
  args_list = {},
  vars = {},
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
