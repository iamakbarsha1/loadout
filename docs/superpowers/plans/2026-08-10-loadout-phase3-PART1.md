# loadout — Phase 3 Implementation Plan (PART 1 of 2)

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`).

> **PART 1** = Task 1 (restructure + handle-aware installer). **PART 2** (`…-phase3-PART2.md`) = Task 2 (collision-isolation test) + Task 3 (README + final review). Task numbers continue across both.

**Goal:** Restructure loadout into `contributors/<handle>/` with namespaced item identity, migrate the existing author, and make `install.sh` handle-aware so cross-contributor id collisions and wrong-item uninstall are impossible. Pure git + installer; no site/CLI/CI.

**Architecture:** Everything a contributor owns moves under `contributors/<handle>/{profile.json,catalog,bundles}`. Bundle addressing becomes `<handle>/<bundle>`. Installer markers carry the handle (`loadout:<handle>:<bundle>:<id>`, `_loadout:"<handle>:<bundle>"`), hook scripts land in `~/.claude/hooks/loadout/<handle>/`, and the hook idempotency/dedup key is the per-handle script path.

**Tech Stack:** bash, `jq` (hard dep), `python3` (scrubber, unchanged this phase), `git`.

## Global Constraints

- Preserve every Phase-1/2 installer guarantee: dry-run default, timestamped backup before each mutation, idempotent `--apply`, **byte-exact** `--remove`, `jq` hard-dep (exit 3 if absent), `CLAUDE_HOME` override.
- Add a `LOADOUT_ROOT` override so tests can run the installer against a temp repo tree with multiple contributors.
- No behavior change to `scrub.py` / `sync-scrub.sh` this phase (community mode is Phase 4).
- Top-level `catalog/` and `bundles/` cease to exist; `sources.json`, `scripts/`, `test/`, `docs/`, `README.md` stay at repo root.

---

## File Structure

```
contributors/iamakbarsha1/
  profile.json                 # NEW (Task 1)
  bundles/{lazy-mode,guardrails}.json   # git mv from ./bundles/
  catalog/{skills,plugins,mcp,hooks,config}/…   # git mv from ./catalog/
scripts/install.sh             # rewritten handle-aware (Task 1)
test/test-config.sh            # bundles glob + profile validation (Task 1)
test/test-catalog.sh           # contributors/* catalog glob (Task 1)
test/test-install.sh           # iamakbarsha1/guardrails addressing (Task 1)
test/test-collision.sh         # per-handle uninstall isolation (Task 2)
README.md                      # new addressing (Task 3)
```

---

## Task 1: Restructure + handle-aware installer

**Files:**
- Create: `contributors/iamakbarsha1/profile.json`
- Move: `catalog/` → `contributors/iamakbarsha1/catalog/`, `bundles/` → `contributors/iamakbarsha1/bundles/`
- Rewrite: `scripts/install.sh`
- Modify: `test/test-config.sh`, `test/test-catalog.sh`, `test/test-install.sh`

**Interfaces:**
- Produces: installer CLI `install.sh <handle>/<bundle> [--apply] | --remove <handle>/<bundle>`; markers `loadout:<handle>:<bundle>:<id>` and `_loadout:"<handle>:<bundle>"`; hook dir `$CLAUDE_HOME/hooks/loadout/<handle>/`; `LOADOUT_ROOT` override. `profile.json` schema `{handle,displayName,bio,links[],tags[]}` with `handle==dirname`.

- [ ] **Step 1: Update the tests first (they will fail)**

`test/test-config.sh` — replace the bundles loop and add profile validation:
```bash
#!/usr/bin/env bash
set -uo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
fail() { echo "FAIL: $*" >&2; exit 1; }
command -v jq >/dev/null || fail "jq not installed (required)"

