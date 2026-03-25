# Stage 1: Single Agent Pipeline — Implementation Plan

> **For agentic workers:** REQUIRED: Use superpowers:subagent-driven-development (if subagents available) or superpowers:executing-plans to implement this plan. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Deliver a minimal end-to-end pipeline that composes a prompt, pipes it to a CLI agent, captures output, parses delimiters, and inserts the result between HTML comment tags in an Obsidian markdown buffer.

**Architecture:** Five focused Lua modules under `lua/obsidian-agent-run/`: config (user options), prompt (composition), runner (async job execution), parser (delimiter extraction), buffer (tag-based insertion). Orchestrated by the `:ObsidianAgentRun` user command.

**Tech Stack:** Lua, Neovim API (`vim.fn.jobstart`, `vim.api.nvim_buf_set_lines`, `vim.notify`), busted (testing)

**Spec:** `docs/specs/2026-03-20-stage1-pipeline-design.md`

---

## File Structure

| File | Responsibility |
|------|---------------|
| `lua/obsidian-agent-run/config.lua` | Modify: add defaults for `agent_cmd` and `commands`, typed annotations |
| `lua/obsidian-agent-run/parser.lua` | Create: extract content between `---BEGIN OUTPUT---` / `---END OUTPUT---` delimiters |
| `lua/obsidian-agent-run/buffer.lua` | Create: find `<!-- AGENT_TAG_START -->` / `<!-- AGENT_TAG_END -->` pairs in current buffer, replace content between them |
| `lua/obsidian-agent-run/prompt.lua` | Create: hardcoded base prompt, compose with command prompt from config |
| `lua/obsidian-agent-run/runner.lua` | Create: async `jobstart` execution, stdin pipe, stderr notify, stdout accumulation |
| `lua/obsidian-agent-run/init.lua` | Modify: wire up the full pipeline |
| `plugin/obsidian-agent-run.lua` | Modify: real command implementation with argument handling |
| `tests/parser_spec.lua` | Create: tests for delimiter extraction |
| `tests/buffer_spec.lua` | Create: tests for tag finding and content replacement |
| `tests/prompt_spec.lua` | Create: tests for prompt composition |
| `tests/config_spec.lua` | Create: tests for config merging |
| `tests/runner_spec.lua` | Create: tests for runner guard logic |
| `tests/minimal_init.lua` | Create: minimal Neovim init for test harness |

---

## Chunk 1: Core Modules (parser, buffer, prompt, config)

### Task 1: Test harness setup

**Files:**
- Create: `tests/minimal_init.lua`

- [ ] **Step 1: Create minimal test init**

```lua
-- tests/minimal_init.lua
-- Minimal init.lua for running tests with busted/plenary
vim.cmd([[set runtimepath+=.]])
```

- [ ] **Step 2: Verify busted is available**

Run: `luarocks list busted`
If not installed: `luarocks install busted`

- [ ] **Step 3: Commit**

```bash
git add tests/minimal_init.lua
git commit -m "test: add minimal init for test harness

Co-authored-by: OpenCode <noreply@opencode.ai>"
```

---

### Task 2: Parser module

**Files:**
- Create: `tests/parser_spec.lua`
- Create: `lua/obsidian-agent-run/parser.lua`

- [ ] **Step 1: Write failing tests for parser**

```lua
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
```

- [ ] **Step 2: Run tests to verify they fail**

Run: `busted tests/parser_spec.lua --helper tests/minimal_init.lua`
Expected: FAIL — `module 'obsidian-agent-run.parser' not found`

- [ ] **Step 3: Implement parser module**

```lua
-- lua/obsidian-agent-run/parser.lua
local M = {}

local BEGIN_DELIMITER = "---BEGIN OUTPUT---"
local END_DELIMITER = "---END OUTPUT---"

--- Extract content between output delimiters.
--- Falls back to raw output if delimiters are not found (lenient mode).
---@param raw string Raw output from agent
---@return string Extracted or raw content
function M.extract(raw)
  local _, begin_end = raw:find(BEGIN_DELIMITER .. "\n", 1, true)
  if not begin_end then
    return raw
  end

  local end_start, _ = raw:find("\n" .. END_DELIMITER, begin_end, true)
  if not end_start then
    return raw
  end

  local content = raw:sub(begin_end + 1, end_start - 1)
  -- Pure Lua trim to avoid dependency on vim.trim in tests
  return content:match("^%s*(.-)%s*$")
end

return M
```

