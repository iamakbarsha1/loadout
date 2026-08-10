# loadout — Phase 1 Implementation Plan (PART 1 of 2)

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

> **This is PART 1** (Tasks 1–4: skeleton, catalog, scrub pipeline). **PART 2** (Tasks 5–8: installer, uninstall, tests, README + final review) is in `2026-08-10-loadout-phase1-PART2.md`. Execute Part 1 fully, then continue with Part 2. Task numbers are continuous across both files.

**Goal:** Ship a public `loadout` repo that showcases the author's Claude Code setup and lets a stranger install curated pieces as themed bundles — with a fail-closed scrubber protecting private config and a defensive, idempotent installer.

**Architecture:** Reuse Claude Code's native plugin marketplaces for skills/plugins (bundles just print `/plugin` commands). Own custom code only for the two dangerous jobs the platform doesn't do: (1) scrubbing synced `~/.claude` files before publish, (2) merging hook + `CLAUDE.md` snippets into a stranger's existing config. Both are built fail-closed, backed up, and idempotent.

**Tech Stack:** bash (installer + sync orchestration), `jq` 1.7+ (JSON parse + settings.json merge — hard dependency), `python3` stdlib only (scrubber: `re`, `math`, `json`), `git`. No node, no pip, no YAML parser.

## Global Constraints

Every task's requirements implicitly include this section. Values copied verbatim from the spec + recon.

