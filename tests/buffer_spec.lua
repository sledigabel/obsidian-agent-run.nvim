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
        "<!-- agent:summary -->",
        "old content",
        "<!-- /agent:summary -->",
        "footer",
      })
      local ok, err = buffer.insert(buf, "summary", "new content")
      assert.is_true(ok)
      assert.is_nil(err)
      local lines = vim.api.nvim_buf_get_lines(buf, 0, -1, false)
      assert.are.same({
        "# Title",
        "<!-- agent:summary -->",
        "new content",
        "<!-- /agent:summary -->",
        "footer",
      }, lines)
    end)

    it("inserts multiline content between tags", function()
      local buf = create_buf_with_lines({
        "<!-- agent:summary -->",
        "<!-- /agent:summary -->",
      })
      local ok, _ = buffer.insert(buf, "summary", "line 1\nline 2\nline 3")
      assert.is_true(ok)
      local lines = vim.api.nvim_buf_get_lines(buf, 0, -1, false)
      assert.are.same({
        "<!-- agent:summary -->",
        "line 1",
        "line 2",
        "line 3",
        "<!-- /agent:summary -->",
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
        "<!-- agent:summary -->",
        "no closing tag",
      })
      local ok, err = buffer.insert(buf, "summary", "content")
      assert.is_false(ok)
      assert.matches("closing.*not found", err)
    end)

    it("replaces existing multiline content", function()
      local buf = create_buf_with_lines({
        "<!-- agent:summary -->",
        "old line 1",
        "old line 2",
        "old line 3",
        "<!-- /agent:summary -->",
      })
      local ok, _ = buffer.insert(buf, "summary", "replaced")
      assert.is_true(ok)
      local lines = vim.api.nvim_buf_get_lines(buf, 0, -1, false)
      assert.are.same({
        "<!-- agent:summary -->",
        "replaced",
        "<!-- /agent:summary -->",
      }, lines)
    end)
  end)
end)
