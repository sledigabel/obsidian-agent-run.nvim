# obsidian-agent-run.nvim

Neovim plugin to run AI agent prompts and capture their output into Obsidian markdown documents.

## Installation

### lazy.nvim

```lua
{
  "sebastienledigabel/obsidian-agent-run.nvim",
  opts = {},
}
```

## Configuration

```lua
require("obsidian-agent-run").setup({
  -- CLI command to invoke (default: "opencode")
  agent_cmd = "opencode",

  -- Arguments appended after agent_cmd (default: {})
  args_list = {},

  -- Base prompt prepended to every command prompt.
  -- The default instructs the agent to wrap output in delimiters for parsing.
  -- If you override this, include delimiter instructions or the parser will
  -- fall back to using the raw output.
  base_prompt = "You are an assistant integrated into a Neovim plugin. ...",

  -- Named commands, each with a prompt, a buffer tag, and optional overrides.
  commands = {
    summary = {
      prompt = "Summarise this document.",
      tag = "summary",
    },
    slack = {
      prompt = "Draft a Slack message from these notes.",
      tag = "slack",
      agent_cmd = "claude",              -- override agent for this command
      args_list = { "--model", "sonnet" }, -- override args for this command
      base_prompt = "...",                 -- override base prompt for this command
    },
  },
})
```

### Global options

| Option | Type | Default | Description |
|--------|------|---------|-------------|
| `agent_cmd` | `string` | `"opencode"` | CLI command to invoke. The composed prompt is passed as the last argument. |
| `args_list` | `string[]` | `{}` | Extra CLI arguments appended after `agent_cmd`, before the prompt. |
| `base_prompt` | `string` | *(delimiter instructions)* | Base prompt prepended to every command prompt. Includes instructions for the agent to wrap output in `---BEGIN OUTPUT---` / `---END OUTPUT---` delimiters. |
| `commands` | `table` | `{}` | Named command definitions (see below). |

### Command options

Each entry in `commands` is a table with:

| Option | Type | Required | Description |
|--------|------|----------|-------------|
| `prompt` | `string` | yes | The prompt text sent to the agent. |
| `tag` | `string` | yes | Maps to HTML comment tags in the buffer (see [Buffer tags](#buffer-tags)). |
| `agent_cmd` | `string` | no | Override the global `agent_cmd` for this command. |
| `args_list` | `string[]` | no | Override the global `args_list` for this command (replaces, not merges). |
| `base_prompt` | `string` | no | Override the global `base_prompt` for this command. |

## Usage

```vim
:ObsidianAgentRun <command_name>
```

Tab completion is available for configured command names.

### Buffer tags

Place HTML comment tag pairs in your markdown where you want agent output inserted. The tag name is derived from the command's `tag` field, uppercased:

```markdown
# Meeting Notes

Some content here...

## Summary
<!-- AGENT_SUMMARY_BEGIN -->
<!-- AGENT_SUMMARY_END -->

## Slack Message
<!-- AGENT_SLACK_BEGIN -->
<!-- AGENT_SLACK_END -->
```

Running `:ObsidianAgentRun summary` replaces everything between the `AGENT_SUMMARY_BEGIN` / `AGENT_SUMMARY_END` markers with the agent's output.

### Live output

While the agent runs, a split buffer opens at the bottom showing stdout and stderr in real time. It auto-closes after 3 seconds on success, and stays open on error.

## Health Check

```vim
:checkhealth obsidian-agent-run
```