- [ ] **Step 4: Run tests to verify they pass**

Run: `busted tests/parser_spec.lua --helper tests/minimal_init.lua`
Expected: All 6 tests PASS

- [ ] **Step 5: Commit**

```bash
git add lua/obsidian-agent-run/parser.lua tests/parser_spec.lua
git commit -m "feat: add parser module for delimiter extraction

Extracts content between ---BEGIN OUTPUT--- and ---END OUTPUT---
delimiters. Falls back to raw output when delimiters are missing
(lenient mode).

Co-authored-by: OpenCode <noreply@opencode.ai>"
```

---

### Task 3: Buffer module

**Files:**
- Create: `tests/buffer_spec.lua`
- Create: `lua/obsidian-agent-run/buffer.lua`

- [ ] **Step 1: Write failing tests for buffer**

```lua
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
        "<!-- AGENT_SUMMARY_START -->",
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
        "<!-- AGENT_SUMMARY_START -->",
        "new content",
        "<!-- AGENT_SUMMARY_END -->",
        "footer",
      }, lines)
    end)

    it("inserts multiline content between tags", function()
      local buf = create_buf_with_lines({
        "<!-- AGENT_SUMMARY_START -->",
        "<!-- AGENT_SUMMARY_END -->",
      })
      local ok, _ = buffer.insert(buf, "summary", "line 1\nline 2\nline 3")
      assert.is_true(ok)
      local lines = vim.api.nvim_buf_get_lines(buf, 0, -1, false)
      assert.are.same({
        "<!-- AGENT_SUMMARY_START -->",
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
        "<!-- AGENT_SUMMARY_START -->",
        "no closing tag",
      })
      local ok, err = buffer.insert(buf, "summary", "content")
      assert.is_false(ok)
      assert.matches("closing.*not found", err)
    end)

    it("replaces existing multiline content", function()
      local buf = create_buf_with_lines({
        "<!-- AGENT_SUMMARY_START -->",
        "old line 1",
        "old line 2",
        "old line 3",
        "<!-- AGENT_SUMMARY_END -->",
      })
      local ok, _ = buffer.insert(buf, "summary", "replaced")
      assert.is_true(ok)
      local lines = vim.api.nvim_buf_get_lines(buf, 0, -1, false)
      assert.are.same({
        "<!-- AGENT_SUMMARY_START -->",
        "replaced",
        "<!-- AGENT_SUMMARY_END -->",
      }, lines)
    end)
  end)
end)
```

- [ ] **Step 2: Run tests to verify they fail**

Run: `nvim --headless -u tests/minimal_init.lua -c "lua require('busted.runner')({standalone = false})" tests/buffer_spec.lua`
Expected: FAIL — `module 'obsidian-agent-run.buffer' not found`

Note: Buffer tests need Neovim APIs (`nvim_create_buf`, `nvim_buf_set_lines`), so they must run inside Neovim, not standalone busted.

- [ ] **Step 3: Implement buffer module**

```lua
-- lua/obsidian-agent-run/buffer.lua
local M = {}

--- Find the line numbers of the opening and closing tags for a given tag name.
---@param buf number Buffer handle
---@param tag string Tag name (e.g. "summary")
---@return number|nil open_line 0-indexed line of opening tag
---@return number|nil close_line 0-indexed line of closing tag
---@return string|nil error Error message if tags not found
local function find_tag_lines(buf, tag)
  local upper_tag = string.upper(tag)
  local open_pattern = "<!-- AGENT_" .. upper_tag .. "_START -->"
  local close_pattern = "<!-- AGENT_" .. upper_tag .. "_END -->"
  local lines = vim.api.nvim_buf_get_lines(buf, 0, -1, false)

  local open_line, close_line

  for i, line in ipairs(lines) do
    local trimmed = vim.trim(line)
    if trimmed == open_pattern then
      open_line = i - 1  -- 0-indexed
    elseif trimmed == close_pattern then
      close_line = i - 1
    end
  end

  if not open_line then
    return nil, nil, "tag '" .. tag .. "' not found in buffer"
  end
  if not close_line then
    return nil, nil, "closing tag for '" .. tag .. "' not found in buffer"
  end

  return open_line, close_line, nil
end

--- Replace content between agent tags in a buffer.
---@param buf number Buffer handle
---@param tag string Tag name (e.g. "summary")
---@param content string Content to insert (may contain newlines)
---@return boolean ok Whether the insertion succeeded
---@return string|nil error Error message on failure
function M.insert(buf, tag, content)
  local open_line, close_line, err = find_tag_lines(buf, tag)
  if err then
    return false, err
  end

  local new_lines = vim.split(content, "\n", { plain = true })
  -- Atomic replace: delete old content and insert new in one call
  vim.api.nvim_buf_set_lines(buf, open_line + 1, close_line, false, new_lines)

  return true, nil
end

return M
```

