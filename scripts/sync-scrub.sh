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
