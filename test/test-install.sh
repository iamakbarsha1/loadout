#!/usr/bin/env bash
set -uo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
fail() { echo "FAIL: $*" >&2; exit 1; }
home="$(mktemp -d)"; trap 'rm -rf "$home"' EXIT
export CLAUDE_HOME="$home"
printf '{}\n'        > "$home/settings.json"
printf '# CLAUDE.md\n' > "$home/CLAUDE.md"

# Dry-run must write nothing and must print the external plugin commands for lazy-mode.
before="$(cat "$home/settings.json")"
out="$(bash "$ROOT/scripts/install.sh" lazy-mode)"
[ "$(cat "$home/settings.json")" = "$before" ] || fail "dry-run modified settings.json"
printf '%s' "$out" | grep -q "/plugin install ponytail@ponytail" || fail "dry-run missing ponytail install cmd"
printf '%s' "$out" | grep -q "/plugin marketplace add JuliusBrussee/caveman" || fail "dry-run missing caveman marketplace cmd"

# Dry-run for the merge bundle must also write nothing.
before="$(cat "$home/CLAUDE.md")"
bash "$ROOT/scripts/install.sh" guardrails >/dev/null
[ "$(cat "$home/CLAUDE.md")" = "$before" ] || fail "dry-run modified CLAUDE.md"

echo "PASS: test-install (dry-run)"
