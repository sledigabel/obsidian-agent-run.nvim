# Stage 2 Design: Configurable Base Prompts & Live Output Buffer

**Date:** 2026-03-25
**Status:** Approved

## Goal

Two enhancements to the Stage 1 pipeline:

1. Make the base prompt configurable at global and per-command levels, replacing the hardcoded constant.
2. Replace stderr `vim.notify` streaming with a live split buffer that shows both stdout and stderr in real time, auto-closing on success.

## Feature 1: Configurable Base Prompts

### Config Changes

Add `base_prompt` to the top-level config and as an optional field on each command:

```lua
require("obsidian-agent-run").setup({
  agent_cmd = "opencode",

  -- Global base prompt (optional, has a sensible default)
  base_prompt = "You are an assistant integrated into a Neovim plugin.\n...",

  commands = {
    summary = {
      prompt = "Summarise the following document...",
      tag = "summary",
      base_prompt = "...",  -- Optional: overrides the global base_prompt for this command
    },
  },
})
```

- `base_prompt` (top-level): Replaces the hardcoded `BASE_PROMPT` constant. Defaults to the current hardcoded text (delimiter instructions included).
- `base_prompt` (per-command): Optional override. When set, this command uses its own base prompt instead of the global one.

### Prompt Module Changes

- The hardcoded `BASE_PROMPT` constant moves to `config.defaults.base_prompt`. The default value does **not** include a trailing newline -- the concatenation logic adds one.
- `prompt.compose(command_name)` resolves the base prompt as: `command.base_prompt or config.options.base_prompt`.
- Composition remains: `resolved_base_prompt .. "\n" .. command.prompt`.

### Delimiters

Delimiters (`---BEGIN OUTPUT---` / `---END OUTPUT---`) remain fixed in the parser. They are not configurable. If a user customizes the base prompt, they are responsible for including delimiter instructions -- the parser behavior does not change.

## Feature 2: Live Output Buffer

### New Module: `output.lua`

A new `lua/obsidian-agent-run/output.lua` module that manages a scratch buffer in a bottom split for streaming agent output.

**API:**

| Function | Purpose |
|----------|---------|
| `output.open()` | Create scratch buffer + bottom split. If a previous output buffer exists, close it first. Returns nothing -- failure is non-fatal. |
| `output.append(lines)` | Append lines to the output buffer. `lines` is a list of strings matching the `jobstart` callback `data` format. Handles `vim.schedule` internally -- safe to call directly from job callbacks. No-ops silently if buffer/window is invalid. |
| `output.finish(ok)` | `ok=true`: auto-close split after ~3 second delay via `vim.defer_fn`. `ok=false`: stay open. If a new run starts during the delay, `output.open()` cancels the pending timer and closes the old buffer. |
| `output.close()` | Close the split and wipe the buffer immediately. Cancels any pending auto-close timer. |

**Buffer properties:**

- `buftype=nofile`, `bufhidden=wipe`, `swapfile=false`
- `modifiable` toggled: set `true` only while appending, `false` otherwise
- Buffer name: `obsidian-agent-run://output`
- Split: bottom, ~15 lines height
- Auto-scrolls to the bottom as new lines arrive

### Runner Changes

The runner integrates with the output module:

- On job start: call `output.open()`.
- `on_stdout`: **continue accumulating chunks** into `stdout_chunks` for later parsing (unchanged), **and also** call `output.append(data)` to stream to the output buffer.
- `on_stderr`: call `output.append(data)` to stream stderr lines to the buffer. Remove the existing `vim.notify` calls for stderr.
- `on_exit`: call `output.finish(ok)` where `ok` reflects the **agent exit code only** (`exit_code == 0`). The output buffer reflects agent success/failure, not downstream parsing or buffer insertion results. This is intentional: `output.finish()` runs at exit time, before parsing occurs.

### init.lua Changes

No changes. The brief `vim.notify` messages ("running '...'", "'...' complete") remain as status signals. The output module is managed entirely by the runner.

## Updated Data Flow

```
:ObsidianAgentRun <command_name>
    │
    ▼
prompt.compose(command_name)
    │  resolves: command.base_prompt or config.options.base_prompt
    │  concatenates: resolved_base_prompt + "\n" + command.prompt
    │
    ▼
runner.run(agent_cmd, prompt, on_complete)
    │  output.open()             -- open bottom split
    │  jobstart + stdin pipe
    │
    ├─ on_stdout → stdout_chunks accumulate (unchanged) + output.append(lines)
    ├─ on_stderr → output.append(lines)
    │
    └─ on_exit
         │  output.finish(ok)    -- auto-close on success, stay open on error
         │
         ▼
       parser.extract(stdout)
         │
         ▼
       buffer.insert(buf, tag, content)
```

## Error Handling

Additions and changes to the Stage 1 error table:

| Scenario | Behaviour |
|----------|-----------|
| `output.open()` fails | Log via `vim.notify`, continue the run without the output buffer |
| `output.append()` on closed/invalid buffer | Silent no-op |
| User closes split mid-run | `output.append()` and `output.finish()` detect invalid window, no-op silently |
| Previous output buffer still open | `output.open()` closes it first, then opens fresh |

All Stage 1 error handling remains unchanged.

## Modules Affected

| Module | Change |
|--------|--------|
| `config.lua` | Add `base_prompt` to defaults and `ObsidianAgentRunConfig` type. Add optional `base_prompt` to `ObsidianAgentRunCommand` type. |
| `prompt.lua` | Remove hardcoded `BASE_PROMPT`. Resolve base prompt from config (per-command or global). |
| `runner.lua` | Replace stderr `vim.notify` with `output.append()`. Call `output.open()` on start, `output.finish()` on exit. |
| `output.lua` | **New module.** Split buffer lifecycle: open, append, finish, close. |
| `init.lua` | No changes. |
| `parser.lua` | No changes. |
| `buffer.lua` | No changes. |
| `plugin/obsidian-agent-run.lua` | No changes. |

## Out of Scope (Future Stages)

- Configurable split height or position
- Syntax highlighting in the output buffer
- Keybindings in the output buffer
- Configurable delimiters
- Multiple agent support (different `agent_cmd` per command)
- Multiple concurrent runs
- Buffer content passed as context to the agent
