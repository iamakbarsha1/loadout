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
