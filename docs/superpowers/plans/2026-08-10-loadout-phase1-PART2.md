# loadout — Phase 1 Implementation Plan (PART 2 of 2)

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

> **This is PART 2** (Tasks 5–8: installer, hook merge, uninstall, README + self-review). Do PART 1 (`2026-08-10-loadout-phase1-PART1.md`, Tasks 1–4) first. The **Global Constraints** and **File Structure** in Part 1 apply here verbatim — re-read them before starting. Task numbers continue from Part 1.

---

## Task 5: Installer script (`scripts/install.sh`) — native plugins + dry-run + apply + remove

The installer is one cohesive script (native plugin printing, dry-run, apply, remove all share the same bundle-parsing and marker helpers, so splitting it produces more repetition than isolation). It is created whole here; Tasks 6 and 7 add the apply-lifecycle and remove assertions to `test/test-install.sh`.

**Files:**
- Create: `scripts/install.sh`
- Create: `test/test-install.sh` (dry-run block only in this task)

**Interfaces:**
- Consumes: `bundles/<name>.json` (Task 1), `catalog/hooks/<id>/snippet.json` + script (Task 2), `catalog/config/<id>/snippet.md` (Task 2).
- Produces: the installer CLI —
  - `install.sh <bundle>` — dry-run: print the plan (plugin commands + which files would change), write nothing. **Default mode.**
  - `install.sh <bundle> --apply` — back up, append config blocks to `CLAUDE.md`, copy hook scripts to `$CLAUDE_HOME/hooks/loadout/`, jq-merge hook groups into `settings.json`. Idempotent.
  - `install.sh --remove <bundle>` — strip this bundle's sentinel config blocks, remove its `_loadout`-tagged hook groups, delete its copied scripts.
  - Honors `CLAUDE_HOME` (default `$HOME/.claude`). Exit 3 if `jq` absent.

- [ ] **Step 1: Write the failing test** — `test/test-install.sh` (dry-run block)

```bash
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
```

- [ ] **Step 2: Run test to verify it fails**

Run: `bash test/test-install.sh`
Expected: FAIL — `install.sh` missing.

- [ ] **Step 3: Implement `scripts/install.sh` (complete)**

