-- lua/obsidian-agent-run/buffer.lua
local M = {}

--- Find the line numbers of the opening and closing tags for a given tag name.
---@param buf number Buffer handle
---@param tag string Tag name (e.g. "summary")
---@return number|nil open_line 0-indexed line of opening tag
---@return number|nil close_line 0-indexed line of closing tag
---@return string|nil error Error message if tags not found
local function find_tag_lines(buf, tag)
  local upper_tag = string.upper(tag)
  local open_pattern = "<!-- AGENT_" .. upper_tag .. "_START -->"
  local close_pattern = "<!-- AGENT_" .. upper_tag .. "_END -->"
  local lines = vim.api.nvim_buf_get_lines(buf, 0, -1, false)

  local open_line, close_line

  for i, line in ipairs(lines) do
    local trimmed = vim.trim(line)
    if trimmed == open_pattern then
      open_line = i - 1 -- 0-indexed
    elseif trimmed == close_pattern then
      close_line = i - 1
    end
  end

  if not open_line then
    return nil, nil, "tag '" .. tag .. "' not found in buffer"
  end
  if not close_line then
    return nil, nil, "closing tag for '" .. tag .. "' not found in buffer"
  end

  return open_line, close_line, nil
end

--- Replace content between agent tags in a buffer.
---@param buf number Buffer handle
---@param tag string Tag name (e.g. "summary")
---@param content string Content to insert (may contain newlines)
---@return boolean ok Whether the insertion succeeded
---@return string|nil error Error message on failure
function M.insert(buf, tag, content)
  local open_line, close_line, err = find_tag_lines(buf, tag)
  if err then
    return false, err
  end

  local new_lines = vim.split(content, "\n", { plain = true })
  -- Atomic replace: delete old content and insert new in one call
  vim.api.nvim_buf_set_lines(buf, open_line + 1, close_line, false, new_lines)

  return true, nil
end

return M
