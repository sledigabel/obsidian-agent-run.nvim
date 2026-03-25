local output = require("obsidian-agent-run.output")

local M = {}

---@type number|nil Job ID of currently running agent
local current_job = nil

--- Run an agent command asynchronously.
---@param agent_cmd string CLI command to execute
---@param args_list string[] Extra CLI arguments appended after agent_cmd
---@param prompt string Full prompt to pipe to stdin
---@param on_complete fun(ok: boolean, output: string, exit_code: number, last_stderr: string) Callback on completion
---@return boolean started Whether the job started successfully
---@return string|nil error Error message on failure
function M.run(agent_cmd, args_list, prompt, on_complete)
  if current_job then
    return false, "An agent is already running"
  end

  output.open()

  local stdout_chunks = {}
  local stderr_last_line = ""

  local cmd = { agent_cmd }
  vim.list_extend(cmd, args_list)

  local job_id = vim.fn.jobstart(cmd, {
    stdin = "pipe",
    stdout_buffered = false,
    stderr_buffered = false,

    on_stdout = function(_, data, _)
      if data then
        for _, chunk in ipairs(data) do
          table.insert(stdout_chunks, chunk)
        end
        output.append(data)
      end
    end,

    on_stderr = function(_, data, _)
      if data then
        for _, line in ipairs(data) do
          if line ~= "" then
            stderr_last_line = line
          end
        end
        output.append(data)
      end
    end,

    on_exit = function(_, exit_code, _)
      current_job = nil
      -- jobstart on_stdout delivers data as a list of lines split by newline.
      -- The last element is "" if the output ended with \n. Join with \n to reconstruct.
      local raw_output = table.concat(stdout_chunks, "\n")
      vim.schedule(function()
        local ok = exit_code == 0
        output.finish(ok)
        if ok then
          on_complete(true, raw_output, exit_code, stderr_last_line)
        else
          on_complete(false, raw_output, exit_code, stderr_last_line)
        end
      end)
    end,
  })

  if job_id <= 0 then
    return false, "Failed to start agent command: " .. agent_cmd
  end

  current_job = job_id

  -- Pipe prompt to stdin and close to signal EOF
  vim.fn.chansend(job_id, prompt)
  vim.fn.chanclose(job_id, "stdin")

  return true, nil
end

--- Check if an agent is currently running.
---@return boolean
function M.is_running()
  return current_job ~= nil
end

return M