- [ ] **Step 4: Run tests to verify they pass**

Run: `nvim --headless -u tests/minimal_init.lua -c "lua require('busted.runner')({standalone = false})" tests/buffer_spec.lua`
Expected: All 5 tests PASS

- [ ] **Step 5: Commit**

```bash
git add lua/obsidian-agent-run/buffer.lua tests/buffer_spec.lua
git commit -m "feat: add buffer module for tag-based content insertion

Finds <!-- AGENT_TAG_START --> / <!-- AGENT_TAG_END --> pairs in a buffer
and atomically replaces content between them.

Co-authored-by: OpenCode <noreply@opencode.ai>"
```

---

### Task 4: Config module update

**Files:**
- Modify: `lua/obsidian-agent-run/config.lua`

- [ ] **Step 1: Update config with real defaults and types**

```lua
-- lua/obsidian-agent-run/config.lua
local M = {}

---@class ObsidianAgentRunCommand
---@field prompt string The prompt to send to the agent
---@field tag string The HTML comment tag name in the buffer

---@class ObsidianAgentRunConfig
---@field agent_cmd string CLI command to invoke
---@field commands table<string, ObsidianAgentRunCommand> Named command definitions
M.defaults = {
  agent_cmd = "opencode",
  commands = {},
}

---@type ObsidianAgentRunConfig
M.options = {}

--- Merge user options with defaults.
---@param opts? ObsidianAgentRunConfig
function M.setup(opts)
  M.options = vim.tbl_deep_extend("force", {}, M.defaults, opts or {})
end

return M
```

- [ ] **Step 2: Write tests for config**

```lua
-- tests/config_spec.lua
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
```

- [ ] **Step 3: Run tests to verify they pass**

Run: `nvim --headless -u tests/minimal_init.lua -c "lua require('busted.runner')({standalone = false})" tests/config_spec.lua`
Expected: All 3 tests PASS

- [ ] **Step 4: Commit**

```bash
git add lua/obsidian-agent-run/config.lua tests/config_spec.lua
git commit -m "feat: add typed config defaults for agent_cmd and commands

Co-authored-by: OpenCode <noreply@opencode.ai>"
```

---

### Task 5: Prompt module

**Files:**
- Create: `tests/prompt_spec.lua`
- Create: `lua/obsidian-agent-run/prompt.lua`

- [ ] **Step 1: Write failing tests for prompt**

```lua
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
```

- [ ] **Step 2: Run tests to verify they fail**

Run: `busted tests/prompt_spec.lua --helper tests/minimal_init.lua`
Expected: FAIL — `module 'obsidian-agent-run.prompt' not found`

- [ ] **Step 3: Implement prompt module**

```lua
-- lua/obsidian-agent-run/prompt.lua
local config = require("obsidian-agent-run.config")

local M = {}

local BASE_PROMPT = [[You are an assistant integrated into a Neovim plugin.
Your response MUST be wrapped in the following delimiters exactly as shown.
Do NOT include anything outside these delimiters in your response.

---BEGIN OUTPUT---
(your response here)
---END OUTPUT---

Now, follow the instruction below:
]]

--- Compose the full prompt for a given command name.
---@param command_name string Name of the command from config
---@return string|nil prompt The composed prompt, or nil on error
---@return string|nil error Error message if command not found
function M.compose(command_name)
  local cmd = config.options.commands[command_name]
  if not cmd then
    return nil, "unknown command: " .. command_name
  end

  return BASE_PROMPT .. "\n" .. cmd.prompt, nil
end

return M
```

- [ ] **Step 4: Run tests to verify they pass**

Run: `busted tests/prompt_spec.lua --helper tests/minimal_init.lua`
Expected: All 3 tests PASS

- [ ] **Step 5: Commit**

