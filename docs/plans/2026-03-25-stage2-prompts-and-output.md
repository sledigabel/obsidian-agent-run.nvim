# Stage 2: Configurable Prompts & Live Output Buffer — Implementation Plan

> **For agentic workers:** REQUIRED: Use superpowers:subagent-driven-development (if subagents available) or superpowers:executing-plans to implement this plan. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Make the base prompt configurable (global + per-command override) and replace stderr `vim.notify` streaming with a live split buffer showing interleaved stdout/stderr.

**Architecture:** Two changes: (1) move the hardcoded `BASE_PROMPT` into config defaults and resolve it per-command in the prompt module, (2) add a new `output.lua` module for split buffer lifecycle and integrate it into the runner. Six tasks total: config, prompt, output module, runner integration, and two test-update passes.

**Tech Stack:** Lua, Neovim API (`vim.api.nvim_create_buf`, `vim.api.nvim_open_win`, `vim.fn.jobstart`, `vim.uv.new_timer`), busted (testing)

**Spec:** `docs/specs/2026-03-25-stage2-prompts-and-output-design.md`

---

## File Structure

| File | Action | Responsibility |
|------|--------|---------------|
| `lua/obsidian-agent-run/config.lua` | Modify | Add `base_prompt` to defaults and types |
| `lua/obsidian-agent-run/prompt.lua` | Modify | Resolve base prompt from config instead of hardcoded constant |
| `lua/obsidian-agent-run/output.lua` | Create | Split buffer lifecycle: open, append, finish, close |
| `lua/obsidian-agent-run/runner.lua` | Modify | Integrate output module, remove stderr `vim.notify` |
| `tests/config_spec.lua` | Modify | Add tests for `base_prompt` default and merging |
| `tests/prompt_spec.lua` | Modify | Add tests for global and per-command base prompt resolution |
| `tests/output_spec.lua` | Create | Tests for output buffer creation, append, finish, close |

---

## Chunk 1: Configurable Base Prompts (config + prompt)

### Task 1: Config — add `base_prompt` field

**Files:**
- Modify: `tests/config_spec.lua`
- Modify: `lua/obsidian-agent-run/config.lua`

- [ ] **Step 1: Write failing tests for base_prompt config**

Add these tests to `tests/config_spec.lua`, inside the existing `describe("setup", ...)` block:

```lua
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
```

- [ ] **Step 2: Run tests to verify they fail**

Run: `make test-file FILE=tests/config_spec.lua`
Expected: FAIL — `base_prompt` is not in defaults

- [ ] **Step 3: Add `base_prompt` to config defaults and types**

Update `lua/obsidian-agent-run/config.lua`:

```lua
local M = {}

---@class ObsidianAgentRunCommand
---@field prompt string The prompt to send to the agent
---@field tag string The HTML comment tag name in the buffer
---@field base_prompt? string Optional per-command base prompt override

---@class ObsidianAgentRunConfig
---@field agent_cmd string CLI command to invoke
---@field base_prompt string Base prompt prepended to every command prompt
---@field commands table<string, ObsidianAgentRunCommand> Named command definitions
M.defaults = {
  agent_cmd = "opencode",
  base_prompt = "You are an assistant integrated into a Neovim plugin.\n"
    .. "Your response MUST be wrapped in the following delimiters exactly as shown.\n"
    .. "Do NOT include anything outside these delimiters in your response.\n"
    .. "\n"
    .. "---BEGIN OUTPUT---\n"
    .. "(your response here)\n"
    .. "---END OUTPUT---\n"
    .. "\n"
    .. "Now, follow the instruction below:",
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

Note: the default `base_prompt` does NOT include a trailing newline — `prompt.compose()` adds the `"\n"` separator.

- [ ] **Step 4: Run tests to verify they pass**

Run: `make test-file FILE=tests/config_spec.lua`
Expected: PASS (all 6 tests)

- [ ] **Step 5: Commit**

```bash
git add lua/obsidian-agent-run/config.lua tests/config_spec.lua
git commit -m "feat: add configurable base_prompt to config defaults

Co-authored-by: OpenCode <noreply@opencode.ai>"
```

---

### Task 2: Prompt — resolve base prompt from config

**Files:**
- Modify: `tests/prompt_spec.lua`
- Modify: `lua/obsidian-agent-run/prompt.lua`

- [ ] **Step 1: Write failing tests for base prompt resolution**

Replace the entire `tests/prompt_spec.lua` with:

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
end)
```

- [ ] **Step 2: Run tests to verify new tests fail**

