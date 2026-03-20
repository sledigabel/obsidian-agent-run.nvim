-- tests/minimal_init.lua
-- Minimal init.lua for running tests with busted/plenary
vim.cmd([[set runtimepath+=.]])

-- Add plugin lua/ directory to package.path so require() finds our modules
package.path = "./lua/?.lua;./lua/?/init.lua;" .. package.path

-- Add luarocks 5.1 paths so Neovim (LuaJIT) can find busted and dependencies
local handle = io.popen("luarocks --lua-version 5.1 path --lr-path 2>/dev/null")
if handle then
  local lr_path = handle:read("*a"):gsub("%s+$", "")
  handle:close()
  if lr_path ~= "" then
    package.path = package.path .. ";" .. lr_path
  end
end
handle = io.popen("luarocks --lua-version 5.1 path --lr-cpath 2>/dev/null")
if handle then
  local lr_cpath = handle:read("*a"):gsub("%s+$", "")
  handle:close()
  if lr_cpath ~= "" then
    package.cpath = package.cpath .. ";" .. lr_cpath
  end
end
