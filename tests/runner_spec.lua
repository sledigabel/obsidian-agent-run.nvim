describe("runner", function()
  local runner = require("obsidian-agent-run.runner")

  describe("is_running", function()
    it("returns false when no job is active", function()
      assert.is_false(runner.is_running())
    end)
  end)
end)