Run: `make test-file FILE=tests/prompt_spec.lua`
Expected: The 3 new tests (global base_prompt, per-command override, fallback) will fail because `prompt.lua` still uses a hardcoded `BASE_PROMPT` constant that ignores config. The 3 original tests may also fail since the file is fully replaced and depends on `config.options.base_prompt` existing (which it does after Task 1). Expect at least 3 failures.

- [ ] **Step 3: Update prompt module to resolve from config**

Replace `lua/obsidian-agent-run/prompt.lua` with:

```lua
local config = require("obsidian-agent-run.config")

local M = {}

--- Compose the full prompt for a given command name.
--- Resolves the base prompt: per-command override > global config > default.
---@param command_name string Name of the command from config
---@return string|nil prompt The composed prompt, or nil on error
---@return string|nil error Error message if command not found
function M.compose(command_name)
  local cmd = config.options.commands[command_name]
  if not cmd then
    return nil, "unknown command: " .. command_name
  end

  local base = cmd.base_prompt or config.options.base_prompt
  return base .. "\n" .. cmd.prompt, nil
end

return M
```

- [ ] **Step 4: Run tests to verify all pass**

Run: `make test-file FILE=tests/prompt_spec.lua`
Expected: PASS (all 6 tests)

- [ ] **Step 5: Run full test suite**

Run: `make test`
Expected: All tests pass (no regressions)

- [ ] **Step 6: Commit**

```bash
git add lua/obsidian-agent-run/prompt.lua tests/prompt_spec.lua
git commit -m "feat: resolve base prompt from config with per-command override

Co-authored-by: OpenCode <noreply@opencode.ai>"
```

---

## Chunk 2: Live Output Buffer (output module + runner integration)

### Task 3: Output module — buffer lifecycle

**Files:**
- Create: `tests/output_spec.lua`
- Create: `lua/obsidian-agent-run/output.lua`

- [ ] **Step 1: Write failing tests for output module**

Create `tests/output_spec.lua`:

```lua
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
      -- First line is empty from buffer creation, then our lines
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

    -- Note: auto-close on success uses vim.defer_fn which can't be tested
    -- synchronously. We test the failure case and trust the timer logic.
  end)
end)
```

- [ ] **Step 2: Run tests to verify they fail**

Run: `make test-file FILE=tests/output_spec.lua`
Expected: FAIL — module `obsidian-agent-run.output` not found

- [ ] **Step 3: Implement the output module**

Create `lua/obsidian-agent-run/output.lua`:

```lua
local M = {}

---@type number|nil Buffer handle for the output buffer
local buf = nil
---@type number|nil Window handle for the output split
local win = nil
---@type userdata|nil libuv timer handle for auto-close delay
local close_timer = nil
---@type boolean Whether this is the first append (to replace the initial empty line)
local first_append = true

local BUF_NAME = "obsidian-agent-run://output"
local SPLIT_HEIGHT = 15
local AUTO_CLOSE_DELAY_MS = 3000

--- Cancel any pending auto-close timer.
local function cancel_timer()
  if close_timer then
    close_timer:stop()
    close_timer:close()
    close_timer = nil
  end
end

--- Close the output split and wipe the buffer. Cancels any pending auto-close timer.
function M.close()
  cancel_timer()
  if win and vim.api.nvim_win_is_valid(win) then
    vim.api.nvim_win_close(win, true)
  end
  if buf and vim.api.nvim_buf_is_valid(buf) then
    vim.api.nvim_buf_delete(buf, { force = true })
  end
  buf = nil
  win = nil
  first_append = true
end

--- Create a scratch buffer in a bottom split for streaming output.
--- If a previous output buffer exists, closes it first.
function M.open()
  M.close()

  buf = vim.api.nvim_create_buf(false, true)
  if not buf or buf == 0 then
    vim.notify("ObsidianAgentRun: failed to create output buffer", vim.log.levels.WARN)
    buf = nil
    return
  end

  vim.api.nvim_buf_set_name(buf, BUF_NAME)
  vim.api.nvim_set_option_value("buftype", "nofile", { buf = buf })
  vim.api.nvim_set_option_value("bufhidden", "wipe", { buf = buf })
  vim.api.nvim_set_option_value("swapfile", false, { buf = buf })
  vim.api.nvim_set_option_value("modifiable", false, { buf = buf })

  -- Open a bottom split
  vim.cmd("botright " .. SPLIT_HEIGHT .. "split")
  win = vim.api.nvim_get_current_win()
  vim.api.nvim_win_set_buf(win, buf)

  -- Return focus to the previous window
  vim.cmd("wincmd p")

  first_append = true
end

--- Append lines to the output buffer.
--- Handles vim.schedule internally — safe to call directly from job callbacks.
--- No-ops silently if the buffer or window is invalid.
---@param lines string[] List of strings matching jobstart callback data format
function M.append(lines)
  local function do_append()
    if not buf or not vim.api.nvim_buf_is_valid(buf) then
      return
    end

    -- Filter out empty strings (jobstart sends "" as last element when output ends with \n)
    local filtered = {}
    for _, line in ipairs(lines) do
      if line ~= "" then
        table.insert(filtered, line)
      end
    end

    if #filtered == 0 then
      return
    end

    vim.api.nvim_set_option_value("modifiable", true, { buf = buf })

    if first_append then
      -- Replace the initial empty line
      vim.api.nvim_buf_set_lines(buf, 0, -1, false, filtered)
      first_append = false
    else
      vim.api.nvim_buf_set_lines(buf, -1, -1, false, filtered)
    end

    vim.api.nvim_set_option_value("modifiable", false, { buf = buf })

    -- Auto-scroll to bottom if the window is still valid
    if win and vim.api.nvim_win_is_valid(win) then
      local line_count = vim.api.nvim_buf_line_count(buf)
      vim.api.nvim_win_set_cursor(win, { line_count, 0 })
    end
  end

  -- If called from a fast event (job callback), schedule to main loop.
  -- Otherwise (main loop, tests), execute directly.
  if vim.in_fast_event() then
    vim.schedule(do_append)
  else
    do_append()
  end
end

--- Signal that the agent has finished.
--- If ok is true, auto-close the split after a delay. If false, keep it open.
---@param ok boolean Whether the agent exited successfully (exit code 0)
function M.finish(ok)
  if not ok then
    return
  end

  cancel_timer()
  local timer = vim.uv.new_timer()
  close_timer = timer
  timer:start(AUTO_CLOSE_DELAY_MS, 0, vim.schedule_wrap(function()
    timer:stop()
    timer:close()
    close_timer = nil
    M.close()
  end))
end

--- Get internal state for testing. Do not use in production code.
---@return { buf: number|nil, win: number|nil }
function M._get_state()
  return { buf = buf, win = win }
end

return M
```

