-- lua/obsidian-agent-run/parser.lua
local M = {}

local BEGIN_DELIMITER = "---BEGIN OUTPUT---"
local END_DELIMITER = "---END OUTPUT---"

--- Extract content between output delimiters.
--- Falls back to raw output if delimiters are not found (lenient mode).
---@param raw string Raw output from agent
---@return string Extracted or raw content
function M.extract(raw)
  local _, begin_end = raw:find(BEGIN_DELIMITER .. "\n", 1, true)
  if not begin_end then
    return raw
  end

  local end_start, _ = raw:find("\n" .. END_DELIMITER, begin_end, true)
  if not end_start then
    return raw
  end

  local content = raw:sub(begin_end + 1, end_start - 1)
  -- Pure Lua trim to avoid dependency on vim.trim in tests
  return content:match("^%s*(.-)%s*$")
end

return M
