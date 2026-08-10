#!/bin/bash
# git-guardrails (softened): block irreversible git ops only.
# Normal `git push` is intentionally allowed — PR/branch flow depends on it.
# Force-push and history/working-tree destroyers are blocked.

INPUT=$(cat)
COMMAND=$(echo "$INPUT" | jq -r '.tool_input.command')

DANGEROUS_PATTERNS=(
  "push .*--force"
  "push .*-f( |$)"
  "reset --hard"
  "git clean -fd"
  "git clean -f"
  "git branch -D"
  "git checkout \."
  "git restore \."
)

for pattern in "${DANGEROUS_PATTERNS[@]}"; do
  if echo "$COMMAND" | grep -qE "$pattern"; then
    echo "BLOCKED: '$COMMAND' matches dangerous pattern '$pattern'. The user has prevented you from doing this. If truly needed, ask the user to run it manually with the ! prefix." >&2
    exit 2
  fi
done

exit 0