```bash
git add lua/obsidian-agent-run/prompt.lua tests/prompt_spec.lua
git commit -m "feat: add prompt module with base prompt and composition

Hardcoded base prompt instructs agent to use output delimiters.
compose() concatenates base prompt with command-specific prompt.

Co-authored-by: OpenCode <noreply@opencode.ai>"
```

---

## Chunk 2: Runner, Wiring, and Command

### Task 6: Runner module

**Files:**
- Create: `lua/obsidian-agent-run/runner.lua`
- Create: `tests/runner_spec.lua`

- [ ] **Step 1: Write failing tests for runner guard logic**

```lua
-- tests/runner_spec.lua
describe("runner", function()
  local runner = require("obsidian-agent-run.runner")

  describe("is_running", function()
    it("returns false when no job is active", function()
      assert.is_false(runner.is_running())
    end)
  end)
end)
```

- [ ] **Step 2: Run tests to verify they fail**

Run: `nvim --headless -u tests/minimal_init.lua -c "lua require('busted.runner')({standalone = false})" tests/runner_spec.lua`
Expected: FAIL — `module 'obsidian-agent-run.runner' not found`

- [ ] **Step 3: Implement runner module**

```lua
-- lua/obsidian-agent-run/runner.lua
local M = {}

---@type number|nil Job ID of currently running agent
local current_job = nil

local NOTIFY_TITLE = "ObsidianAgentRun"

--- Run an agent command asynchronously.
---@param agent_cmd string CLI command to execute
---@param prompt string Full prompt to pipe to stdin
---@param on_complete fun(ok: boolean, output: string, exit_code: number, last_stderr: string) Callback on completion
---@return boolean started Whether the job started successfully
---@return string|nil error Error message on failure
function M.run(agent_cmd, prompt, on_complete)
  if current_job then
    return false, "An agent is already running"
  end

  local stdout_chunks = {}
  local stderr_last_line = ""

  local job_id = vim.fn.jobstart({ agent_cmd }, {
    stdin = "pipe",
    stdout_buffered = false,
    stderr_buffered = false,

    on_stdout = function(_, data, _)
      if data then
        for _, chunk in ipairs(data) do
          table.insert(stdout_chunks, chunk)
        end
      end
    end,

    on_stderr = function(_, data, _)
      if data then
        for _, line in ipairs(data) do
          if line ~= "" then
            stderr_last_line = line
            vim.schedule(function()
              vim.notify("agent: " .. line, vim.log.levels.INFO, {
                title = NOTIFY_TITLE,
                replace = NOTIFY_TITLE,
              })
            end)
          end
        end
      end
    end,

    on_exit = function(_, exit_code, _)
      current_job = nil
      -- jobstart on_stdout delivers data as a list of lines split by newline.
      -- The last element is "" if the output ended with \n. Join with \n to reconstruct.
      local output = table.concat(stdout_chunks, "\n")
      vim.schedule(function()
        if exit_code ~= 0 then
          on_complete(false, output, exit_code, stderr_last_line)
        else
          on_complete(true, output, exit_code, stderr_last_line)
        end
      end)
    end,
  })

  if job_id <= 0 then
    return false, "Failed to start agent command: " .. agent_cmd
  end

  current_job = job_id

  -- Pipe prompt to stdin and close to signal EOF
  vim.fn.chansend(job_id, prompt)
  vim.fn.chanclose(job_id, "stdin")

  return true, nil
end

--- Check if an agent is currently running.
---@return boolean
function M.is_running()
  return current_job ~= nil
end

return M
```

- [ ] **Step 4: Run tests to verify they pass**

Run: `nvim --headless -u tests/minimal_init.lua -c "lua require('busted.runner')({standalone = false})" tests/runner_spec.lua`
Expected: All 1 test PASS

- [ ] **Step 5: Commit**

```bash
git add lua/obsidian-agent-run/runner.lua tests/runner_spec.lua
git commit -m "feat: add async runner module with jobstart

Pipes prompt to agent stdin, streams stderr as replace-style
vim.notify, accumulates stdout, and invokes callback on exit
with last stderr line. Guards against concurrent runs.

Co-authored-by: OpenCode <noreply@opencode.ai>"
```

---

### Task 7: Wire up init.lua with the pipeline

**Files:**
- Modify: `lua/obsidian-agent-run/init.lua`