- **Platform:** macOS/Linux, bash-only. Windows is out of scope for Phase 1 (documented ceiling).
- **Dependencies:** only tools already present — `jq` (hard-fail with exit 3 if absent), `python3` (stdlib only), `git`. Adding any new runtime dependency is a plan violation.
- **Config format:** bundles (`bundles/*.json`) and the sync allowlist (`sources.json`) are **JSON**, parsed with `jq`/`python3`. (Deliberate deviation from the spec's YAML — avoids a YAML-parser dependency; `jq` is already required for the settings.json merge.)
- **No loadout marketplace.json in Phase 1** (deliberate deviation/simplification — bundles reference *external* marketplaces; loadout re-hosts nothing yet, so its own marketplace manifest is YAGNI).
- **Fail-closed scrubbing:** after redaction, re-scan the entire publish output. Any surviving **secret-shape** match (api-key, gh-token, jwt, base64 blob, long hex, email) → hard abort, non-zero exit, publish nothing. Any surviving **identity-class** match (home path, gh handle, host alias, org name, cli-proxy ref, private project name) → hard abort *unless* explicitly waived per file+pattern in `.scrub-waivers`.
- **Real secrets never in the repo:** the backstop denylist of real values lives only in gitignored `.secrets-denylist`; the scrubber reads it if present.
- **Never auto-publish:** `sync-scrub.sh` writes only to `staging/` (gitignored). Committing is a manual human step after reviewing `git diff`. No auto-commit, no auto-push.
- **Installer safety:** dry-run is the default (writes nothing); `--apply` writes; `--remove <bundle>` uninstalls. Every mutated file is backed up (`<file>.loadout.bak.<epoch>`) before writing, every insertion is wrapped in `loadout:<bundle>:<id>` sentinels, and re-running `--apply` is a no-op (idempotent).
- **Test HOME override:** all scripts honor `CLAUDE_HOME` (default `$HOME/.claude`) so tests run against a temp fake home without touching the real one.
- **License:** CC-BY-4.0 (matches whetstone). Owner: `iamakbarsha1`. Name: `loadout`.

---

## File Structure

```
loadout/
  README.md                              # Task 8
  .gitignore                             # Task 1
  sources.json                           # Task 1 — sync allowlist (which ~/.claude files, triage)
  bundles/
    lazy-mode.json                       # Task 1 — native-plugin bundle (ponytail + caveman)
    guardrails.json                      # Task 1 — merge bundle (hook + config) — exercises install.sh
  catalog/
    plugins/ponytail/item.md             # Task 2
    plugins/caveman/item.md              # Task 2
    skills/whetstone/item.md             # Task 2
    hooks/block-dangerous-git/
      item.md                            # Task 2
      block-dangerous-git.sh             # Task 2 — the real (safe) hook script
      snippet.json                       # Task 2 — {event,marker,script,group} for the installer
    hooks/task-observer-activate/
      item.md                            # Task 2
      task-observer-activate.sh          # Task 2
      snippet.json                       # Task 2
    config/stop-slop/
      item.md                            # Task 2
      snippet.md                         # Task 2 — CLAUDE.md block the installer appends
  scripts/
    scrub.py                             # Task 3 — redaction + fail-closed re-scan + entropy
    sync-scrub.sh                        # Task 4 — allowlist copy from ~/.claude -> staging -> scrub
    install.sh                           # Tasks 5–7 — bundle installer / uninstaller
  test/
    run.sh                               # Task 1 — runs all test/*.sh, non-zero if any fails
    test-config.sh                       # Task 1 — bundles + sources are valid JSON w/ required keys
    test-catalog.sh                      # Task 2 — every catalog item has required frontmatter
    test-scrub.sh                        # Task 3
    test-install.sh                      # Task 7
  staging/                               # gitignored — scrubber output awaiting manual review
  .secrets-denylist                      # gitignored — author's real values (scrubber backstop)
  docs/superpowers/{specs,plans}/        # already present
```

Responsibilities: `scripts/` holds the only executable logic; `catalog/` is data (items + payloads); `bundles/` maps bundle → catalog items + external plugins; `test/` is self-contained bash asserts (no framework). Files that change together (a hook's `item.md`, its `.sh`, its `snippet.json`) live in one folder.

---

## Task 1: Repo skeleton + config files + test harness

**Files:**
- Create: `.gitignore`, `sources.json`, `bundles/lazy-mode.json`, `bundles/guardrails.json`
- Create: `test/run.sh`, `test/test-config.sh`

**Interfaces:**
- Produces: the JSON contracts every later task reads —
  - `bundles/<name>.json` shape: `{ "name": str, "description": str, "plugins": [{"add": str, "install": str}], "hooks": [str], "config": [str] }` (hooks/config are catalog item ids).
  - `sources.json` shape: `{ "entries": [ {"path": str, "category": str, "sensitivity": "safe"|"needs-scrub"|"exclude"} ] }`.
  - `test/run.sh` runner: executes every `test/test-*.sh`, exits non-zero if any fails.

- [ ] **Step 1: Write the failing test** — `test/test-config.sh`

```bash
#!/usr/bin/env bash
# Validates bundles/*.json and sources.json parse and have required keys.
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
fail() { echo "FAIL: $*" >&2; exit 1; }

command -v jq >/dev/null || fail "jq not installed (required)"

# sources.json
sj="$ROOT/sources.json"
[ -f "$sj" ] || fail "missing $sj"
jq -e . "$sj" >/dev/null || fail "sources.json is not valid JSON"
jq -e '.entries | type == "array" and length > 0' "$sj" >/dev/null || fail "sources.json .entries must be a non-empty array"
jq -e 'all(.entries[]; has("path") and has("category") and (.sensitivity | IN("safe","needs-scrub","exclude")))' "$sj" >/dev/null \
  || fail "each sources entry needs path, category, sensitivity in {safe,needs-scrub,exclude}"

# bundles
found=0
for bj in "$ROOT"/bundles/*.json; do
  found=1
  jq -e . "$bj" >/dev/null || fail "$bj is not valid JSON"
  jq -e 'has("name") and has("description") and (.plugins|type=="array") and (.hooks|type=="array") and (.config|type=="array")' "$bj" >/dev/null \
    || fail "$bj missing required keys (name, description, plugins[], hooks[], config[])"
  jq -e 'all(.plugins[]?; has("add") and has("install"))' "$bj" >/dev/null || fail "$bj plugins need add+install"
done
[ "$found" = 1 ] || fail "no bundles found"

echo "PASS: test-config"
```

- [ ] **Step 2: Run test to verify it fails**

Run: `bash test/test-config.sh`
Expected: FAIL — `missing .../sources.json` (files not created yet).

- [ ] **Step 3: Create the config files + runner**

`.gitignore`:
```gitignore
staging/
.secrets-denylist
.scrub-waivers
*.loadout.bak.*
```

`sources.json`:
```json
{
  "entries": [
    { "path": "CLAUDE.md",                         "category": "config", "sensitivity": "needs-scrub" },
    { "path": "feedback.md",                        "category": "config", "sensitivity": "needs-scrub" },
    { "path": "settings.json",                      "category": "config", "sensitivity": "needs-scrub" },
    { "path": ".mcp.json",                          "category": "mcp",    "sensitivity": "needs-scrub" },
    { "path": "seed-config-dirs.sh",                "category": "config", "sensitivity": "needs-scrub" },
    { "path": "hooks/rtk-rewrite.sh",               "category": "hook",   "sensitivity": "needs-scrub" },
    { "path": "hooks/block-dangerous-git.sh",       "category": "hook",   "sensitivity": "safe" },
    { "path": "hooks/task-observer-activate.sh",    "category": "hook",   "sensitivity": "safe" },
    { "path": "COMMANDS.md",                        "category": "config", "sensitivity": "safe" },
    { "path": ".credentials.json",                  "category": "config", "sensitivity": "exclude" },
    { "path": ".claude.json",                       "category": "config", "sensitivity": "exclude" },
    { "path": "history.jsonl",                      "category": "config", "sensitivity": "exclude" }
  ]
}
```

`bundles/lazy-mode.json` (native plugins only — no merge):
```json
{
  "name": "lazy-mode",
  "description": "Lazy senior-dev + terse caveman output. Two Claude Code plugins whose bundled hooks auto-activate the modes.",
  "plugins": [
    { "add": "DietrichGebert/ponytail", "install": "ponytail@ponytail" },
    { "add": "JuliusBrussee/caveman",   "install": "caveman@caveman" }
  ],
  "hooks": [],
  "config": []
}
```

`bundles/guardrails.json` (merge bundle — exercises install.sh):
```json
{
  "name": "guardrails",
  "description": "Safety rails: a PreToolUse hook that blocks dangerous git commands, plus a CLAUDE.md anti-slop writing rule.",
  "plugins": [],
  "hooks": ["block-dangerous-git"],
  "config": ["stop-slop"]
}
```

`test/run.sh`:
```bash
#!/usr/bin/env bash
# Runs every test/test-*.sh; exits non-zero if any fails.
set -uo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
rc=0
for t in "$ROOT"/test-*.sh; do
  [ -e "$t" ] || continue
  echo "== $(basename "$t") =="
  if ! bash "$t"; then rc=1; fi
done
[ "$rc" = 0 ] && echo "ALL TESTS PASSED" || echo "SOME TESTS FAILED" >&2
exit "$rc"
```

- [ ] **Step 4: Run test to verify it passes**

Run: `bash test/test-config.sh`
Expected: PASS — `PASS: test-config`.

- [ ] **Step 5: Commit**

```bash
git add .gitignore sources.json bundles/ test/run.sh test/test-config.sh
git commit -m "feat: repo skeleton, bundle+sources JSON contracts, test harness"
```

---

## Task 2: Catalog seed items + payloads

**Files:**
- Create: `catalog/plugins/ponytail/item.md`, `catalog/plugins/caveman/item.md`, `catalog/skills/whetstone/item.md`
- Create: `catalog/hooks/block-dangerous-git/{item.md,block-dangerous-git.sh,snippet.json}`
- Create: `catalog/hooks/task-observer-activate/{item.md,task-observer-activate.sh,snippet.json}`
- Create: `catalog/config/stop-slop/{item.md,snippet.md}`
- Test: `test/test-catalog.sh`

**Interfaces:**
- Consumes: nothing (data task).
- Produces: the payload contracts the installer (Tasks 5–7) reads —
  - hook `snippet.json` shape: `{ "event": str, "marker": str, "script": str, "group": { "matcher"?: str, "hooks": [ {"type":"command","command": str} ] } }`. The `command` MUST contain the literal token `__HOOKDIR__` where the installed script path goes.
  - config `snippet.md`: raw markdown block appended verbatim into `CLAUDE.md`.
  - `item.md` frontmatter shape: `name`, `category` (skill|plugin|mcp|hook|config), `source-url`, plus free-text body.

- [ ] **Step 1: Write the failing test** — `test/test-catalog.sh`

```bash
#!/usr/bin/env bash
# Every catalog item.md has required frontmatter; every hook has a valid snippet.json.
set -uo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
fail() { echo "FAIL: $*" >&2; exit 1; }
found=0
while IFS= read -r item; do
  found=1
  head -1 "$item" | grep -qx -- '---' || fail "$item: must start with YAML frontmatter fence"
  for key in name category source-url; do
    awk '/^---$/{n++; next} n==1' "$item" | grep -qE "^${key}:" || fail "$item: frontmatter missing '$key'"
  done
done < <(find "$ROOT/catalog" -name item.md)
[ "$found" = 1 ] || fail "no catalog items found"

# hook snippets valid + contain the __HOOKDIR__ token
for meta in "$ROOT"/catalog/hooks/*/snippet.json; do
  [ -e "$meta" ] || continue
  jq -e 'has("event") and has("marker") and has("script") and (.group.hooks|type=="array")' "$meta" >/dev/null \
    || fail "$meta: missing event/marker/script/group.hooks"
  jq -e 'any(.group.hooks[].command; contains("__HOOKDIR__"))' "$meta" >/dev/null \
    || fail "$meta: a group command must contain the __HOOKDIR__ token"
  scr="$(dirname "$meta")/$(jq -r .script "$meta")"
  [ -f "$scr" ] || fail "$meta: script file $scr not found"
done
echo "PASS: test-catalog"
```

- [ ] **Step 2: Run test to verify it fails**

Run: `bash test/test-catalog.sh`
Expected: FAIL — `no catalog items found`.

- [ ] **Step 3: Create catalog items**

`catalog/plugins/ponytail/item.md`:
```markdown
---
name: ponytail
category: plugin
source-url: https://github.com/DietrichGebert/ponytail
bundles: [lazy-mode]
---

## Why I use it
Forces the laziest solution that actually works — YAGNI, stdlib before deps, one
line before fifty. Kills over-engineering before it lands. It ships slash
commands and activation hooks; enabling the plugin turns the mode on.

## Install
```
/plugin marketplace add DietrichGebert/ponytail
/plugin install ponytail@ponytail
```
```

`catalog/plugins/caveman/item.md`:
```markdown
---
name: caveman
category: plugin
source-url: https://github.com/JuliusBrussee/caveman
bundles: [lazy-mode]
---

## Why I use it
Compresses agent output to the technical substance — drops articles, filler,
and pleasantries while keeping code and error text exact. ~75% fewer tokens on
explanatory turns.

## Install
```
/plugin marketplace add JuliusBrussee/caveman
/plugin install caveman@caveman
```
```

`catalog/skills/whetstone/item.md`:
```markdown
---
name: whetstone
category: skill
source-url: https://github.com/iamakbarsha1/whetstone
bundles: []
---

## Why I use it
My own pack of agent skills, each distilled from one real engineering failure
and ending in a pre-flight checklist. Verification, safe contract changes,
planning, background jobs, code review.

## Install
```
/plugin marketplace add iamakbarsha1/whetstone
/plugin install whetstone@whetstone-skills
```
```

`catalog/hooks/block-dangerous-git/item.md`:
```markdown
---
name: block-dangerous-git
category: hook
source-url: self
bundles: [guardrails]
---

## Why I use it
A PreToolUse hook that blocks destructive git commands (force push, `reset
--hard`, `clean -fdx`, `branch -D`, ...) before the agent can run them. Cheap
insurance against a bad 3am autocomplete.

## Payload
Installed as a `PreToolUse` (matcher `Bash`) hook. See `snippet.json` and the
script in this folder.
```

`catalog/hooks/block-dangerous-git/block-dangerous-git.sh` — copy the real (already-safe, no-secrets) script verbatim from `~/.claude/hooks/block-dangerous-git.sh`. During implementation:
```bash
cp ~/.claude/hooks/block-dangerous-git.sh catalog/hooks/block-dangerous-git/block-dangerous-git.sh
```
Then run it through the scrubber gate at publish (Task 4). If the file is missing at implementation time, substitute this minimal equivalent:
```bash
#!/usr/bin/env bash
# PreToolUse guard: block destructive git commands. Reads hook JSON on stdin.
set -euo pipefail
payload="$(cat)"
cmd="$(printf '%s' "$payload" | jq -r '.tool_input.command // empty' 2>/dev/null || true)"
case "$cmd" in
  *"git push"*--force*|*"git push -f"*|*"git reset --hard"*|*"git clean -"*f*|*"git branch -D"*|*"git checkout ."*)
    echo "blocked: dangerous git command ($cmd)" >&2
    exit 2 ;;   # exit 2 = block the tool call
esac
exit 0
```

`catalog/hooks/block-dangerous-git/snippet.json`:
```json
{
  "event": "PreToolUse",
  "marker": "block-dangerous-git.sh",
  "script": "block-dangerous-git.sh",
  "group": {
    "matcher": "Bash",
    "hooks": [
      { "type": "command", "command": "bash \"__HOOKDIR__/block-dangerous-git.sh\"" }
    ]
  }
}
```

`catalog/hooks/task-observer-activate/item.md`:
```markdown
---
name: task-observer-activate
category: hook
source-url: self
bundles: []
---

## Why I use it
A SessionStart hook that injects a reminder to activate the task-observer skill
at the start of any tool-using session, so skill-improvement observations get
captured throughout the work.

## Payload
Installed as a `SessionStart` hook. See `snippet.json`.
```

`catalog/hooks/task-observer-activate/task-observer-activate.sh` — copy from `~/.claude/hooks/task-observer-activate.sh` (recon: no secrets). Fallback minimal version:
```bash
#!/usr/bin/env bash
# SessionStart hook: nudge activation of the task-observer skill.
printf '%s\n' "TASK-OBSERVER: invoke the task-observer skill before starting tool-using work."
exit 0
```

`catalog/hooks/task-observer-activate/snippet.json`:
```json
{
  "event": "SessionStart",
  "marker": "task-observer-activate.sh",
  "script": "task-observer-activate.sh",
  "group": {
    "hooks": [
      { "type": "command", "command": "bash \"__HOOKDIR__/task-observer-activate.sh\"" }
    ]
  }
}
```

`catalog/config/stop-slop/item.md`:
```markdown
---
name: stop-slop
category: config
source-url: self
bundles: [guardrails]
---

## Why I use it
A CLAUDE.md rule that bans AI-slop vocabulary and filler framing across all
output — docs, PRs, commits, comments. Keeps prose direct and human.

## Payload
Appended to `~/.claude/CLAUDE.md`. See `snippet.md`.
```

`catalog/config/stop-slop/snippet.md`:
```markdown
## Stop Slop
- Never use AI-slop words/phrases: "dive into", "leverage", "streamline",
  "robust", "seamless", "comprehensive", "delve", "utilize", "empower".
- No em dashes for dramatic effect. No "In today's world" / "In conclusion" framing.
- No superlatives without evidence. No filler transitions ("That being said").
- Write direct, human prose — short sentences, plain words. Prefer "use" over
  "utilize", "help" over "facilitate", "improve" over "enhance".
```

- [ ] **Step 4: Run test to verify it passes**

Run: `bash test/test-catalog.sh`
Expected: PASS — `PASS: test-catalog`.

- [ ] **Step 5: Commit**

```bash
git add catalog/ test/test-catalog.sh
git commit -m "feat: seed catalog — 6 items (plugins, skill, hooks, config) with installer payloads"
```

---

## Task 3: Scrubber (`scripts/scrub.py`) — redaction + fail-closed re-scan

**Files:**
- Create: `scripts/scrub.py`
- Test: `test/test-scrub.sh`

**Interfaces:**
- Consumes: nothing (self-contained, stdlib only).
- Produces: CLI contract used by `sync-scrub.sh` (Task 4) —
  - `python3 scripts/scrub.py <dir>` — redacts all text files under `<dir>` in place, then re-scans.
  - Exit codes: `0` clean; `1` a secret-shape survivor (always fatal); `2` an identity-class survivor not waived; `3` a `.secrets-denylist` literal value found in output. Prints each finding as `LEAK <class> <file>:<line>` to stderr.
  - Reads optional `<dir>/../.secrets-denylist` (one real value per line) and `<dir>/../.scrub-waivers` (one `file:pattern-name` per line) relative to CWD.

- [ ] **Step 1: Write the failing test** — `test/test-scrub.sh`

```bash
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
```

- [ ] **Step 2: Run test to verify it fails**

Run: `bash test/test-scrub.sh`
Expected: FAIL — `scrub.py` doesn't exist (`No such file or directory`).

- [ ] **Step 3: Implement `scripts/scrub.py`**

```python
#!/usr/bin/env python3
"""Redact private values from a publish directory, then fail-closed re-scan.

Usage: scrub.py <dir>
Exit: 0 clean | 1 secret-shape survivor | 2 unwaived identity survivor
      | 3 .secrets-denylist literal found
"""
import math
import os
import re
import sys

# (name, compiled, placeholder, klass) — klass: "secret" always fatal; "identity" waivable.
_P = [
    ("api-key",        r"(?<![A-Za-z0-9])sk-(?:ant-)?[A-Za-z0-9_-]{20,}", "<REDACTED_API_KEY>", "secret"),
    ("gh-token",       r"\bgh[pousr]_[A-Za-z0-9]{30,}\b",                 "<REDACTED_GH_TOKEN>", "secret"),
    ("jwt",            r"\beyJ[A-Za-z0-9_-]{10,}\.[A-Za-z0-9_-]{10,}\.[A-Za-z0-9_-]{10,}\b", "<REDACTED_TOKEN>", "secret"),
    ("base64-blob",    r"\b[A-Za-z0-9+/]{40,}={0,2}\b",                   "<REDACTED_TOKEN>", "secret"),
    ("long-hex",       r"\b[0-9a-f]{32,}\b",                             "<REDACTED_HEX>",   "secret"),
    ("org-email",      r"[A-Za-z0-9._%+-]+@cardioone\.com",              "<ORG_EMAIL>",      "secret"),
    ("email",          r"[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}", "<EMAIL>",         "secret"),
    ("gh-host-alias",  r"github\.com-(?:work|personal|cardioone|[A-Za-z0-9._-]+)", "github.com-<CONTEXT>", "identity"),
    ("gh-handle",      r"\biamakbarsha[0-9]\b",                          "<GH_HANDLE>",      "identity"),
    ("home-path",      r"/Users/[^/\"'\s]+",                             "$HOME",            "identity"),
    ("org-name",       r"(?i)\bcardioone\b",                            "<ORG>",            "identity"),
    ("cli-proxy",      r"(?i)(?:\brtk\b|rtk-ai/rtk|rust token killer)",  "<CLI_PROXY>",      "identity"),
    ("project-name",   r"(?i)\b(?:cortex|nodeterm|tradingview-mcp-jackson|claude-work|claude-personal)\b", "<PROJECT>", "identity"),
]
PATTERNS = [(n, re.compile(rx), ph, k) for (n, rx, ph, k) in _P]
PLACEHOLDERS = {ph for (_, _, ph, _) in _P} | {"$HOME"}


def is_text(path):
    try:
        with open(path, "rb") as f:
            return b"\0" not in f.read(4096)
    except OSError:
        return False


def entropy(s):
    if not s:
        return 0.0
    from collections import Counter
    n = len(s)
    return -sum((c / n) * math.log2(c / n) for c in Counter(s).values())


def redact(text):
    for _, rx, ph, _ in PATTERNS:
        text = rx.sub(ph, text)
    return text


def rescan(text):
    """Return list of (klass, name) survivors."""
    hits = []
    for name, rx, ph, klass in PATTERNS:
        for m in rx.finditer(text):
            if m.group(0) in PLACEHOLDERS:
                continue
            hits.append((klass, name))
    # entropy backstop: long opaque runs the shape-regexes missed
    for tok in re.findall(r"[A-Za-z0-9_\-+/]{20,}", text):
        if tok in PLACEHOLDERS or tok.startswith("<REDACTED"):
            continue
        if entropy(tok) > 4.0:
            hits.append(("secret", "high-entropy"))
    return hits


def main():
    if len(sys.argv) != 2:
        print("usage: scrub.py <dir>", file=sys.stderr)
        return 3
    root = sys.argv[1]
    denylist = []
    dfile = os.path.join(os.getcwd(), ".secrets-denylist")
    if os.path.exists(dfile):
        denylist = [ln.strip() for ln in open(dfile) if ln.strip()]
    waivers = set()
    wfile = os.path.join(os.getcwd(), ".scrub-waivers")
    if os.path.exists(wfile):
        waivers = {ln.strip() for ln in open(wfile) if ln.strip()}

    worst = 0
    for dpath, _, files in os.walk(root):
        for fn in files:
            fp = os.path.join(dpath, fn)
            if not is_text(fp):
                continue
            text = open(fp, encoding="utf-8", errors="replace").read()
            text = redact(text)
            open(fp, "w", encoding="utf-8").write(text)
            rel = os.path.relpath(fp, root)
            # denylist backstop (real values, out-of-band)
            for val in denylist:
                if val and val in text:
                    print(f"LEAK denylist {rel}", file=sys.stderr)
                    worst = max(worst, 3)
            for klass, name in rescan(text):
                if klass == "identity" and f"{rel}:{name}" in waivers:
                    continue
                print(f"LEAK {klass}:{name} {rel}", file=sys.stderr)
                worst = max(worst, 1 if klass == "secret" else 2)
    return worst


if __name__ == "__main__":
    sys.exit(main())
```

- [ ] **Step 4: Run test to verify it passes**

Run: `bash test/test-scrub.sh`
Expected: PASS — `PASS: test-scrub`.

- [ ] **Step 5: Commit**

```bash
git add scripts/scrub.py test/test-scrub.sh
git commit -m "feat: fail-closed scrubber (redaction, re-scan, entropy, denylist backstop)"
```

---

## Task 4: Sync orchestration (`scripts/sync-scrub.sh`) — allowlist copy → scrub → manual gate

**Files:**
- Create: `scripts/sync-scrub.sh`

**Interfaces:**
- Consumes: `sources.json` (Task 1), `scripts/scrub.py` (Task 3).
- Produces: `scripts/sync-scrub.sh` CLI —
  - `bash scripts/sync-scrub.sh` — copies every non-`exclude` file named in `sources.json` from `$CLAUDE_HOME` into `staging/`, runs the scrubber, and stops. Exits non-zero (fail-closed) if scrub finds a leak or a listed file is missing. Never commits, never pushes.

- [ ] **Step 1: Write the failing test** — extend `test/test-scrub.sh` with a sync check appended before `echo "PASS"`

```bash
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
```

- [ ] **Step 2: Run test to verify it fails**

Run: `bash test/test-scrub.sh`
Expected: FAIL — `sync-scrub.sh` missing.

- [ ] **Step 3: Implement `scripts/sync-scrub.sh`**

```bash
#!/usr/bin/env bash
# Copy allowlisted ~/.claude files into staging/, scrub them, stop for manual review.
# Fail-closed: any scrub leak or missing source aborts with non-zero exit.
set -uo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
CLAUDE_HOME="${CLAUDE_HOME:-$HOME/.claude}"
SOURCES="${SOURCES:-$ROOT/sources.json}"
STAGING="${STAGING:-$ROOT/staging}"
SCRUB="${SCRUB:-$ROOT/scripts/scrub.py}"
fail() { echo "sync-scrub: $*" >&2; exit 1; }

command -v jq >/dev/null || fail "jq required"
[ -f "$SOURCES" ] || fail "no sources.json at $SOURCES"

rm -rf "$STAGING"; mkdir -p "$STAGING"

# Copy every non-exclude entry; a listed-but-missing file is a hard error.
while IFS= read -r rel; do
  src="$CLAUDE_HOME/$rel"
  [ -e "$src" ] || fail "listed source missing: $src (fix sources.json or restore the file)"
  dest="$STAGING/$rel"
  mkdir -p "$(dirname "$dest")"
  cp "$src" "$dest"
done < <(jq -r '.entries[] | select(.sensitivity != "exclude") | .path' "$SOURCES")

# Fail-closed scrub over the whole staging tree.
if ! python3 "$SCRUB" "$STAGING"; then
  echo "sync-scrub: scrub found leaks — staging left for inspection, NOT publishable" >&2
  exit 1
fi

cat >&2 <<EOF
sync-scrub: OK. Scrubbed files are in: $STAGING
Manual gate: review 'git diff' / the staging tree by hand, then copy what you
want into catalog/ and commit yourself. Nothing was committed or pushed.
EOF
```

- [ ] **Step 4: Run test to verify it passes**

Run: `bash test/test-scrub.sh`
Expected: PASS — `PASS: test-scrub` (all three blocks green).

- [ ] **Step 5: Commit**

```bash
git add scripts/sync-scrub.sh test/test-scrub.sh
git commit -m "feat: sync-scrub — allowlist copy + fail-closed scrub + manual publish gate"
```

---

**END OF PART 1.** Continue with `2026-08-10-loadout-phase1-PART2.md` (Tasks 5–8: installer apply, hook merge, uninstall, README + self-review).
