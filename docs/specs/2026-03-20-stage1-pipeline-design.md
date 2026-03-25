# Stage 1 Design: Single Agent, Single Command Pipeline

**Date:** 2026-03-20
**Status:** Approved

## Goal

Deliver a minimal end-to-end pipeline: compose a prompt, pipe it to a CLI agent, capture output, parse delimiters, and insert the result between HTML comment tags in an Obsidian markdown buffer. Notify progress via stderr streaming.

## Architecture

Five modules, each with one job:

| Module     | File          | Responsibility                                                                 |
|------------|---------------|--------------------------------------------------------------------------------|
| **config** | `config.lua`  | Default config + user option merging. Holds `agent_cmd` and `commands` table.  |
| **prompt** | `prompt.lua`  | Hardcoded base prompt (delimiter instructions). Composes base + command prompt. |
| **runner** | `runner.lua`  | Execute agent via `jobstart`, pipe stdin, stream stderr, accumulate stdout.    |
| **parser** | `parser.lua`  | Extract content between output delimiters from raw stdout.                     |
| **buffer** | `buffer.lua`  | Find HTML comment tag pairs in buffer, replace content between them.           |

### Data Flow

```
:ObsidianAgentRun <command_name>
    -> prompt.compose(command_name)     -- base_prompt + command prompt from config
    -> runner.run(agent_cmd, prompt)    -- async via jobstart
        stderr -> vim.notify (replace-style, last line shown)
        stdout -> accumulated
    -> on_exit:
        -> parser.extract(stdout)       -- content between delimiters
        -> buffer.insert(tag, content)  -- replace between HTML comment tags
```

## Config

```lua
require("obsidian-agent-run").setup({
  agent_cmd = "opencode",

  commands = {
    summary = {
      prompt = "Summarise the following document...",
      tag = "summary",
    },
  },
})
```

- `agent_cmd`: CLI command to invoke. Prompt is piped to its stdin.
- `commands`: table of named commands. Each has a `prompt` string and a `tag` that maps to HTML comment markers in the document.

## Prompt Composition

`prompt.lua` owns a hardcoded base prompt that instructs the agent to wrap its output in delimiters:

```
---BEGIN OUTPUT---
(content)
---END OUTPUT---
```

`prompt.compose(command_name)` returns `base_prompt .. "\n" .. config.options.commands[command_name].prompt`.

## Runner

Uses `vim.fn.jobstart` with:

- **stdin:** Full composed prompt string, then close stdin to signal EOF.
- **`on_stdout`:** Accumulate chunks into a table.
- **`on_stderr`:** Fire `vim.notify` with the latest non-empty line (replace-style -- each update overwrites the previous).
- **`on_exit`:** Concatenate stdout buffer, invoke completion callback.

## Parser

`parser.extract(raw_output)` finds content between `---BEGIN OUTPUT---` and `---END OUTPUT---` delimiters.

**Lenient mode:** If delimiters are not found, return the raw output as-is. Agents don't always follow instructions perfectly.

## Buffer Insertion

`buffer.insert(tag, content)` scans the current buffer for:

```markdown
<!-- AGENT_TAG_START -->
(existing content replaced)
<!-- AGENT_TAG_END -->
```

Finds line numbers of opening/closing tags, deletes lines between them, inserts new content. The tag name is uppercased automatically (e.g. tag `summary` matches `<!-- AGENT_SUMMARY_START -->`).

## Error Handling

| Scenario              | Behaviour                                         |
|-----------------------|---------------------------------------------------|
| Agent not found       | `jobstart` returns -1 -- notify error             |
| Non-zero exit         | Notify with exit code + last stderr line          |
| No delimiters found   | Fall back to raw stdout (lenient)                 |
| Tags not in buffer    | Notify error, don't touch the buffer              |
| Already running       | Block second run with a notify warning            |

## Neovim Command

`:ObsidianAgentRun <command_name>` -- triggers the full pipeline for the given command. Tab-completion over configured command names (nice-to-have for stage 1).

## Out of Scope (Future Stages)

- Multiple agent support (different `agent_cmd` per command)
- User-configurable base prompt
- Live output buffer (optional scratch buffer showing full stderr)
- Multiple concurrent runs
- Buffer content passed as context to the agent
