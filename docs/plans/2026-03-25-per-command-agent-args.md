# Per-Command Agent & Args — Implementation Plan

> **For agentic workers:** REQUIRED: Use superpowers:subagent-driven-development (if subagents available) or superpowers:executing-plans to implement this plan. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Add `args_list` config field and make both `agent_cmd` and `args_list` overridable per-command, then pass them through to `jobstart`.

**Architecture:** Three small changes: (1) add `args_list` to config defaults and per-command types, (2) update runner to accept and use `args_list`, (3) update init.lua to resolve both fields per-command. Same override pattern as `base_prompt`.

**Tech Stack:** Lua, Neovim API (`vim.fn.jobstart`, `vim.list_extend`), busted (testing)

**Spec:** `docs/specs/2026-03-25-per-command-agent-args-design.md`

---

## File Structure

| File | Action | Responsibility |
|------|--------|---------------|
| `lua/obsidian-agent-run/config.lua` | Modify | Add `args_list` default, add optional `agent_cmd` and `args_list` to command type |
| `lua/obsidian-agent-run/runner.lua` | Modify | Accept `args_list` param, build command list for `jobstart` |
| `lua/obsidian-agent-run/init.lua` | Modify | Resolve `agent_cmd` and `args_list` per-command |
| `tests/config_spec.lua` | Modify | Tests for `args_list` and per-command `agent_cmd` |

---

## Chunk 1: Config, Runner, Init

### Task 1: Config — add `args_list` and per-command `agent_cmd`

**Files:**
- Modify: `tests/config_spec.lua`
- Modify: `lua/obsidian-agent-run/config.lua`

- [ ] **Step 1: Write failing tests**

Add these tests to `tests/config_spec.lua`, inside the existing `describe("setup", ...)` block:

```lua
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
```

- [ ] **Step 2: Run tests to verify they fail**

Run: `make test-file FILE=tests/config_spec.lua`
Expected: FAIL — `args_list` is not in defaults

- [ ] **Step 3: Update config**

Replace `lua/obsidian-agent-run/config.lua` with:

```lua
local M = {}

---@class ObsidianAgentRunCommand
---@field prompt string The prompt to send to the agent
---@field tag string The HTML comment tag name in the buffer
---@field base_prompt? string Optional per-command base prompt override
---@field agent_cmd? string Optional per-command agent command override
---@field args_list? string[] Optional per-command args override

---@class ObsidianAgentRunConfig
---@field agent_cmd string CLI command to invoke
---@field args_list string[] Arguments appended to agent_cmd
---@field base_prompt string Base prompt prepended to every command prompt
---@field commands table<string, ObsidianAgentRunCommand> Named command definitions
M.defaults = {
  agent_cmd = "opencode",
  args_list = {},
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

- [ ] **Step 4: Run tests to verify they pass**

Run: `make test-file FILE=tests/config_spec.lua`
Expected: PASS (all 10 tests)

- [ ] **Step 5: Commit**

```bash
git add lua/obsidian-agent-run/config.lua tests/config_spec.lua
git commit -m "feat: add args_list and per-command agent_cmd to config

Co-authored-by: OpenCode <noreply@opencode.ai>"
```

---

### Task 2: Runner — accept `args_list` parameter

**Files:**
- Modify: `lua/obsidian-agent-run/runner.lua`

- [ ] **Step 1: Update runner to accept and use args_list**

Replace `lua/obsidian-agent-run/runner.lua` with:

```lua
local output = require("obsidian-agent-run.output")

local M = {}

---@type number|nil Job ID of currently running agent
local current_job = nil

--- Run an agent command asynchronously.
---@param agent_cmd string CLI command to execute
---@param args_list string[] Arguments to append to agent_cmd
---@param prompt string Full prompt to pipe to stdin
---@param on_complete fun(ok: boolean, output: string, exit_code: number, last_stderr: string) Callback on completion
---@return boolean started Whether the job started successfully
---@return string|nil error Error message on failure
function M.run(agent_cmd, args_list, prompt, on_complete)
  if current_job then
    return false, "An agent is already running"
  end

  output.open()

  local stdout_chunks = {}
  local stderr_last_line = ""

  local cmd = { agent_cmd }
  vim.list_extend(cmd, args_list)

  local job_id = vim.fn.jobstart(cmd, {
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

Key changes:
- New `args_list` parameter (second position, after `agent_cmd`)
- Build command list: `local cmd = { agent_cmd }` then `vim.list_extend(cmd, args_list)`
- Pass `cmd` to `jobstart` instead of `{ agent_cmd }`

- [ ] **Step 2: Run full test suite**

Run: `make test`
Expected: All tests pass (runner signature change doesn't break anything since no other test calls `runner.run()` directly)

- [ ] **Step 3: Commit**

```bash
git add lua/obsidian-agent-run/runner.lua
git commit -m "feat: add args_list parameter to runner

Co-authored-by: OpenCode <noreply@opencode.ai>"
```

---

### Task 3: Init — resolve agent_cmd and args_list per-command

**Files:**
- Modify: `lua/obsidian-agent-run/init.lua`

- [ ] **Step 1: Update init.lua to resolve per-command**

Replace `lua/obsidian-agent-run/init.lua` with:

```lua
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

  -- Resolve per-command config
  local cmd_config = config.options.commands[command_name]
  local agent_cmd = cmd_config.agent_cmd or config.options.agent_cmd
  local args_list = cmd_config.args_list or config.options.args_list
  local tag = cmd_config.tag

  -- Capture current buffer before async call
  local buf = vim.api.nvim_get_current_buf()

  vim.notify("ObsidianAgentRun: running '" .. command_name .. "'...", vim.log.levels.INFO)

  local started, run_err = runner.run(agent_cmd, args_list, full_prompt, function(ok, output, exit_code, last_stderr)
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

Key changes:
- Resolve `agent_cmd`, `args_list`, and `tag` from `cmd_config` with global fallback
- Pass `args_list` as second argument to `runner.run()`

- [ ] **Step 2: Run full test suite**

Run: `make test`
Expected: All tests pass (no regressions)

- [ ] **Step 3: Commit**

```bash
git add lua/obsidian-agent-run/init.lua
git commit -m "feat: resolve agent_cmd and args_list per-command in init

Co-authored-by: OpenCode <noreply@opencode.ai>"
```
