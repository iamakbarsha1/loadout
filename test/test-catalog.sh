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