```bash
#!/usr/bin/env bash
# loadout installer — install/uninstall a bundle's hooks + config into ~/.claude,
# and print the /plugin commands for its external plugins.
#
#   install.sh <bundle>            # DRY-RUN (default): print the plan, write nothing
#   install.sh <bundle> --apply    # write: backup + merge hooks + append config + copy scripts
#   install.sh --remove <bundle>   # uninstall: strip loadout blocks + copied scripts
set -uo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
CLAUDE_HOME="${CLAUDE_HOME:-$HOME/.claude}"
SETTINGS="$CLAUDE_HOME/settings.json"
CLAUDEMD="$CLAUDE_HOME/CLAUDE.md"
HOOKDIR="$CLAUDE_HOME/hooks/loadout"

die() { echo "install: $*" >&2; exit 1; }
command -v jq >/dev/null || { echo "install: jq is required (not found)" >&2; exit 3; }

# ---- parse args ----
MODE="dryrun"; BUNDLE=""
if [ "${1:-}" = "--remove" ]; then MODE="remove"; BUNDLE="${2:-}"
else BUNDLE="${1:-}"; [ "${2:-}" = "--apply" ] && MODE="apply"; fi
[ -n "$BUNDLE" ] || die "usage: install.sh <bundle> [--apply] | --remove <bundle>"
BFILE="$ROOT/bundles/$BUNDLE.json"
[ -f "$BFILE" ] || die "no bundle: $BFILE"

backup()       { [ -f "$1" ] && cp "$1" "$1.loadout.bak.$(date +%s)"; }
begin_marker() { printf '<!-- >>> loadout:%s:%s >>> -->' "$1" "$2"; }
end_marker()   { printf '<!-- <<< loadout:%s:%s <<< -->' "$1" "$2"; }

plugins_cmds() { jq -r '.plugins[]? | "/plugin marketplace add \(.add)\n/plugin install \(.install)"' "$BFILE"; }
hook_ids()     { jq -r '.hooks[]?'  "$BFILE"; }
config_ids()   { jq -r '.config[]?' "$BFILE"; }

apply_config() { # $1=id
  local id="$1" snip="$ROOT/catalog/config/$1/snippet.md" b
  [ -f "$snip" ] || die "missing config snippet: $snip"
  b="$(begin_marker "$BUNDLE" "$id")"
  if [ -f "$CLAUDEMD" ] && grep -qF "$b" "$CLAUDEMD"; then return 0; fi   # idempotent
  backup "$CLAUDEMD"
  { printf '\n%s\n' "$b"; cat "$snip"; printf '%s\n' "$(end_marker "$BUNDLE" "$id")"; } >> "$CLAUDEMD"
}

apply_hook() { # $1=id
  local id="$1" dir="$ROOT/catalog/hooks/$1" meta="$ROOT/catalog/hooks/$1/snippet.json"
  local event marker script group
  [ -f "$meta" ] || die "missing hook snippet: $meta"
  event="$(jq -r .event "$meta")"; marker="$(jq -r .marker "$meta")"; script="$(jq -r .script "$meta")"
  [ -f "$dir/$script" ] || die "missing hook script: $dir/$script"
  mkdir -p "$HOOKDIR"; cp "$dir/$script" "$HOOKDIR/$script"; chmod +x "$HOOKDIR/$script"
  group="$(jq -c --arg hd "$HOOKDIR" --arg b "$BUNDLE" \
    '.group | (.hooks[].command |= gsub("__HOOKDIR__"; $hd)) | . + {_loadout:$b}' "$meta")"
  [ -f "$SETTINGS" ] || echo '{}' > "$SETTINGS"
  backup "$SETTINGS"
  jq --arg event "$event" --arg marker "$marker" --argjson entry "$group" '
    .hooks //= {} | .hooks[$event] //= [] |
    .hooks[$event] |= (if any(.[]?; [ (.hooks // [])[].command ] | any(. // "" | contains($marker)))
                       then . else . + [$entry] end)
  ' "$SETTINGS" > "$SETTINGS.tmp" && mv "$SETTINGS.tmp" "$SETTINGS"
}

remove_config() { # $1=id
  local id="$1" b e
  [ -f "$CLAUDEMD" ] || return 0
  b="$(begin_marker "$BUNDLE" "$id")"; e="$(end_marker "$BUNDLE" "$id")"
  backup "$CLAUDEMD"
  awk -v b="$b" -v e="$e" 'index($0,b){skip=1} skip==0{print} index($0,e){skip=0}' \
    "$CLAUDEMD" > "$CLAUDEMD.tmp" && mv "$CLAUDEMD.tmp" "$CLAUDEMD"
}

remove_hook() { # $1=id
  local id="$1" meta="$ROOT/catalog/hooks/$1/snippet.json" script
  [ -f "$SETTINGS" ] || return 0
  script="$(jq -r .script "$meta" 2>/dev/null || echo "")"
  backup "$SETTINGS"
  jq --arg b "$BUNDLE" \
    'if .hooks then .hooks |= with_entries(.value |= map(select(._loadout != $b))) else . end' \
    "$SETTINGS" > "$SETTINGS.tmp" && mv "$SETTINGS.tmp" "$SETTINGS"
  [ -n "$script" ] && rm -f "$HOOKDIR/$script"
  [ -d "$HOOKDIR" ] && rmdir "$HOOKDIR" 2>/dev/null || true
}

case "$MODE" in
  dryrun)
    echo "== loadout dry-run: $BUNDLE (writes nothing; re-run with --apply) =="
    if [ -n "$(plugins_cmds)" ]; then echo "-- plugins (paste into Claude Code) --"; plugins_cmds; fi
    for id in $(config_ids); do echo "-- config -> CLAUDE.md [$id]"; done
    for id in $(hook_ids);   do echo "-- hook   -> settings.json [$id] (event $(jq -r .event "$ROOT/catalog/hooks/$id/snippet.json"))"; done
    ;;
  apply)
    echo "== loadout apply: $BUNDLE =="
    if [ -n "$(plugins_cmds)" ]; then echo "Run these in Claude Code to add the plugins:"; plugins_cmds; fi
    for id in $(config_ids); do apply_config "$id"; echo "config applied: $id"; done
    for id in $(hook_ids);   do apply_hook   "$id"; echo "hook applied: $id"; done
    ;;
  remove)
    echo "== loadout remove: $BUNDLE =="
    for id in $(config_ids); do remove_config "$id"; echo "config removed: $id"; done
    for id in $(hook_ids);   do remove_hook   "$id"; echo "hook removed: $id"; done
    ;;
esac
```

