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

    it("includes base_prompt in defaults", function()
      config.setup()
      assert.is_string(config.options.base_prompt)
      assert.matches("BEGIN OUTPUT", config.options.base_prompt)
    end)

    it("allows overriding base_prompt", function()
      config.setup({ base_prompt = "Custom base prompt" })
      assert.are.equal("Custom base prompt", config.options.base_prompt)
    end)

    it("allows per-command base_prompt", function()
      config.setup({
        commands = {
          summary = {
            prompt = "Summarise.",
            tag = "summary",
            base_prompt = "Per-command base prompt",
          },
        },
      })
      assert.are.equal("Per-command base prompt", config.options.commands.summary.base_prompt)
    end)

    it("includes args_list in defaults as empty table", function()
      config.setup()
      assert.are.same({}, config.options.args_list)
    end)

    it("allows overriding args_list", function()
      config.setup({ args_list = { "--no-interactive", "--verbose" } })
      assert.are.same({ "--no-interactive", "--verbose" }, config.options.args_list)
    end)

    it("allows per-command agent_cmd", function()
      config.setup({
        commands = {
          summary = {
            prompt = "Summarise.",
            tag = "summary",
            agent_cmd = "claude",
          },
        },
      })
      assert.are.equal("claude", config.options.commands.summary.agent_cmd)
    end)

    it("allows per-command args_list", function()
      config.setup({
        commands = {
          summary = {
            prompt = "Summarise.",
            tag = "summary",
            args_list = { "--model", "sonnet" },
          },
        },
      })
      assert.are.same({ "--model", "sonnet" }, config.options.commands.summary.args_list)
    end)

    it("includes vars in defaults as empty table", function()
      config.setup()
      assert.are.same({}, config.options.vars)
    end)

    it("allows overriding vars", function()
      config.setup({ vars = { author = "Seb" } })
      assert.are.same({ author = "Seb" }, config.options.vars)
    end)

    it("allows per-command vars", function()
      config.setup({
        commands = {
          summary = {
            prompt = "Summarise.",
            tag = "summary",
            vars = { date = "unknown" },
          },
        },
      })
      assert.are.same({ date = "unknown" }, config.options.commands.summary.vars)
    end)
  end)
end)
