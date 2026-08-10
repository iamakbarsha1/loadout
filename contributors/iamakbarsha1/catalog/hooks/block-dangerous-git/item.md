---
name: block-dangerous-git
category: hook
source-url: self
bundles: [guardrails]
---

## Why I use it
A PreToolUse hook that blocks destructive git commands (force push, `reset
--hard`, `clean -fdx`, `branch -D`, ...) before the agent can run them. Cheap
insurance against a bad 3am autocomplete.

## Payload
Installed as a `PreToolUse` (matcher `Bash`) hook. See `snippet.json` and the
script in this folder.
