#!/usr/bin/env bash
set -uo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
fail() { echo "FAIL: $*" >&2; exit 1; }
tmp="$(mktemp -d)"; trap 'rm -rf "$tmp"' EXIT

# 1) A file full of shaped-but-fake secrets should be fully redacted -> exit 0.
mkdir -p "$tmp/clean"
cat > "$tmp/clean/a.md" <<'EOF'
Home: /Users/janedoe/.claude/settings.json
Email: jane.doe@example.com
Handle: iamakbarsha1 pushed to github.com-work
Org: CardioOne uses rtk git status
Key: sk-ant-FAKE0000000000000000000000
Token: ghp_FAKEFAKEFAKEFAKEFAKEFAKEFAKEFAKE00
Hex: deadbeefdeadbeefdeadbeefdeadbeef
Project: Documents/code/cortex
EOF
python3 "$ROOT/scripts/scrub.py" "$tmp/clean"; rc=$?
[ "$rc" = 0 ] || fail "clean fixture should exit 0, got $rc"
grep -q '/Users/janedoe' "$tmp/clean/a.md" && fail "home path not redacted"
grep -q 'jane.doe@example.com' "$tmp/clean/a.md" && fail "email not redacted"
grep -q 'ghp_FAKE' "$tmp/clean/a.md" && fail "gh token not redacted"
grep -q 'sk-ant-FAKE' "$tmp/clean/a.md" && fail "api key not redacted"
grep -q 'deadbeefdeadbeef' "$tmp/clean/a.md" && fail "hex not redacted"
grep -q '\$HOME' "$tmp/clean/a.md" || fail "expected \$HOME placeholder to survive"

# 2) The .secrets-denylist backstop: a real value present in output -> exit 3.
mkdir -p "$tmp/deny"
printf 'supersecretcompanyname\n' > "$tmp/.secrets-denylist"
printf 'we work at supersecretcompanyname daily\n' > "$tmp/deny/b.md"
( cd "$tmp" && python3 "$ROOT/scripts/scrub.py" "deny" ); rc=$?
[ "$rc" = 3 ] || fail "denylist survivor should exit 3, got $rc"

# 3) sync-scrub copies only non-exclude allowlisted files, then scrubs.
fakehome="$tmp/home"; mkdir -p "$fakehome/hooks"
printf 'email me at real.person@example.com from /Users/realuser/x\n' > "$fakehome/CLAUDE.md"
printf 'secret token ghp_FAKEFAKEFAKEFAKEFAKEFAKEFAKEFAKE99\n' > "$fakehome/.credentials.json"  # exclude
cat > "$tmp/sources.json" <<'EOF'
{ "entries": [
  { "path": "CLAUDE.md", "category": "config", "sensitivity": "needs-scrub" },
  { "path": ".credentials.json", "category": "config", "sensitivity": "exclude" }
] }
EOF
rm -rf "$tmp/staging"
( cd "$tmp" && CLAUDE_HOME="$fakehome" SOURCES="$tmp/sources.json" \
    STAGING="$tmp/staging" SCRUB="$ROOT/scripts/scrub.py" bash "$ROOT/scripts/sync-scrub.sh" ); rc=$?
[ "$rc" = 0 ] || fail "sync of clean-after-scrub set should exit 0, got $rc"
[ -f "$tmp/staging/CLAUDE.md" ] || fail "CLAUDE.md should be staged"
[ -f "$tmp/staging/.credentials.json" ] && fail "excluded file must NOT be staged"
grep -q 'real.person@example.com' "$tmp/staging/CLAUDE.md" && fail "email survived scrub in staging"
grep -q '/Users/realuser' "$tmp/staging/CLAUDE.md" && fail "home path survived scrub in staging"

echo "PASS: test-scrub"
