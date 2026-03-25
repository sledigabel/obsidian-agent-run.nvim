# Per-Command Agent & Args Design

**Date:** 2026-03-25
**Status:** Approved

## Goal

Add an `args_list` config field and make both `agent_cmd` and `args_list` overridable per-command, following the same global-default + per-command-override pattern used by `base_prompt`.

## Config Changes

```lua
require("obsidian-agent-run").setup({
  agent_cmd = "opencode",                  -- global default
  args_list = { "--no-interactive" },      -- global default args (defaults to {})

  commands = {
    summary = {
      prompt = "Summarise this document.",
      tag = "summary",
      agent_cmd = "claude",                -- per-command override
      args_list = { "--model", "sonnet" }, -- per-command override
    },
    rewrite = {
      prompt = "Rewrite this text.",
      tag = "rewrite",
      -- inherits global agent_cmd and args_list
    },
  },
})
```

- `args_list` (top-level): List of string arguments appended to `agent_cmd`. Defaults to `{}`.
- `args_list` (per-command): Optional override. When set, **replaces** the global `args_list` entirely (no merging).
- `agent_cmd` (per-command): Optional override. When set, uses this agent instead of the global one.

## Resolution

Both fields resolve identically to `base_prompt`:

```lua
local agent_cmd = command.agent_cmd or config.options.agent_cmd
local args_list = command.args_list or config.options.args_list
```

## Runner Changes

The runner's `run()` function currently accepts `agent_cmd` as a string and passes `{ agent_cmd }` to `jobstart`. It will additionally accept `args_list` and build the command list:

```lua
-- Current:
function M.run(agent_cmd, prompt, on_complete)
  vim.fn.jobstart({ agent_cmd }, { ... })

-- New:
function M.run(agent_cmd, args_list, prompt, on_complete)
  local cmd = { agent_cmd }
  vim.list_extend(cmd, args_list)
  vim.fn.jobstart(cmd, { ... })
```

## init.lua Changes

`M.run()` resolves `agent_cmd` and `args_list` from config before passing to the runner:

```lua
-- Current:
runner.run(config.options.agent_cmd, full_prompt, function(...) end)

-- New:
local cmd_config = config.options.commands[command_name]
local agent_cmd = cmd_config.agent_cmd or config.options.agent_cmd
local args_list = cmd_config.args_list or config.options.args_list
runner.run(agent_cmd, args_list, full_prompt, function(...) end)
```

## Modules Affected

| Module | Change |
|--------|--------|
| `config.lua` | Add `args_list` to defaults (`{}`). Add optional `agent_cmd` and `args_list` to `ObsidianAgentRunCommand` type. |
| `runner.lua` | Add `args_list` parameter. Build command list via `vim.list_extend({ agent_cmd }, args_list)` for `jobstart`. |
| `init.lua` | Resolve `agent_cmd` and `args_list` per-command before calling `runner.run()`. |

## Modules Not Affected

`prompt.lua`, `output.lua`, `parser.lua`, `buffer.lua`, `plugin/obsidian-agent-run.lua` — no changes.

## Error Handling

No new error cases. Invalid agent commands or args will surface as existing `jobstart` failures (job_id <= 0) or non-zero exit codes — both already handled.
