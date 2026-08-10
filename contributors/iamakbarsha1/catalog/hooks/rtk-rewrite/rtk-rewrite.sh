#!/usr/bin/env bash
# <CLI_PROXY>-hook-version: 2
# <CLI_PROXY> Claude Code hook — rewrites commands to use <CLI_PROXY> for token savings.
# Requires: <CLI_PROXY> >= 0.23.0, jq
#
# This is a thin delegating hook: all rewrite logic lives in `<CLI_PROXY> rewrite`,
# which is the single source of truth (src/discover/registry.rs).
# To add or change rewrite rules, edit the Rust registry — not this file.

if ! command -v jq &>/dev/null; then
  echo "[<CLI_PROXY>] WARNING: jq is not installed. Hook cannot rewrite commands. Install jq: https://jqlang.github.io/jq/download/" >&2
  exit 0
fi

if ! command -v <CLI_PROXY> &>/dev/null; then
  echo "[<CLI_PROXY>] WARNING: <CLI_PROXY> is not installed or not in PATH. Hook cannot rewrite commands. Install: https://github.com/<CLI_PROXY>-ai/<CLI_PROXY>#installation" >&2
  exit 0
fi

# Version guard: <CLI_PROXY> rewrite was added in 0.23.0.
# Older binaries: warn once and exit cleanly (no silent failure).
RTK_VERSION=$(<CLI_PROXY> --version 2>/dev/null | grep -oE '[0-9]+\.[0-9]+\.[0-9]+' | head -1)
if [ -n "$RTK_VERSION" ]; then
  MAJOR=$(echo "$RTK_VERSION" | cut -d. -f1)
  MINOR=$(echo "$RTK_VERSION" | cut -d. -f2)
  # Require >= 0.23.0
  if [ "$MAJOR" -eq 0 ] && [ "$MINOR" -lt 23 ]; then
    echo "[<CLI_PROXY>] WARNING: <CLI_PROXY> $RTK_VERSION is too old (need >= 0.23.0). Upgrade: cargo install <CLI_PROXY>" >&2
    exit 0
  fi
fi

INPUT=$(cat)
CMD=$(echo "$INPUT" | jq -r '.tool_input.command // empty')

if [ -z "$CMD" ]; then
  exit 0
fi

# Delegate all rewrite logic to the Rust binary.
# <CLI_PROXY> rewrite exits 1 when there's no rewrite — hook passes through silently.
REWRITTEN=$(<CLI_PROXY> rewrite "$CMD" 2>/dev/null) || exit 0

# No change — nothing to do.
if [ "$CMD" = "$REWRITTEN" ]; then
  exit 0
fi

ORIGINAL_INPUT=$(echo "$INPUT" | jq -c '.tool_input')
UPDATED_INPUT=$(echo "$ORIGINAL_INPUT" | jq --arg cmd "$REWRITTEN" '.command = $cmd')

jq -n \
  --argjson updated "$UPDATED_INPUT" \
  '{
    "hookSpecificOutput": {
      "hookEventName": "PreToolUse",
      "permissionDecision": "allow",
      "permissionDecisionReason": "<CLI_PROXY> auto-rewrite",
      "updatedInput": $updated
    }
  }'
