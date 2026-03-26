local config = require("obsidian-agent-run.config")
local prompt = require("obsidian-agent-run.prompt")
local runner = require("obsidian-agent-run.runner")
local parser = require("obsidian-agent-run.parser")
local buffer = require("obsidian-agent-run.buffer")
local template = require("obsidian-agent-run.template")

local M = {}

--- Setup the plugin with user options.
---@param opts? ObsidianAgentRunConfig
function M.setup(opts)
  config.setup(opts)
end

--- Run a command by name: compose prompt, execute agent, parse output, insert into buffer.
---@param command_name string
---@param runtime_vars? table<string, string>
function M.run(command_name, runtime_vars)
  -- Validate command exists
  local full_prompt, err = prompt.compose(command_name)
  if not full_prompt then
    vim.notify("ObsidianAgentRun: " .. err, vim.log.levels.ERROR)
    return
  end

  -- Resolve tag from config
  local cmd_config = config.options.commands[command_name]
  local agent_cmd = cmd_config.agent_cmd or config.options.agent_cmd
  local args_list = cmd_config.args_list or config.options.args_list
  local tag = cmd_config.tag

  -- Merge variables: global < per-command < runtime
  local vars = vim.tbl_extend("force",
    config.options.vars or {},
    cmd_config.vars or {},
    runtime_vars or {}
  )

  -- Expand template variables in prompt
  local expanded_prompt, expand_err = template.expand(full_prompt, vars)
  if not expanded_prompt then
    vim.notify("ObsidianAgentRun: " .. expand_err, vim.log.levels.ERROR)
    return
  end

  -- Capture current buffer before async call
  local buf = vim.api.nvim_get_current_buf()

  vim.notify("ObsidianAgentRun: running '" .. command_name .. "'...", vim.log.levels.INFO)

  local started, run_err = runner.run(agent_cmd, args_list, expanded_prompt, function(ok, output, exit_code, last_stderr)
    if not ok then
      local msg = "ObsidianAgentRun: agent exited with code " .. exit_code
      if last_stderr and last_stderr ~= "" then
        msg = msg .. " (" .. last_stderr .. ")"
      end
      vim.notify(msg, vim.log.levels.ERROR)
      return
    end

    local content = parser.extract(output)
    local insert_ok, insert_err = buffer.insert(buf, tag, content)
    if not insert_ok then
      vim.notify("ObsidianAgentRun: " .. insert_err, vim.log.levels.ERROR)
      return
    end

    vim.notify("ObsidianAgentRun: '" .. command_name .. "' complete", vim.log.levels.INFO)
  end)

  if not started then
    vim.notify("ObsidianAgentRun: " .. run_err, vim.log.levels.ERROR)
  end
end

return M
