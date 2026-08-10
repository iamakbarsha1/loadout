#!/usr/bin/env bash
# Seed work/personal Claude Code config dirs from the default ~/.claude.
# Shared tooling is symlinked (stays in sync); per-account state is copied fresh.
# Runtime/history/creds are skipped so each account starts clean and isolated.
# Safe to re-run: relinks symlinks, refreshes copied state, never touches ~/.claude.
set -euo pipefail

SRC="$HOME/.claude"
DIRS=("$HOME/.<PROJECT>" "$HOME/.<PROJECT>")

# Symlinked into each dir -> single source of truth in ~/.claude.
SHARED=(CLAUDE.md <CLI_PROXY>.md feedback.md COMMANDS.md .mcp.json \
        agents commands hooks skills templates get-shit-done plugins)

# Copied fresh into each dir -> per-account, allowed to diverge.
COPIED=(settings.json memory contexts .gsd-profile \
        gsd-install-state.json gsd-file-manifest.json package.json)

for d in "${DIRS[@]}"; do
  echo "== seeding $d =="
  mkdir -p "$d"

  for item in "${SHARED[@]}"; do
    [ -e "$SRC/$item" ] || { echo "  skip (missing): $item"; continue; }
    ln -sfn "$SRC/$item" "$d/$item"
    echo "  link  $item"
  done

  for item in "${COPIED[@]}"; do
    [ -e "$SRC/$item" ] || { echo "  skip (missing): $item"; continue; }
    # -R for dirs, overwrite existing copy; don't clobber symlinks with a copy
    [ -L "$d/$item" ] && rm -f "$d/$item"
    cp -R "$SRC/$item" "$d/$item"
    echo "  copy  $item"
  done
done

echo "Done. Now: <PROJECT> -> /login (work), <PROJECT> -> /login (personal)."