sj="$ROOT/sources.json"
[ -f "$sj" ] || fail "missing $sj"
jq -e . "$sj" >/dev/null || fail "sources.json is not valid JSON"
jq -e '.entries | type == "array" and length > 0' "$sj" >/dev/null || fail "sources.json .entries must be a non-empty array"
jq -e 'all(.entries[]; has("path") and has("category") and (.sensitivity | IN("safe","needs-scrub","exclude")))' "$sj" >/dev/null \
  || fail "each sources entry needs path, category, sensitivity in {safe,needs-scrub,exclude}"

# profiles
found=0
for pf in "$ROOT"/contributors/*/profile.json; do
  [ -e "$pf" ] || continue
  found=1
  jq -e . "$pf" >/dev/null || fail "$pf is not valid JSON"
  jq -e 'has("handle") and has("displayName") and has("bio") and (.links|type=="array") and (.tags|type=="array")' "$pf" >/dev/null \
    || fail "$pf missing required keys (handle, displayName, bio, links[], tags[])"
  dir="$(basename "$(dirname "$pf")")"
  h="$(jq -r .handle "$pf")"
  [ "$h" = "$dir" ] || fail "$pf handle '$h' must equal dir name '$dir'"
done
[ "$found" = 1 ] || fail "no contributor profiles found"

# bundles (now under contributors/*/bundles/)
found=0
for bj in "$ROOT"/contributors/*/bundles/*.json; do
  [ -e "$bj" ] || continue
  found=1
  jq -e . "$bj" >/dev/null || fail "$bj is not valid JSON"
  jq -e 'has("name") and has("description") and (.plugins|type=="array") and (.hooks|type=="array") and (.config|type=="array")' "$bj" >/dev/null \
    || fail "$bj missing required keys (name, description, plugins[], hooks[], config[])"
  jq -e 'all(.plugins[]?; has("add") and has("install"))' "$bj" >/dev/null || fail "$bj plugins need add+install"
done
[ "$found" = 1 ] || fail "no bundles found"

echo "PASS: test-config"
```

`test/test-catalog.sh` — repoint globs to `contributors/*/catalog`:
```bash
#!/usr/bin/env bash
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
done < <(find "$ROOT/contributors" -path '*/catalog/*' -name item.md)
[ "$found" = 1 ] || fail "no catalog items found"

for meta in "$ROOT"/contributors/*/catalog/hooks/*/snippet.json; do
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

`test/test-install.sh` — new addressing + namespaced assertions (full replacement):
```bash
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
```

- [ ] **Step 2: Run tests to verify they fail**

Run: `bash test/run.sh`
Expected: FAIL — no `contributors/` yet; `install.sh` still old addressing.

- [ ] **Step 3: Migrate the layout**

```bash
cd /Users/akbarsha/Documents/code/loadout
mkdir -p contributors/iamakbarsha1
git mv catalog contributors/iamakbarsha1/catalog
git mv bundles contributors/iamakbarsha1/bundles
```

Create `contributors/iamakbarsha1/profile.json`:
```json
{
  "handle": "iamakbarsha1",
  "displayName": "akbarsha",
  "bio": "Lazy-senior-dev Claude Code setup: verification-first skills, terse output, guardrails, GSD workflow.",
  "links": [{ "label": "GitHub", "url": "https://github.com/iamakbarsha1" }],
  "tags": ["lazy-mode", "gsd", "verification", "guardrails", "testing"]
}
```

- [ ] **Step 4: Rewrite `scripts/install.sh` (handle-aware, complete)**

