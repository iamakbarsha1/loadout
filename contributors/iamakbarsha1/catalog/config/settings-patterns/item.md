---
name: settings-patterns
category: config
source-url: self
bundles: []
---

## Why I use it
My `~/.claude/settings.json` — the wiring layer: model choice, experimental
flags, and the full hook chain (SessionStart activation, PreToolUse guards,
statusline, plugin enablement). This is the "how Claude Code is configured to
behave every session" file. Paths are shown as `$HOME`; swap in your own hook
scripts.

## Payload
See `settings.json` in this folder (scrubbed). Treat it as a reference to copy
patterns from, not a drop-in — the hook commands point at scripts you'd supply.
