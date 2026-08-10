#!/usr/bin/env bash
set -uo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
fail() { echo "FAIL: $*" >&2; exit 1; }
home="$(mktemp -d)"; trap 'rm -rf "$home"' EXIT
export CLAUDE_HOME="$home"
printf '{}\n'        > "$home/settings.json"
printf '# CLAUDE.md\n' > "$home/CLAUDE.md"
cp "$home/settings.json" "$home/pristine.settings"
cp "$home/CLAUDE.md"     "$home/pristine.claudemd"

# Dry-run writes nothing and prints external plugin commands for the plugin bundle.
before="$(cat "$home/settings.json")"
out="$(bash "$ROOT/scripts/install.sh" iamakbarsha1/lazy-mode)"
[ "$(cat "$home/settings.json")" = "$before" ] || fail "dry-run modified settings.json"
printf '%s' "$out" | grep -q "/plugin install ponytail@ponytail" || fail "dry-run missing ponytail install cmd"

before="$(cat "$home/CLAUDE.md")"
bash "$ROOT/scripts/install.sh" iamakbarsha1/guardrails >/dev/null
[ "$(cat "$home/CLAUDE.md")" = "$before" ] || fail "dry-run modified CLAUDE.md"

# Apply the merge bundle — namespaced marker + per-handle hook dir.
bash "$ROOT/scripts/install.sh" iamakbarsha1/guardrails --apply >/dev/null
jq -e '.hooks.PreToolUse | map(select(._loadout=="iamakbarsha1:guardrails")) | length==1' "$home/settings.json" >/dev/null \
  || fail "apply should add exactly one iamakbarsha1:guardrails PreToolUse group"
jq -e '.hooks.PreToolUse[] | select(._loadout=="iamakbarsha1:guardrails") | .hooks[0].command | contains("__HOOKDIR__") | not' "$home/settings.json" >/dev/null \
  || fail "__HOOKDIR__ token not expanded"
[ -x "$home/hooks/loadout/iamakbarsha1/block-dangerous-git.sh" ] || fail "hook script not at per-handle path"
grep -qF 'loadout:iamakbarsha1:guardrails:stop-slop' "$home/CLAUDE.md" || fail "namespaced config block not appended"
ls "$home"/settings.json.loadout.bak.* >/dev/null 2>&1 || fail "no settings.json backup created"

# Idempotent second apply.
snap_s="$(cat "$home/settings.json")"; snap_m="$(cat "$home/CLAUDE.md")"
bash "$ROOT/scripts/install.sh" iamakbarsha1/guardrails --apply >/dev/null
[ "$(cat "$home/settings.json")" = "$snap_s" ] || fail "second apply changed settings.json (not idempotent)"
[ "$(cat "$home/CLAUDE.md")"    = "$snap_m" ] || fail "second apply changed CLAUDE.md (not idempotent)"

# Byte-exact remove.
bash "$ROOT/scripts/install.sh" --remove iamakbarsha1/guardrails >/dev/null
grep -qF 'loadout:iamakbarsha1:guardrails:stop-slop' "$home/CLAUDE.md" && fail "config block not removed"
[ -f "$home/hooks/loadout/iamakbarsha1/block-dangerous-git.sh" ] && fail "hook script not removed"
cmp -s "$home/settings.json" "$home/pristine.settings" || fail "settings.json not byte-exact restored"
cmp -s "$home/CLAUDE.md" "$home/pristine.claudemd" || fail "CLAUDE.md not byte-exact restored"

echo "PASS: test-install"
