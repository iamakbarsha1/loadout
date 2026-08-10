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
