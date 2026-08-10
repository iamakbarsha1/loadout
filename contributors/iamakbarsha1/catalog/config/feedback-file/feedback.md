# User Feedback & Preferences

> This file is loaded every session. Claude must follow all rules below.
> Updated by running `/extract-feedback` at end of sessions.

## Corrections

- When adding MCP servers, default to `--scope user` (global) — user had to correct from local to user scope
- Don't leave duplicate configs at different scopes — user asked to remove local after adding user-scoped
- When writing feedback/prose for external audiences (management, trainers), pull real metrics from git history and GitHub PRs — don't use generic placeholder claims
- Scope content to `github.com-<CONTEXT>` projects only when generating work-related evidence — user explicitly requested filtering out personal repos

## Preferences

- MCP servers should be user-scoped (global) by default, not project-local, unless explicitly told otherwise
- When listing MCP servers or skills, always show scope/context — not just names
- Management-facing feedback should be persuasive with concrete numbers (commit counts, PR stats, lines changed, date ranges)
- Grammar corrections: just give the corrected version — no explanation needed unless asked
- Quiz answers: give the answer + one-line rationale per question
- Caveman mode (full) is the default communication style — terse, fragments OK, no filler
- No AI attribution anywhere — commits, PRs, code, feedback forms

## Do Differently

- When user asks to add an MCP server, ask about scope upfront or default to user scope
- When user asks "when does X activate" about a skill/tool, proactively explain activation behavior (automatic vs manual, trigger conditions)
- When generating productivity evidence, always run git/gh commands against real repos first — never fabricate or estimate numbers
- When user provides a sentence to correct, give only the corrected version unless they ask for explanation