```bash
#!/usr/bin/env bash
# loadout installer — install/uninstall a contributor's bundle into ~/.claude,
# and print the /plugin commands for its external plugins.
#
#   install.sh <handle>/<bundle>            # DRY-RUN (default): print the plan, write nothing
#   install.sh <handle>/<bundle> --apply    # write: backup + merge hooks + append config + copy scripts
#   install.sh --remove <handle>/<bundle>   # uninstall: strip this contributor's blocks + copied scripts
set -uo pipefail
ROOT="${LOADOUT_ROOT:-$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)}"
CLAUDE_HOME="${CLAUDE_HOME:-$HOME/.claude}"
SETTINGS="$CLAUDE_HOME/settings.json"
CLAUDEMD="$CLAUDE_HOME/CLAUDE.md"

die() { echo "install: $*" >&2; exit 1; }
command -v jq >/dev/null || { echo "install: jq is required (not found)" >&2; exit 3; }

# ---- parse args ----
MODE="dryrun"; REF=""
if [ "${1:-}" = "--remove" ]; then MODE="remove"; REF="${2:-}"
else REF="${1:-}"; [ "${2:-}" = "--apply" ] && MODE="apply"; fi
[ -n "$REF" ] || die "usage: install.sh <handle>/<bundle> [--apply] | --remove <handle>/<bundle>"
HANDLE="${REF%%/*}"; BUNDLE="${REF#*/}"
{ [ -n "$HANDLE" ] && [ -n "$BUNDLE" ] && [ "$HANDLE/$BUNDLE" = "$REF" ]; } || die "address must be <handle>/<bundle>, got: $REF"
CBASE="$ROOT/contributors/$HANDLE"
BFILE="$CBASE/bundles/$BUNDLE.json"
[ -f "$BFILE" ] || die "no bundle: $BFILE"
CATALOG="$CBASE/catalog"
HOOKDIR="$CLAUDE_HOME/hooks/loadout/$HANDLE"

backup()       { [ -f "$1" ] && cp "$1" "$1.loadout.bak.$(date +%s)"; }
begin_marker() { printf '<!-- >>> loadout:%s:%s:%s >>> -->' "$HANDLE" "$BUNDLE" "$1"; }
end_marker()   { printf '<!-- <<< loadout:%s:%s:%s <<< -->' "$HANDLE" "$BUNDLE" "$1"; }

plugins_cmds() { jq -r '.plugins[]? | "/plugin marketplace add \(.add)\n/plugin install \(.install)"' "$BFILE"; }
hook_ids()     { jq -r '.hooks[]?'  "$BFILE"; }
config_ids()   { jq -r '.config[]?' "$BFILE"; }

apply_config() { # $1=id
  local id="$1" snip="$CATALOG/config/$1/snippet.md" b
  [ -f "$snip" ] || die "missing config snippet: $snip"
  b="$(begin_marker "$id")"
  if [ -f "$CLAUDEMD" ] && grep -qF "$b" "$CLAUDEMD"; then return 0; fi
  backup "$CLAUDEMD"
  { printf '\n%s\n' "$b"; cat "$snip"; printf '%s\n' "$(end_marker "$id")"; } >> "$CLAUDEMD"
}

apply_hook() { # $1=id
  local id="$1" dir="$CATALOG/hooks/$1" meta="$CATALOG/hooks/$1/snippet.json"
  local event script pathmark group
  [ -f "$meta" ] || die "missing hook snippet: $meta"
  event="$(jq -r .event "$meta")"; script="$(jq -r .script "$meta")"
  [ -f "$dir/$script" ] || die "missing hook script: $dir/$script"
  mkdir -p "$HOOKDIR"; cp "$dir/$script" "$HOOKDIR/$script"; chmod +x "$HOOKDIR/$script"
  pathmark="$HOOKDIR/$script"   # per-handle path → dedup can't collide across contributors
  group="$(jq -c --arg hd "$HOOKDIR" --arg tag "$HANDLE:$BUNDLE" \
    '.group | (.hooks[].command |= gsub("__HOOKDIR__"; $hd)) | . + {_loadout:$tag}' "$meta")"
  [ -f "$SETTINGS" ] || echo '{}' > "$SETTINGS"
  backup "$SETTINGS"
  jq --arg event "$event" --arg mark "$pathmark" --argjson entry "$group" '
    .hooks //= {} | .hooks[$event] //= [] |
    .hooks[$event] |= (if any(.[]?; [ (.hooks // [])[].command ] | any(. // "" | contains($mark)))
                       then . else . + [$entry] end)
  ' "$SETTINGS" > "$SETTINGS.tmp" && mv "$SETTINGS.tmp" "$SETTINGS"
}

remove_config() { # $1=id
  local id="$1" b e
  [ -f "$CLAUDEMD" ] || return 0
  b="$(begin_marker "$id")"; e="$(end_marker "$id")"
  backup "$CLAUDEMD"
  awk -v b="$b" -v e="$e" '
    function flush(){ if (have) { print prev; have=0 } }
    index($0,b) { if (have && prev=="") have=0; else flush(); skip=1; next }
    skip        { if (index($0,e)) skip=0; next }
    { flush(); prev=$0; have=1 }
    END { flush() }
  ' "$CLAUDEMD" > "$CLAUDEMD.tmp" && mv "$CLAUDEMD.tmp" "$CLAUDEMD"
}

remove_hook() { # $1=id
  local id="$1" meta="$CATALOG/hooks/$1/snippet.json" script tag="$HANDLE:$BUNDLE"
  [ -f "$SETTINGS" ] || return 0
  script="$(jq -r .script "$meta" 2>/dev/null || echo "")"
  backup "$SETTINGS"
  jq --arg tag "$tag" '
    if has("hooks") then
      .hooks |= ( to_entries
                  | map(.value |= map(select(._loadout != $tag)))
                  | map(select(.value | length > 0))
                  | from_entries )
      | (if (.hooks | length) == 0 then del(.hooks) else . end)
    else . end
  ' "$SETTINGS" > "$SETTINGS.tmp" && mv "$SETTINGS.tmp" "$SETTINGS"
  [ -n "$script" ] && rm -f "$HOOKDIR/$script"
  [ -d "$HOOKDIR" ] && rmdir "$HOOKDIR" 2>/dev/null || true
  rmdir "$CLAUDE_HOME/hooks/loadout" 2>/dev/null || true
}

case "$MODE" in
  dryrun)
    echo "== loadout dry-run: $HANDLE/$BUNDLE (writes nothing; re-run with --apply) =="
    if [ -n "$(plugins_cmds)" ]; then echo "-- plugins (paste into Claude Code) --"; plugins_cmds; fi
    for id in $(config_ids); do echo "-- config -> CLAUDE.md [$id]"; done
    for id in $(hook_ids);   do echo "-- hook   -> settings.json [$id] (event $(jq -r .event "$CATALOG/hooks/$id/snippet.json"))"; done
    ;;
  apply)
    echo "== loadout apply: $HANDLE/$BUNDLE =="
    if [ -n "$(plugins_cmds)" ]; then echo "Run these in Claude Code to add the plugins:"; plugins_cmds; fi
    for id in $(config_ids); do apply_config "$id"; echo "config applied: $id"; done
    for id in $(hook_ids);   do apply_hook   "$id"; echo "hook applied: $id"; done
    ;;
  remove)
    echo "== loadout remove: $HANDLE/$BUNDLE =="
    for id in $(config_ids); do remove_config "$id"; echo "config removed: $id"; done
    for id in $(hook_ids);   do remove_hook   "$id"; echo "hook removed: $id"; done
    ;;
esac
```

- [ ] **Step 5: Run the suite to verify it passes**

Run: `bash test/run.sh`
Expected: PASS — `ALL TESTS PASSED`.

- [ ] **Step 6: Commit**

```bash
git add -A
git commit -m "restructure: contributors/<handle>/ layout + handle-aware installer (namespaced markers, per-handle hook dir)"
```

---

**END OF PART 1.** Continue with `2026-08-10-loadout-phase3-PART2.md` (Task 2: collision-isolation test; Task 3: README + final review).
