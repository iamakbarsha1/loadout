#!/usr/bin/env bash
set -uo pipefail
REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
fail() { echo "FAIL: $*" >&2; exit 1; }
root="$(mktemp -d)"; home="$(mktemp -d)"
trap 'rm -rf "$root" "$home"' EXIT
mkdir -p "$root/contributors"
cp -r "$REPO/contributors/iamakbarsha1" "$root/contributors/iamakbarsha1"
cp -r "$REPO/contributors/iamakbarsha1" "$root/contributors/demo"   # same ids under a 2nd handle
export CLAUDE_HOME="$home"
printf '{}\n' > "$home/settings.json"; printf '# CLAUDE.md\n' > "$home/CLAUDE.md"

# Install the SAME bundle (identical hook + config ids) from two contributors.
LOADOUT_ROOT="$root" bash "$REPO/scripts/install.sh" iamakbarsha1/guardrails --apply >/dev/null
LOADOUT_ROOT="$root" bash "$REPO/scripts/install.sh" demo/guardrails --apply >/dev/null

# Both present, tagged per handle; scripts isolated in per-handle dirs.
jq -e '.hooks.PreToolUse|map(select(._loadout=="iamakbarsha1:guardrails"))|length==1' "$home/settings.json" >/dev/null || fail "iamakbarsha1 group missing"
jq -e '.hooks.PreToolUse|map(select(._loadout=="demo:guardrails"))|length==1' "$home/settings.json" >/dev/null || fail "demo group missing"
[ -x "$home/hooks/loadout/iamakbarsha1/block-dangerous-git.sh" ] || fail "iamakbarsha1 hook script missing"
[ -x "$home/hooks/loadout/demo/block-dangerous-git.sh" ] || fail "demo hook script missing"
grep -qF 'loadout:iamakbarsha1:guardrails:stop-slop' "$home/CLAUDE.md" || fail "iamakbarsha1 config missing"
grep -qF 'loadout:demo:guardrails:stop-slop' "$home/CLAUDE.md" || fail "demo config missing"

# Remove ONE contributor's bundle — the other must be entirely untouched.
LOADOUT_ROOT="$root" bash "$REPO/scripts/install.sh" --remove iamakbarsha1/guardrails >/dev/null
jq -e '(.hooks.PreToolUse//[])|map(select(._loadout=="iamakbarsha1:guardrails"))|length==0' "$home/settings.json" >/dev/null || fail "iamakbarsha1 group not removed"
jq -e '.hooks.PreToolUse|map(select(._loadout=="demo:guardrails"))|length==1' "$home/settings.json" >/dev/null || fail "demo group WRONGLY stripped (collision bug)"
[ -f "$home/hooks/loadout/iamakbarsha1/block-dangerous-git.sh" ] && fail "iamakbarsha1 hook script not removed"
[ -x "$home/hooks/loadout/demo/block-dangerous-git.sh" ] || fail "demo hook script WRONGLY deleted (collision bug)"
grep -qF 'loadout:iamakbarsha1:guardrails:stop-slop' "$home/CLAUDE.md" && fail "iamakbarsha1 config not removed"
grep -qF 'loadout:demo:guardrails:stop-slop' "$home/CLAUDE.md" || fail "demo config WRONGLY removed (collision bug)"

echo "PASS: test-collision"
