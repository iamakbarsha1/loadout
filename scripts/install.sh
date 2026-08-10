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
{ [ -n "$HANDLE" ] && [ -n "$BUNDLE" ] && [ "$HANDLE/$BUNDLE" = "$REF" ] && [ "${BUNDLE#*/}" = "$BUNDLE" ]; } \
  || die "address must be exactly <handle>/<bundle>, got: $REF"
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
