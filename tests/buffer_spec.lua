-- tests/buffer_spec.lua
describe("buffer", function()
  local buffer = require("obsidian-agent-run.buffer")

  local function create_buf_with_lines(lines)
    local buf = vim.api.nvim_create_buf(false, true)
    vim.api.nvim_buf_set_lines(buf, 0, -1, false, lines)
    return buf
  end

  describe("insert", function()
    it("replaces content between tags", function()
      local buf = create_buf_with_lines({
        "# Title",
        "<!-- AGENT_SUMMARY_BEGIN -->",
        "old content",
        "<!-- AGENT_SUMMARY_END -->",
        "footer",
      })
      local ok, err = buffer.insert(buf, "summary", "new content")
      assert.is_true(ok)
      assert.is_nil(err)
      local lines = vim.api.nvim_buf_get_lines(buf, 0, -1, false)
      assert.are.same({
        "# Title",
        "<!-- AGENT_SUMMARY_BEGIN -->",
        "new content",
        "<!-- AGENT_SUMMARY_END -->",
        "footer",
      }, lines)
    end)

    it("inserts multiline content between tags", function()
      local buf = create_buf_with_lines({
        "<!-- AGENT_SUMMARY_BEGIN -->",
        "<!-- AGENT_SUMMARY_END -->",
      })
      local ok, _ = buffer.insert(buf, "summary", "line 1\nline 2\nline 3")
      assert.is_true(ok)
      local lines = vim.api.nvim_buf_get_lines(buf, 0, -1, false)
      assert.are.same({
        "<!-- AGENT_SUMMARY_BEGIN -->",
        "line 1",
        "line 2",
        "line 3",
        "<!-- AGENT_SUMMARY_END -->",
      }, lines)
    end)

    it("returns error when opening tag not found", function()
      local buf = create_buf_with_lines({
        "# Title",
        "no tags here",
      })
      local ok, err = buffer.insert(buf, "summary", "content")
      assert.is_false(ok)
      assert.is_not_nil(err)
      assert.matches("tag.*not found", err)
    end)

    it("returns error when closing tag not found", function()
      local buf = create_buf_with_lines({
        "<!-- AGENT_SUMMARY_BEGIN -->",
        "no closing tag",
      })
      local ok, err = buffer.insert(buf, "summary", "content")
      assert.is_false(ok)
      assert.matches("closing.*not found", err)
    end)

    it("replaces existing multiline content", function()
      local buf = create_buf_with_lines({
        "<!-- AGENT_SUMMARY_BEGIN -->",
        "old line 1",
        "old line 2",
        "old line 3",
        "<!-- AGENT_SUMMARY_END -->",
      })
      local ok, _ = buffer.insert(buf, "summary", "replaced")
      assert.is_true(ok)
      local lines = vim.api.nvim_buf_get_lines(buf, 0, -1, false)
      assert.are.same({
        "<!-- AGENT_SUMMARY_BEGIN -->",
        "replaced",
        "<!-- AGENT_SUMMARY_END -->",
      }, lines)
    end)

    it("uppercases the tag name for matching", function()
      local buf = create_buf_with_lines({
        "<!-- AGENT_SLACK_BEGIN -->",
        "old",
        "<!-- AGENT_SLACK_END -->",
      })
      local ok, _ = buffer.insert(buf, "slack", "new from slack")
      assert.is_true(ok)
      local lines = vim.api.nvim_buf_get_lines(buf, 0, -1, false)
      assert.are.same({
        "<!-- AGENT_SLACK_BEGIN -->",
        "new from slack",
        "<!-- AGENT_SLACK_END -->",
      }, lines)
    end)
  end)
end)