- [ ] **Step 4: Run tests to verify they pass**

Run: `make test-file FILE=tests/output_spec.lua`
Expected: PASS (all tests)

- [ ] **Step 5: Run full test suite**

Run: `make test`
Expected: All tests pass (no regressions)

- [ ] **Step 6: Commit**

```bash
git add lua/obsidian-agent-run/output.lua tests/output_spec.lua
git commit -m "feat: add output module for live split buffer

Co-authored-by: OpenCode <noreply@opencode.ai>"
```

---

### Task 4: Runner — integrate output module

**Files:**
- Modify: `lua/obsidian-agent-run/runner.lua`

- [ ] **Step 1: Update runner to use output module**

Replace `lua/obsidian-agent-run/runner.lua` with:

```lua
local output = require("obsidian-agent-run.output")

local M = {}

---@type number|nil Job ID of currently running agent
local current_job = nil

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

  output.open()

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
        output.append(data)
      end
    end,

    on_stderr = function(_, data, _)
      if data then
        for _, line in ipairs(data) do
          if line ~= "" then
            stderr_last_line = line
          end
        end
        output.append(data)
      end
    end,

    on_exit = function(_, exit_code, _)
      current_job = nil
      -- jobstart on_stdout delivers data as a list of lines split by newline.
      -- The last element is "" if the output ended with \n. Join with \n to reconstruct.
      local raw_output = table.concat(stdout_chunks, "\n")
      vim.schedule(function()
        local ok = exit_code == 0
        output.finish(ok)
        if ok then
          on_complete(true, raw_output, exit_code, stderr_last_line)
        else
          on_complete(false, raw_output, exit_code, stderr_last_line)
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

Key changes from the original:
- `require("obsidian-agent-run.output")` at the top
- `output.open()` called before `jobstart`
- `on_stdout`: continues accumulating into `stdout_chunks` AND calls `output.append(data)` (no `vim.schedule` needed — `append` handles it internally)
- `on_stderr`: continues tracking `stderr_last_line` AND calls `output.append(data)` (removes `vim.notify`)
- `on_exit`: calls `output.finish(ok)` before invoking `on_complete`

- [ ] **Step 2: Run runner tests**

Run: `make test-file FILE=tests/runner_spec.lua`
Expected: PASS (existing `is_running()` test still passes)

- [ ] **Step 3: Run full test suite**

Run: `make test`
Expected: All tests pass

- [ ] **Step 4: Commit**

```bash
git add lua/obsidian-agent-run/runner.lua
git commit -m "feat: integrate live output buffer into runner

Replace stderr vim.notify streaming with output.append(). Stream both
stdout and stderr to the split buffer while preserving stdout
accumulation for parsing.

Co-authored-by: OpenCode <noreply@opencode.ai>"
```
