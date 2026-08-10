#!/usr/bin/env bash
set -uo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
fail() { echo "FAIL: $*" >&2; exit 1; }
home="$(mktemp -d)"; trap 'rm -rf "$home"' EXIT
export CLAUDE_HOME="$home"
printf '{}\n'        > "$home/settings.json"
printf '# CLAUDE.md\n' > "$home/CLAUDE.md"
# Pristine byte-for-byte snapshots to prove --remove restores exactly.
cp "$home/settings.json" "$home/pristine.settings"
cp "$home/CLAUDE.md"     "$home/pristine.claudemd"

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

# ---- apply the merge bundle ----
bash "$ROOT/scripts/install.sh" guardrails --apply >/dev/null

jq -e '.hooks.PreToolUse | map(select(._loadout=="guardrails")) | length==1' "$home/settings.json" >/dev/null \
  || fail "apply should add exactly one guardrails PreToolUse group"
jq -e '.hooks.PreToolUse[] | select(._loadout=="guardrails") | .hooks[0].command | contains("__HOOKDIR__") | not' "$home/settings.json" >/dev/null \
  || fail "__HOOKDIR__ token was not expanded in the merged command"
[ -x "$home/hooks/loadout/block-dangerous-git.sh" ] || fail "hook script not copied/executable"
grep -qF 'loadout:guardrails:stop-slop' "$home/CLAUDE.md" || fail "config block not appended"
ls "$home"/settings.json.loadout.bak.* >/dev/null 2>&1 || fail "no settings.json backup created"

# ---- idempotency: a second apply changes nothing ----
snap_s="$(cat "$home/settings.json")"; snap_m="$(cat "$home/CLAUDE.md")"
bash "$ROOT/scripts/install.sh" guardrails --apply >/dev/null
[ "$(cat "$home/settings.json")" = "$snap_s" ] || fail "second apply changed settings.json (not idempotent)"
[ "$(cat "$home/CLAUDE.md")"    = "$snap_m" ] || fail "second apply changed CLAUDE.md (not idempotent)"

# ---- remove restores the pre-install state (byte-exact) ----
bash "$ROOT/scripts/install.sh" --remove guardrails >/dev/null
jq -e '(.hooks.PreToolUse // []) | map(select(._loadout=="guardrails")) | length==0' "$home/settings.json" >/dev/null \
  || fail "remove should strip all guardrails hook groups"
grep -qF 'loadout:guardrails:stop-slop' "$home/CLAUDE.md" && fail "config block not removed from CLAUDE.md"
[ -f "$home/hooks/loadout/block-dangerous-git.sh" ] && fail "copied hook script not removed"
cmp -s "$home/settings.json" "$home/pristine.settings" \
  || fail "settings.json not byte-exact restored after --remove ($(cat "$home/settings.json"))"
cmp -s "$home/CLAUDE.md" "$home/pristine.claudemd" \
  || fail "CLAUDE.md not byte-exact restored after --remove"

echo "PASS: test-install"
