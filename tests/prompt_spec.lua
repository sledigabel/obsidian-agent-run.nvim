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

    it("has exactly one newline between base prompt and command prompt", function()
      local result = prompt.compose("summary")
      -- The base prompt ends with "below:", then exactly one \n, then command prompt
      assert.is_not_nil(string.find(result, "below:\nSummarise this document%."))
      -- No double newline between base and command
      assert.is_nil(string.find(result, "below:\n\nSummarise"))
    end)

    it("returns nil and error for unknown command", function()
      local result, err = prompt.compose("nonexistent")
      assert.is_nil(result)
      assert.matches("unknown command", err)
    end)

    it("uses global base_prompt from config", function()
      config.setup({
        base_prompt = "Custom global base prompt.",
        commands = {
          summary = { prompt = "Summarise.", tag = "summary" },
        },
      })
      local result = prompt.compose("summary")
      assert.matches("Custom global base prompt%.", result)
      assert.matches("Summarise%.", result)
      -- Should NOT contain the default delimiter instructions
      assert.is_nil(string.find(result, "BEGIN OUTPUT"))
    end)

    it("uses per-command base_prompt over global", function()
      config.setup({
        base_prompt = "Global base prompt.",
        commands = {
          summary = {
            prompt = "Summarise.",
            tag = "summary",
            base_prompt = "Per-command base prompt.",
          },
        },
      })
      local result = prompt.compose("summary")
      assert.matches("Per%-command base prompt%.", result)
      assert.matches("Summarise%.", result)
      -- Should NOT contain the global base prompt
      assert.is_nil(string.find(result, "Global base prompt"))
    end)

    it("falls back to global when command has no base_prompt", function()
      config.setup({
        base_prompt = "Global base prompt.",
        commands = {
          summary = { prompt = "Summarise.", tag = "summary" },
          detail = {
            prompt = "Give detail.",
            tag = "detail",
            base_prompt = "Detail-specific base prompt.",
          },
        },
      })
      local result = prompt.compose("summary")
      assert.matches("Global base prompt%.", result)
      assert.is_nil(string.find(result, "Detail%-specific"))
    end)
  end)

  describe("compose with template expansion", function()
    it("expands variables after composition using 3-layer merge", function()
      local template = require("obsidian-agent-run.template")
      config.setup({
        base_prompt = "Base for {{author}}.",
        vars = { author = "GlobalAuthor", date = "global-date" },
        commands = {
          summary = {
            prompt = "Summarise {{date}} by {{author}}.",
            tag = "summary",
            vars = { date = "cmd-date" },
          },
        },
      })

      local composed = prompt.compose("summary")

      -- Simulate the 3-layer merge from init.lua
      local cmd_config = config.options.commands["summary"]
      local runtime_vars = { date = "2026-03-26" }
      local vars = vim.tbl_extend("force",
        config.options.vars or {},
        cmd_config.vars or {},
        runtime_vars or {}
      )

      local result, err = template.expand(composed, vars)
      assert.is_nil(err)
      -- Runtime date wins over per-command and global
      assert.matches("2026%-03%-26", result)
      -- Global author wins (not overridden by command or runtime)
      assert.matches("GlobalAuthor", result)
    end)

    it("per-command vars override global vars", function()
      local template = require("obsidian-agent-run.template")
      config.setup({
        base_prompt = "Base.",
        vars = { date = "global-date" },
        commands = {
          summary = {
            prompt = "Date: {{date}}.",
            tag = "summary",
            vars = { date = "cmd-date" },
          },
        },
      })

      local composed = prompt.compose("summary")
      local cmd_config = config.options.commands["summary"]
      local vars = vim.tbl_extend("force",
        config.options.vars or {},
        cmd_config.vars or {},
        {}
      )

      local result, err = template.expand(composed, vars)
      assert.is_nil(err)
      assert.matches("cmd%-date", result)
    end)

    it("errors on unresolved variable after merge", function()
      local template = require("obsidian-agent-run.template")
      config.setup({
        base_prompt = "Base.",
        vars = {},
        commands = {
          summary = {
            prompt = "Date: {{date}}.",
            tag = "summary",
          },
        },
      })

      local composed = prompt.compose("summary")
      local cmd_config = config.options.commands["summary"]
      local vars = vim.tbl_extend("force",
        config.options.vars or {},
        cmd_config.vars or {},
        {}
      )

      local result, err = template.expand(composed, vars)
      assert.is_nil(result)
      assert.matches("date", err)
    end)
  end)
end)
