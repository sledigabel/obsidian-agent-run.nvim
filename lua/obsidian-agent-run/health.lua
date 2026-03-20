local M = {}

function M.check()
  vim.health.start("obsidian-agent-run")

  -- Check Neovim version
  if vim.fn.has("nvim-0.9.0") == 1 then
    vim.health.ok("Neovim >= 0.9.0")
  else
    vim.health.error("Neovim >= 0.9.0 is required")
  end

  -- Placeholder: agent availability checks will go here
  vim.health.info("Agent checks not yet implemented")
end

return M
