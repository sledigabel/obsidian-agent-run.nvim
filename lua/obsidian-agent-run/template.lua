local M = {}

--- Expand {{variable}} placeholders in text using provided variables.
--- Errors if any placeholder has no matching key in vars.
---@param text string The text containing {{variable}} placeholders
---@param vars table<string, string> Variable name -> value mapping
---@return string|nil expanded The expanded text, or nil on error
---@return string|nil error Error message if unresolved variables remain
function M.expand(text, vars)
  -- First pass: collect all placeholder names
  local all_keys = {}
  for key in text:gmatch("{{([%w_]+)}}") do
    all_keys[key] = true
  end

  -- Check for unresolved variables
  local unresolved = {}
  for key in pairs(all_keys) do
    if vars[key] == nil then
      table.insert(unresolved, key)
    end
  end

  if #unresolved > 0 then
    table.sort(unresolved)
    return nil, "unresolved variables: " .. table.concat(unresolved, ", ")
  end

  -- Replace all placeholders
  local result = text:gsub("{{([%w_]+)}}", function(key)
    return vars[key]
  end)

  return result, nil
end

return M
