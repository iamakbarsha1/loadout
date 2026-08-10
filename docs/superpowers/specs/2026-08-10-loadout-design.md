# loadout — design spec

**Date:** 2026-08-10
**Status:** Approved (brainstorming) — target of Phase 1 implementation
**Working name:** loadout

## Summary

A brand-new public repo that showcases the author's Claude Code setup — skills,
plugins/MCP servers, hooks/tweaks, and config/prompts — so a stranger can browse
it and **install curated pieces as themed bundles** into their own Claude Code.

whetstone (the existing skills collection) stays untouched and becomes one
featured item. This project is a separate repo. A static site is deferred to a
later phase; Phase 1 ships a well-structured repo + installer.

## Goals

- Show what the author runs and, for each item, *why* (the commentary is the value).
- Let visitors install real, runnable pieces — individually or as themed bundles.
- Never leak the author's private config (emails, account handles, tokens, paths).
- Keep the risky surface (mutating a stranger's `settings.json` / `CLAUDE.md`) as
  small and auditable as possible.

## Non-goals (Phase 1)

- Windows installer — bash-only for v1 (macOS/Linux). Documented ceiling.
- The public website — deferred to Phase 3.
- Automated sync/CI publishing — a human manual-review gate is required before publish.

## Decisions (from brainstorming)

| Decision | Choice |
|---|---|
| Relationship to whetstone | Brand-new separate project; whetstone featured |
| Content categories | skills, plugins/MCP, hooks/tweaks, config/prompts |
| Use depth | Full guided setup (installable bundles) |
| Medium | Repo first; site later |
| Content sourcing | Synced from `~/.claude` + scrubbed, fail-closed, manual publish gate |
| Install unit | Themed bundles (mix-and-match) + per-item |
| Install architecture | **A** — marketplace-native for skills/MCP + thin merge script for hooks/config |

## Architecture — Approach A

Reuse Claude Code's native plugin marketplace for everything it already handles
(skills, MCP servers). Own custom code only for the part the platform does not:
merging hook + `CLAUDE.md` snippets into a user's existing config. That merge is
the only dangerous code in the project and is built defensively.

## Repo layout

```
loadout/
  catalog/
    skills/<id>/item.md
    plugins/<id>/item.md
    mcp/<id>/item.md
    hooks/<id>/item.md + snippet.json
    config/<id>/item.md + snippet.md
  bundles/<name>.yaml
  .claude-plugin/marketplace.json     # native install for skills/MCP
  sources.yaml                        # allowlist of ~/.claude files to sync
  scripts/
    sync-scrub.sh                     # pull allowlisted files -> staging/
    scrub.sh                          # redaction, fail-closed
    install.sh                        # bundle installer / uninstaller
  staging/                            # scrubbed output awaiting manual review (gitignored)
  test/
    test-scrub.sh
    test-install.sh
  README.md
```

### Catalog item (`item.md`)

Frontmatter + commentary + scrubbed payload.

```markdown
---
name: ponytail
category: skill            # skill | plugin | mcp | hook | config
source-url: <upstream or self>
install-cmd: "<one-liner, or handled by bundle>"
bundles: [lazy-mode]
---

## Why I use it
<author commentary — the actual value>

## Payload
<scrubbed content, or a pointer to snippet.json / snippet.md>
```

### Bundle (`bundles/<name>.yaml`)

```yaml
name: lazy-mode
description: Laziest-solution-that-works + terse output.
plugins:            # installed via native marketplace
  - ponytail
  - caveman
skills: []          # native skills to enable
hooks:              # snippet ids merged into settings.json
  - ponytail-sessionstart
config:             # snippet ids appended to CLAUDE.md
  - stop-slop
```

Seed bundles: `lazy-mode` (ponytail + caveman), later `observer-stack`
(task-observer + session hooks), `gsd-workflow`.

## Sync + scrub pipeline (safety-critical, fail-closed)

Flow: `~/.claude` → `sync-scrub.sh` → `scrub.sh` → `staging/` → **human review** →
manual `git add` + commit.

Rules:

1. **Allowlist only.** `sources.yaml` explicitly names every file pulled from
   `~/.claude`. A file not listed is never synced. An unlisted file appearing where
   one is expected is a hard error.
2. **Redaction** (`scrub.sh`): replace with placeholders —
   - absolute home paths (`/Users/<user>/...` → `~/...` / `<HOME>`),
   - email addresses,
   - account handles (`iamakbarsha*`, `cardioone`, org names),
   - RTK references and any tool-specific private strings,
   - key/token-shaped patterns (long hex/base64, `sk-`, `ghp_`, etc.).
3. **Fail-closed:** after scrubbing, re-scan output for any known-private pattern.
   If any survives, or an unlisted file appears, **abort and write nothing**
   (leave `staging/` untouched, non-zero exit).
4. **Manual publish gate:** the pipeline writes only to `staging/` (gitignored).
   The author reviews `git diff` and commits by hand. No auto-commit, no auto-push.

## Installer (`scripts/install.sh <bundle>`)

Two parts:

- **Native part:** prints (and optionally runs) the `/plugin marketplace add <repo>`
  and `/plugin install <plugin>` commands for the bundle's plugins/skills. No custom
  file mutation here.
- **Merge part (only risky code):**
  - hooks → merged into `~/.claude/settings.json` via **jq** (structured JSON merge
    into hook arrays), never blind text append. Hard-fail if `jq` is absent.
  - config → appended to `~/.claude/CLAUDE.md`.

Safety mechanics:

- **Sentinel blocks:** every insertion wrapped in
  `# >>> loadout:<bundle> >>>` … `# <<< loadout:<bundle> <<<` markers. Re-running
  replaces the bundle's own block (idempotent, no duplicates) and enables clean
  removal. For JSON, tag merged entries with a `"_loadout": "<bundle>"` marker key.
- **Backup:** timestamped copy of any file before it's touched
  (`settings.json.bak.<ts>`, `CLAUDE.md.bak.<ts>`).
- **Dry-run default:** `install.sh <bundle>` shows the diff and writes nothing;
  applying requires `--apply` (or an explicit confirm prompt).
- **Uninstall:** `install.sh --remove <bundle>` strips the bundle's sentinel blocks
  and JSON-marked entries.

## Testing (one runnable check each — asserts, no framework)

- **`test/test-scrub.sh`:** fixture file stuffed with fake secrets (email, token,
  home path, account handle) → assert every one is redacted in output, AND assert
  fail-closed exits non-zero on a deliberately planted leak the scrubber can't catch.
- **`test/test-install.sh`:** run installer twice against a temp fake `~/.claude`
  (HOME override) → assert (a) result is byte-identical after the second run
  (idempotent), (b) a backup file exists, (c) `--remove` restores the pre-install
  state.

## Phasing

- **Phase 1 (this spec):** repo skeleton + catalog schema + 3–5 seed items +
  one bundle (`lazy-mode`) + `sources.yaml` + scrub pipeline + `install.sh`
  (merge, dry-run, backup, uninstall) + both tests.
- **Phase 2:** fill out the catalog and add more bundles.
- **Phase 3:** static site generated from the catalog (whetstone's static stack).

## Open items to confirm before/at implementation

- Git host/account for the new repo (default: `iamakbarsha1`, matching whetstone).
- Final name (`loadout` working name approved; confirm before first publish).
- Exact `sources.yaml` allowlist (which `~/.claude` files are safe to feature).