- [ ] **Step 1: Update init.lua to expose the run function**

```lua
-- lua/obsidian-agent-run/init.lua
local config = require("obsidian-agent-run.config")
local prompt = require("obsidian-agent-run.prompt")
local runner = require("obsidian-agent-run.runner")
local parser = require("obsidian-agent-run.parser")
local buffer = require("obsidian-agent-run.buffer")

local M = {}

--- Setup the plugin with user options.
---@param opts? ObsidianAgentRunConfig
function M.setup(opts)
  config.setup(opts)
end

--- Run a command by name: compose prompt, execute agent, parse output, insert into buffer.
---@param command_name string
function M.run(command_name)
  -- Validate command exists
  local full_prompt, err = prompt.compose(command_name)
  if not full_prompt then
    vim.notify("ObsidianAgentRun: " .. err, vim.log.levels.ERROR)
    return
  end

  -- Resolve tag from config
  local tag = config.options.commands[command_name].tag

  -- Capture current buffer before async call
  local buf = vim.api.nvim_get_current_buf()

  vim.notify("ObsidianAgentRun: running '" .. command_name .. "'...", vim.log.levels.INFO)

  local started, run_err = runner.run(config.options.agent_cmd, full_prompt, function(ok, output, exit_code, last_stderr)
    if not ok then
      local msg = "ObsidianAgentRun: agent exited with code " .. exit_code
      if last_stderr and last_stderr ~= "" then
        msg = msg .. " (" .. last_stderr .. ")"
      end
      vim.notify(msg, vim.log.levels.ERROR)
      return
    end

    local content = parser.extract(output)
    local insert_ok, insert_err = buffer.insert(buf, tag, content)
    if not insert_ok then
      vim.notify("ObsidianAgentRun: " .. insert_err, vim.log.levels.ERROR)
      return
    end

    vim.notify("ObsidianAgentRun: '" .. command_name .. "' complete", vim.log.levels.INFO)
  end)

  if not started then
    vim.notify("ObsidianAgentRun: " .. run_err, vim.log.levels.ERROR)
  end
end

return M
```

- [ ] **Step 2: Commit**

```bash
git add lua/obsidian-agent-run/init.lua
git commit -m "feat: wire up full pipeline in init.lua

M.run() orchestrates: prompt compose -> runner -> parser -> buffer insert.
Handles errors at each stage with vim.notify.

Co-authored-by: OpenCode <noreply@opencode.ai>"
```

---

### Task 8: Update the user command

**Files:**
- Modify: `plugin/obsidian-agent-run.lua`

- [ ] **Step 1: Update command to call the pipeline**

```lua
-- plugin/obsidian-agent-run.lua
if vim.g.loaded_obsidian_agent_run then
  return
end
vim.g.loaded_obsidian_agent_run = true

vim.api.nvim_create_user_command("ObsidianAgentRun", function(opts)
  local command_name = opts.args
  if command_name == "" then
    vim.notify("ObsidianAgentRun: command name required (e.g. :ObsidianAgentRun summary)", vim.log.levels.ERROR)
    return
  end
  require("obsidian-agent-run").run(command_name)
end, {
  desc = "Run an AI agent prompt and capture output into the current buffer",
  nargs = 1,
  complete = function()
    local config = require("obsidian-agent-run.config")
    return vim.tbl_keys(config.options.commands)
  end,
})
```

- [ ] **Step 2: Manual end-to-end test**

1. Add plugin to Neovim config with a test command:
   ```lua
   require("obsidian-agent-run").setup({
     agent_cmd = "cat",  -- echo back stdin for testing
     commands = {
       test = {
         prompt = "---BEGIN OUTPUT---\nhello from agent\n---END OUTPUT---",
         tag = "test",
       },
     },
   })
   ```
2. Open a markdown buffer with:
   ```markdown
   # Test
   <!-- AGENT_TEST_START -->
   <!-- AGENT_TEST_END -->
   ```
3. Run `:ObsidianAgentRun test`
4. Expected: "hello from agent" appears between the tags

- [ ] **Step 3: Commit**

```bash
git add plugin/obsidian-agent-run.lua
git commit -m "feat: wire :ObsidianAgentRun command with tab completion

Command takes a command name argument, dispatches to the pipeline.
Includes tab-completion over configured command names.

Co-authored-by: OpenCode <noreply@opencode.ai>"
```
