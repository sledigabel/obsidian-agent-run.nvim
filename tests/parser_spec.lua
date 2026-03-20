-- tests/parser_spec.lua
describe("parser", function()
  local parser = require("obsidian-agent-run.parser")

  describe("extract", function()
    it("extracts content between delimiters", function()
      local raw = "some preamble\n---BEGIN OUTPUT---\nhello world\n---END OUTPUT---\nsome trailing"
      local result = parser.extract(raw)
      assert.are.equal("hello world", result)
    end)

    it("extracts multiline content between delimiters", function()
      local raw = "preamble\n---BEGIN OUTPUT---\nline 1\nline 2\nline 3\n---END OUTPUT---\ntrailing"
      local result = parser.extract(raw)
      assert.are.equal("line 1\nline 2\nline 3", result)
    end)

    it("returns raw output when no delimiters found (lenient)", function()
      local raw = "just some raw agent output\nwith multiple lines"
      local result = parser.extract(raw)
      assert.are.equal(raw, result)
    end)

    it("returns raw output when only BEGIN delimiter found", function()
      local raw = "preamble\n---BEGIN OUTPUT---\ncontent without end"
      local result = parser.extract(raw)
      assert.are.equal(raw, result)
    end)

    it("returns empty string when delimiters are adjacent", function()
      local raw = "preamble\n---BEGIN OUTPUT---\n---END OUTPUT---\ntrailing"
      local result = parser.extract(raw)
      assert.are.equal("", result)
    end)

    it("trims leading and trailing whitespace from extracted content", function()
      local raw = "preamble\n---BEGIN OUTPUT---\n\n  hello  \n\n---END OUTPUT---"
      local result = parser.extract(raw)
      assert.are.equal("hello", result)
    end)
  end)
end)