- [ ] **Step 4: Run test to verify it passes**

Run: `bash test/test-install.sh`
Expected: PASS — `PASS: test-install (dry-run)`.

- [ ] **Step 5: Commit**

```bash
git add scripts/install.sh test/test-install.sh
git commit -m "feat: installer — native plugin printing + dry-run plan (writes nothing)"
```

---

## Task 6: Installer apply — verify merge, backup, and idempotency

**Files:**
- Modify: `test/test-install.sh` (append the apply + idempotency block before the final `echo`)

**Interfaces:**
- Consumes: `install.sh <bundle> --apply` (Task 5).
- Produces: no new interface — proves the apply path is correct and idempotent.

- [ ] **Step 1: Write the failing test** — replace the final `echo "PASS: test-install (dry-run)"` line in `test/test-install.sh` with this block:

```bash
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

echo "PASS: test-install (apply+idempotent)"
```

- [ ] **Step 2: Run test to verify it fails, then passes**

Run: `bash test/test-install.sh`
Expected: PASS — `PASS: test-install (apply+idempotent)`. (Task 5's installer already implements apply, so this asserts existing behavior. If any assert fails, fix `install.sh` — most likely the jq marker guard or the `__HOOKDIR__` gsub — until green.)

- [ ] **Step 3: Commit**

```bash
git add test/test-install.sh
git commit -m "test: installer apply — merge, script copy, backup, idempotency"
```

---

## Task 7: Installer remove — verify clean uninstall, wire into run.sh

**Files:**
- Modify: `test/test-install.sh` (append remove block)
- Verify: `test/run.sh` already globs `test-install.sh` (Task 1) — no change needed, just confirm.

**Interfaces:**
- Consumes: `install.sh --remove <bundle>` (Task 5).
- Produces: proves uninstall restores pre-install state.

- [ ] **Step 1: Write the failing test** — replace the final `echo "PASS: test-install (apply+idempotent)"` with:

```bash
# ---- remove restores the pre-install state ----
bash "$ROOT/scripts/install.sh" --remove guardrails >/dev/null
jq -e '(.hooks.PreToolUse // []) | map(select(._loadout=="guardrails")) | length==0' "$home/settings.json" >/dev/null \
  || fail "remove should strip all guardrails hook groups"
grep -qF 'loadout:guardrails:stop-slop' "$home/CLAUDE.md" && fail "config block not removed from CLAUDE.md"
[ -f "$home/hooks/loadout/block-dangerous-git.sh" ] && fail "copied hook script not removed"

echo "PASS: test-install"
```

- [ ] **Step 2: Run test to verify it passes**

Run: `bash test/test-install.sh`
Expected: PASS — `PASS: test-install`.

- [ ] **Step 3: Run the whole suite**

Run: `bash test/run.sh`
Expected: each `== test-*.sh ==` prints PASS, ending with `ALL TESTS PASSED`.

- [ ] **Step 4: Commit**

```bash
git add test/test-install.sh
git commit -m "test: installer remove — clean uninstall of hooks, config, scripts"
```

---

## Task 8: README + publish workflow doc + final review

**Files:**
- Create: `README.md`

**Interfaces:**
- Consumes: everything. Documents install + publish for a stranger.
- Produces: the public front door.

- [ ] **Step 1: Write `README.md`**

```markdown
# loadout

The Claude Code setup I actually run — skills, plugins, hooks, and config —
that you can browse and install as themed bundles.

Sibling project to [whetstone](https://github.com/iamakbarsha1/whetstone)
(my failure-distilled skills), which is one of the items featured here.

## Bundles

- **lazy-mode** — `ponytail` (laziest solution that works) + `caveman` (terse output).
  Pure Claude Code plugins.
- **guardrails** — a PreToolUse hook that blocks dangerous git commands + a
  CLAUDE.md anti-slop writing rule. Installed by the merge installer.

## Install a bundle

Dry-run first (writes nothing — shows exactly what will change):

```bash
scripts/install.sh guardrails
```

Apply it:

```bash
scripts/install.sh guardrails --apply
```

Remove it:

```bash
scripts/install.sh --remove guardrails
```

For plugin bundles (`lazy-mode`), the installer prints the `/plugin` commands to
paste into Claude Code. Requires `jq`. Every change to `settings.json` /
`CLAUDE.md` is backed up (`*.loadout.bak.*`) and wrapped in `loadout:` markers so
`--remove` is clean. macOS/Linux only.

## How the catalog is kept honest (for me)

Content is synced from my `~/.claude` and scrubbed before publish — never
committed raw:

```bash
scripts/sync-scrub.sh      # copy allowlisted files -> staging/, redact, stop
# then review staging/ by hand and copy what's clean into catalog/
```

The scrubber is fail-closed: any surviving secret shape aborts the run. Real
values live only in a gitignored `.secrets-denylist` as a backstop. Only files
listed (non-`exclude`) in `sources.json` are ever synced.

## License

CC-BY-4.0.
```

- [ ] **Step 2: De-slop the README**

Run the `humanizer` skill on `README.md` and apply its edits (user standing rule: run humanizer on prose deliverables before finalizing). Keep it terse.

- [ ] **Step 3: Final verification**

Run: `bash test/run.sh`
Expected: `ALL TESTS PASSED`.

Then a real dry-run smoke check against your actual home (safe — writes nothing):
Run: `scripts/install.sh lazy-mode`
Expected: prints the four `/plugin ...` lines, no file changes.

- [ ] **Step 4: Commit**

```bash
git add README.md
git commit -m "docs: README — bundles, install/remove, publish workflow"
```

---

## Self-Review (run against the spec — do this before declaring Phase 1 done)

**1. Spec coverage** — map each spec section to a task:
- Repo layout → Task 1 + 2 (JSON configs instead of YAML; no marketplace.json — both flagged in Global Constraints).
- Catalog `item.md` schema → Task 2 (+ `test-catalog.sh` enforces frontmatter).
- Bundles (themed, mix-and-match) → Task 1 (`lazy-mode` native, `guardrails` merge).
- Sync + scrub, allowlist, fail-closed, manual gate → Tasks 3 + 4.
- Installer: native + jq merge + sentinels + backup + dry-run + uninstall → Tasks 5–7.
- Tests (scrubber fail-closed; installer idempotent + backup + uninstall) → Tasks 3, 6, 7.
- Phasing (P1 target) → this plan is exactly P1; P2/P3 untouched.

**2. Placeholder scan** — the only intentional literal token is `__HOOKDIR__` in hook snippets (Task 2), expanded by `apply_hook` (Task 5) and asserted expanded (Task 6). No TBD/TODO steps.

**3. Type/name consistency** — verify across tasks: bundle keys `plugins[].{add,install}` / `hooks[]` / `config[]` (Task 1) are read identically in `install.sh` (Task 5). Hook snippet keys `event/marker/script/group` (Task 2) match `apply_hook`/`remove_hook`/`test-catalog.sh` (Tasks 2, 5). Sentinel format `loadout:<bundle>:<id>` is identical in `apply_config`, `remove_config`, and the test greps. `_loadout` tag written by `apply_hook` and filtered by `remove_hook` + the test.

**4. Deliberate deviations from spec (accept or revisit before executing):**
- Config/bundle format YAML → **JSON** (zero-dep parsing; jq already required).
- Dropped loadout's own `.claude-plugin/marketplace.json` (YAGNI — bundles point at external marketplaces).
- Added the `guardrails` bundle beyond the spec's single `lazy-mode`, because `lazy-mode` is native-plugin-only and never exercises the risky merge installer — the dangerous code needs a bundle that actually runs it, under test.

## Execution Handoff

Two execution options:

1. **Subagent-Driven (recommended)** — dispatch a fresh subagent per task, review between tasks (REQUIRED SUB-SKILL: superpowers:subagent-driven-development).
2. **Inline Execution** — execute in this session with checkpoints (REQUIRED SUB-SKILL: superpowers:executing-plans).
```
