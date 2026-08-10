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

echo "PASS: test-scrub"
