describe("config", function()
  local config = require("obsidian-agent-run.config")

  before_each(function()
    config.options = {}
  end)

  describe("setup", function()
    it("uses defaults when no opts provided", function()
      config.setup()
      assert.are.equal("opencode", config.options.agent_cmd)
      assert.are.same({}, config.options.commands)
    end)

    it("merges user opts over defaults", function()
      config.setup({
        agent_cmd = "claude",
        commands = {
          summary = { prompt = "Summarise.", tag = "summary" },
        },
      })
      assert.are.equal("claude", config.options.agent_cmd)
      assert.are.equal("Summarise.", config.options.commands.summary.prompt)
    end)

    it("preserves defaults for unspecified keys", function()
      config.setup({ agent_cmd = "codex" })
      assert.are.equal("codex", config.options.agent_cmd)
      assert.are.same({}, config.options.commands)
    end)
  end)
end)
