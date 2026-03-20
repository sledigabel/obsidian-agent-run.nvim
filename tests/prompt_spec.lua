-- tests/prompt_spec.lua
describe("prompt", function()
  local prompt = require("obsidian-agent-run.prompt")
  local config = require("obsidian-agent-run.config")

  before_each(function()
    config.setup({
      agent_cmd = "opencode",
      commands = {
        summary = {
          prompt = "Summarise this document.",
          tag = "summary",
        },
      },
    })
  end)

  describe("compose", function()
    it("returns base prompt + command prompt", function()
      local result = prompt.compose("summary")
      -- Should contain the base prompt delimiter instructions
      assert.matches("---BEGIN OUTPUT---", result)
      assert.matches("---END OUTPUT---", result)
      -- Should contain the command prompt
      assert.matches("Summarise this document%.", result)
    end)

    it("has a newline between base prompt and command prompt", function()
      local result = prompt.compose("summary")
      -- The base prompt ends with instructions, then newline, then command prompt
      assert.matches("below:\n.*Summarise this document%.", result)
    end)

    it("returns nil and error for unknown command", function()
      local result, err = prompt.compose("nonexistent")
      assert.is_nil(result)
      assert.matches("unknown command", err)
    end)
  end)
end)
