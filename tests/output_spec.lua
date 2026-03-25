-- tests/output_spec.lua
describe("output", function()
  local output = require("obsidian-agent-run.output")

  after_each(function()
    -- Ensure clean state between tests
    output.close()
  end)

  describe("open", function()
    it("creates a buffer and window", function()
      output.open()
      local state = output._get_state()
      assert.is_not_nil(state.buf)
      assert.is_not_nil(state.win)
      assert.is_true(vim.api.nvim_buf_is_valid(state.buf))
      assert.is_true(vim.api.nvim_win_is_valid(state.win))
    end)

    it("sets buffer options correctly", function()
      output.open()
      local state = output._get_state()
      assert.are.equal("nofile", vim.api.nvim_get_option_value("buftype", { buf = state.buf }))
      assert.is_false(vim.api.nvim_get_option_value("swapfile", { buf = state.buf }))
      assert.are.equal("obsidian-agent-run://output", vim.api.nvim_buf_get_name(state.buf))
    end)

    it("closes previous buffer if still open", function()
      output.open()
      local first_state = output._get_state()
      local first_buf = first_state.buf

      output.open()
      local second_state = output._get_state()
      assert.is_false(vim.api.nvim_buf_is_valid(first_buf))
      assert.is_true(vim.api.nvim_buf_is_valid(second_state.buf))
    end)
  end)

  describe("append", function()
    it("appends lines to the buffer", function()
      output.open()
      output.append({ "line one", "line two" })
      local state = output._get_state()
      local lines = vim.api.nvim_buf_get_lines(state.buf, 0, -1, false)
      assert.are.same({ "line one", "line two" }, lines)
    end)

    it("appends multiple times", function()
      output.open()
      output.append({ "first" })
      output.append({ "second" })
      local state = output._get_state()
      local lines = vim.api.nvim_buf_get_lines(state.buf, 0, -1, false)
      assert.are.same({ "first", "second" }, lines)
    end)

    it("filters out empty strings from jobstart data format", function()
      output.open()
      output.append({ "hello", "" })
      local state = output._get_state()
      local lines = vim.api.nvim_buf_get_lines(state.buf, 0, -1, false)
      assert.are.same({ "hello" }, lines)
    end)

    it("no-ops when lines contain only empty strings", function()
      output.open()
      output.append({ "" })
      local state = output._get_state()
      local lines = vim.api.nvim_buf_get_lines(state.buf, 0, -1, false)
      -- Buffer still has just the initial empty line — nothing was appended
      assert.are.same({ "" }, lines)
    end)

    it("no-ops silently if buffer is invalid", function()
      -- Don't call open() — no buffer exists
      assert.has_no.errors(function()
        output.append({ "should not crash" })
      end)
    end)
  end)

  describe("close", function()
    it("closes window and wipes buffer", function()
      output.open()
      local state = output._get_state()
      local buf = state.buf
      local win = state.win

      output.close()
      assert.is_false(vim.api.nvim_buf_is_valid(buf))
      assert.is_false(vim.api.nvim_win_is_valid(win))
    end)

    it("no-ops silently if already closed", function()
      assert.has_no.errors(function()
        output.close()
      end)
    end)
  end)

  describe("finish", function()
    it("keeps window open on failure", function()
      output.open()
      output.finish(false)
      local state = output._get_state()
      assert.is_true(vim.api.nvim_win_is_valid(state.win))
    end)

    -- Note: auto-close on success uses vim.uv timer which can't be tested
    -- synchronously. We test the failure case and trust the timer logic.
  end)
end)
