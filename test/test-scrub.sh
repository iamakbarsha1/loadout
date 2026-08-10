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

# 2) The .secrets-denylist backstop is CWD-INDEPENDENT: run from / with the
#    denylist supplied via LOADOUT_DENYLIST -> still exit 3.
mkdir -p "$tmp/deny"
printf 'supersecretcompanyname\n' > "$tmp/denylist.txt"
printf 'we work at supersecretcompanyname daily\n' > "$tmp/deny/b.md"
( cd / && LOADOUT_DENYLIST="$tmp/denylist.txt" python3 "$ROOT/scripts/scrub.py" "$tmp/deny" ); rc=$?
[ "$rc" = 3 ] || fail "denylist survivor should exit 3 regardless of cwd, got $rc"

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

# 4) Low-entropy / structured secrets are redacted (Phase 2 hardening) -> exit 0.
mkdir -p "$tmp/struct"
cat > "$tmp/struct/c.md" <<'EOF'
aws_key = AKIAIOSFODNN7EXAMPLE
password: hunter2plaintext
db_url = postgres://user:s3cr3tpass@host:5432/db
EOF
# Slack prefix split ("xox"+"b") so this test file's own bytes don't trip
# push-protection secret scanners; bash rebuilds the real shape at runtime.
printf 'slack: %s-1234567890-abcdEFGHijklMNOP\n' "xox""b" >> "$tmp/struct/c.md"
LOADOUT_DENYLIST=/dev/null python3 "$ROOT/scripts/scrub.py" "$tmp/struct"; rc=$?
[ "$rc" = 0 ] || fail "structured-secret fixture should scrub clean to exit 0, got $rc"
grep -q 'AKIAIOSFODNN7EXAMPLE' "$tmp/struct/c.md" && fail "AWS access key not redacted"
grep -q 'hunter2plaintext'     "$tmp/struct/c.md" && fail "plain password not redacted"
grep -q "xox""b-1234567890"    "$tmp/struct/c.md" && fail "slack token not redacted"
grep -q 's3cr3tpass'           "$tmp/struct/c.md" && fail "url basic-auth password not redacted"

# 5) Red-team regression: every confirmed bypass class must now scrub to exit 0.
mkdir -p "$tmp/rt"
cat > "$tmp/rt/d.md" <<'EOF'
export HEROKU_API_KEY=8656b3e6-f0ba-4e65-93b1-88cc102ddb83
DB_PASSWORD=Hunter2Winter9x
  "password": "s3cr3tP4ssw0rd"
  "api_key": "aB3xK9mP2qLrN"
REDIS_URL=redis://:MyS3cretP4ss@redis:6379/0
BROKER_URL=amqp://:rabbitPw2024@rabbitmq:5672/vhost
mnemonic = "witch collapse practice feed shame"
passphrase = correct-horse-battery-staple
private_token = hunter2secretval
signing_secret rotated to 3F9A0C1E7B2D8465AF01CE93B7D25E4A last night
<machineKey decryptionKey="B5ACB9C6B3DC2BCC90B3E75AE86212D1" validation="SHA1" />
REDIS2=redis://default:kR9pLmQ/vZ2nX@redis-master:6379
mail relay pass = wKp9Zx2Lq7Rt4Nm
mac = 941ebc26b8664fcd857ac6d5fa106d9
EOF
cat > "$tmp/rt/key.pem" <<'EOF'
-----BEGIN RSA PRIVATE KEY-----
MNYeXPFePu4X4ZHi
cWaaIuGwj4aLcdpY
nQrvuD1cHcdLk0Yx
-----END RSA PRIVATE KEY-----
EOF
# Private-key body wrapped narrow (<=19 chars/line) with NO PEM armor.
cat > "$tmp/rt/body.txt" <<'EOF'
key material follows
TrWMabc86Ch73rIuP9K
OtshuEhXRINgM9g5P6t
H3HQdF7pHPzRadBDGfB
QkKXFkYb09ZylZCDiV1
EOF
cat > "$tmp/rt/.netrc" <<'EOF'
machine api.heroku.com
  login you@example.com
  password Sp4ceSeparatedPw
EOF
# Round-3 shape gaps: _-glued hex prefix, raw-@ and uppercase-scheme URL creds,
# unquoted multi-word phrases, openssl -text colon-hex dump, indented base64.
cat > "$tmp/rt/r3.env" <<'EOF'
REDIS3=redis://appuser:p@ssw0rd-super-secret-value@redis-master:6379/0
REDIS4=Redis://default:correcthorsebatterystaple@cache-master:6379/0
mnemonic: witch collapse practice feed shame open despair creek road again ice least
passphrase: correct horse battery staple
EOF
# DigitalOcean PAT prefix split ("dop"+"_v1_") so the test source isn't flagged.
printf 'DO_PAT=%s_v1_71722f244f58d669cbee3772a077021721a278f64f7fd633dbdde131ca3766e4\n' "dop" >> "$tmp/rt/r3.env"
cat > "$tmp/rt/r3.txt" <<'EOF'
privateExponent:
    8d:56:dc:64:6e:bd:a9:b5:ca:a0:c9:9d:05:d1:d4:
    6a:69:22:60:50:8e:aa:86:39:85:fe:16:5d:62:22:
EOF
cat > "$tmp/rt/r3.yaml" <<'EOF'
key: |
    bzgmKaDECwfDlEqt
    OHEAfd8Vkk4SxtQm
    l6bFWGysMuUd9gJN
EOF
cat > "$tmp/rt/r4.txt" <<'EOF'
key bytes: 43 3a 62 15 6b ac 6f 2e 21 9f 8e a4 35 5e 29 8e
c array: 0xa8, 0x2e, 0xf7, 0x43, 0x36, 0x05, 0x90, 0x47, 0x6b
Authorization: Basic YWRtaW46czNjcjN0
EOF
LOADOUT_DENYLIST=/dev/null python3 "$ROOT/scripts/scrub.py" "$tmp/rt"; rc=$?
[ "$rc" = 0 ] || fail "red-team regression fixture should scrub clean to exit 0, got $rc"
for leak in \
  '8656b3e6-f0ba-4e65-93b1-88cc102ddb83' 'Hunter2Winter9x' 's3cr3tP4ssw0rd' \
  'aB3xK9mP2qLrN' 'MyS3cretP4ss' 'rabbitPw2024' 'witch collapse practice' \
  'correct-horse-battery-staple' 'hunter2secretval' 'MNYeXPFePu4X4ZHi' 'Sp4ceSeparatedPw' \
  '3F9A0C1E7B2D8465AF01CE93B7D25E4A' 'B5ACB9C6B3DC2BCC90B3E75AE86212D1' \
  'kR9pLmQ/vZ2nX' 'wKp9Zx2Lq7Rt4Nm' '941ebc26b8664fcd857ac6d5fa106d9' \
  'TrWMabc86Ch73rIuP9K' 'OtshuEhXRINgM9g5P6t' \
  '71722f244f58d669' 'ssw0rd-super-secret-value' 'correcthorsebatterystaple' \
  'witch collapse practice' 'horse battery staple' '8d:56:dc:64:6e:bd:a9:b5' \
  'bzgmKaDECwfDlEqt' '43 3a 62 15 6b ac 6f' '0xa8, 0x2e, 0xf7' 'YWRtaW46czNjcjN0' ; do
  grep -rqF -- "$leak" "$tmp/rt" && fail "red-team bypass survived scrub: $leak"
done

# 6) Binary fail-closed: a NUL-framed non-media file wrapping a key -> non-zero exit;
#    a media binary (allowlisted extension) is permitted (warn only) -> exit 0.
mkdir -p "$tmp/bin"
printf 'SQLite format 3\000\000-----BEGIN OPENSSH PRIVATE KEY-----\nAAAAsecretbody\n-----END OPENSSH PRIVATE KEY-----\n' > "$tmp/bin/data.sqlite"
LOADOUT_DENYLIST=/dev/null python3 "$ROOT/scripts/scrub.py" "$tmp/bin"; rc=$?
[ "$rc" != 0 ] || fail "binary non-media file must fail closed (non-zero), got $rc"
mkdir -p "$tmp/media"
printf '\211PNG\r\n\032\000\000fakepngbytes' > "$tmp/media/logo.png"
LOADOUT_DENYLIST=/dev/null python3 "$ROOT/scripts/scrub.py" "$tmp/media"; rc=$?
[ "$rc" = 0 ] || fail "allowlisted media binary should pass (warn only), got $rc"

# 7) Word-joined identifiers/paths must NOT false-positive; a random token must.
mkdir -p "$tmp/ident"
cat > "$tmp/ident/a.md" <<'EOF'
path anthropics/claude-plugins-official and claude/hooks/gsd-context-monitor
env CLAUDE_MEM_CONTEXT_SHOW_SAVINGS_PERCENT skill finishing-a-development-branch
EOF
LOADOUT_DENYLIST=/dev/null python3 "$ROOT/scripts/scrub.py" "$tmp/ident"; rc=$?
[ "$rc" = 0 ] || fail "word-joined identifiers must not trip the entropy backstop, got $rc"
printf 'bare token Xk7pQ2mL9wZ4rT8nB1vC3dE5f here\n' > "$tmp/ident/b.md"
LOADOUT_DENYLIST=/dev/null python3 "$ROOT/scripts/scrub.py" "$tmp/ident"; rc=$?
[ "$rc" = 1 ] || fail "a real random high-entropy token must still fail (exit 1), got $rc"

echo "PASS: test-scrub"
