local M = {}

---@type number|nil Buffer handle for the output buffer
local buf = nil
---@type number|nil Window handle for the output split
local win = nil
---@type userdata|nil libuv timer handle for auto-close delay
local close_timer = nil
---@type boolean Whether this is the first append (to replace the initial empty line)
local first_append = true

local BUF_NAME = "obsidian-agent-run://output"
local SPLIT_HEIGHT = 15
local AUTO_CLOSE_DELAY_MS = 3000

--- Cancel any pending auto-close timer.
local function cancel_timer()
  if close_timer then
    close_timer:stop()
    close_timer:close()
    close_timer = nil
  end
end

--- Close the output split and wipe the buffer. Cancels any pending auto-close timer.
function M.close()
  cancel_timer()
  if win and vim.api.nvim_win_is_valid(win) then
    vim.api.nvim_win_close(win, true)
  end
  if buf and vim.api.nvim_buf_is_valid(buf) then
    vim.api.nvim_buf_delete(buf, { force = true })
  end
  buf = nil
  win = nil
  first_append = true
end

--- Create a scratch buffer in a bottom split for streaming output.
--- If a previous output buffer exists, closes it first.
function M.open()
  M.close()

  buf = vim.api.nvim_create_buf(false, true)
  if not buf or buf == 0 then
    vim.notify("ObsidianAgentRun: failed to create output buffer", vim.log.levels.WARN)
    buf = nil
    return
  end

  vim.api.nvim_buf_set_name(buf, BUF_NAME)
  vim.api.nvim_set_option_value("buftype", "nofile", { buf = buf })
  vim.api.nvim_set_option_value("bufhidden", "wipe", { buf = buf })
  vim.api.nvim_set_option_value("swapfile", false, { buf = buf })
  vim.api.nvim_set_option_value("modifiable", false, { buf = buf })

  -- Open a bottom split
  vim.cmd("botright " .. SPLIT_HEIGHT .. "split")
  win = vim.api.nvim_get_current_win()
  vim.api.nvim_win_set_buf(win, buf)

  -- Return focus to the previous window
  vim.cmd("wincmd p")

  first_append = true
end

--- Append lines to the output buffer.
--- Handles vim.schedule internally — safe to call directly from job callbacks.
--- No-ops silently if the buffer or window is invalid.
---@param lines string[] List of strings matching jobstart callback data format
function M.append(lines)
  local function do_append()
    if not buf or not vim.api.nvim_buf_is_valid(buf) then
      return
    end

    -- Filter out empty strings (jobstart sends "" as last element when output ends with \n)
    local filtered = {}
    for _, line in ipairs(lines) do
      if line ~= "" then
        table.insert(filtered, line)
      end
    end

    if #filtered == 0 then
      return
    end

    vim.api.nvim_set_option_value("modifiable", true, { buf = buf })

    if first_append then
      -- Replace the initial empty line
      vim.api.nvim_buf_set_lines(buf, 0, -1, false, filtered)
      first_append = false
    else
      vim.api.nvim_buf_set_lines(buf, -1, -1, false, filtered)
    end

    vim.api.nvim_set_option_value("modifiable", false, { buf = buf })

    -- Auto-scroll to bottom if the window is still valid
    if win and vim.api.nvim_win_is_valid(win) then
      local line_count = vim.api.nvim_buf_line_count(buf)
      vim.api.nvim_win_set_cursor(win, { line_count, 0 })
    end
  end

  -- If called from a fast event (job callback), schedule to main loop.
  -- Otherwise (main loop, tests), execute directly.
  if vim.in_fast_event() then
    vim.schedule(do_append)
  else
    do_append()
  end
end

--- Signal that the agent has finished.
--- If ok is true, auto-close the split after a delay. If false, keep it open.
---@param ok boolean Whether the agent exited successfully (exit code 0)
function M.finish(ok)
  if not ok then
    return
  end

  cancel_timer()
  local timer = vim.uv.new_timer()
  close_timer = timer
  timer:start(AUTO_CLOSE_DELAY_MS, 0, vim.schedule_wrap(function()
    timer:stop()
    timer:close()
    close_timer = nil
    M.close()
  end))
end

--- Get internal state for testing. Do not use in production code.
---@return { buf: number|nil, win: number|nil }
function M._get_state()
  return { buf = buf, win = win }
end

return M
