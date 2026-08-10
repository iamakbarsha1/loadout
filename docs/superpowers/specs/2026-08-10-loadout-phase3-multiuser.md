# loadout — Phase 3 spec: multi-user foundation

**Date:** 2026-08-10
**Status:** Approved. Target of the Phase 3 implementation plan.
**Parent:** `2026-08-10-loadout-platform-design.md`

## Goal

Restructure loadout so multiple contributors coexist with **namespaced identity** that makes cross-contributor id collisions and wrong-item uninstall impossible. Migrate the existing author into the new layout. Pure git + installer change — **no site, no CLI, no CI changes** in this phase.

## Non-goals (Phase 3)

- `loadout submit` CLI (Phase 4). The scrubber's community mode + attribution-preservation (Phase 4).
- CI annotation gate (Phase 5). The Astro site (Phase 6). Counts/compare/remix (Phase 7).
- Cross-contributor remix mechanics.

## Layout change

Everything a contributor owns lives under one dir:

```
contributors/<handle>/
  profile.json
  bundles/<name>.json
  catalog/
    skills/<id>/item.md
    plugins/<id>/item.md
    mcp/<id>/{item.md, mcp.json}
    hooks/<id>/{item.md, snippet.json, <script>}
    config/<id>/{item.md, snippet.md}
```

Migration: `git mv catalog contributors/iamakbarsha1/catalog`, `git mv bundles contributors/iamakbarsha1/bundles`, add `contributors/iamakbarsha1/profile.json`. Top-level `catalog/` and `bundles/` cease to exist. `sources.json`, `scripts/`, `test/`, `README.md`, `docs/` stay at repo root.

## `profile.json` schema

```json
{
  "handle": "iamakbarsha1",
  "displayName": "akbarsha",
  "bio": "One-line who/what.",
  "links": [{ "label": "GitHub", "url": "https://github.com/iamakbarsha1" }],
  "tags": ["lazy-mode", "gsd", "verification"]
}
```

Required: `handle` (MUST equal the parent dir name), `displayName`, `bio`, `links` (array), `tags` (array). Avatar is derived from the GitHub handle at site-build time — never stored.

## Namespaced identity (the load-bearing change)

- Canonical item id = `<handle>/<category>/<id>`.
- **Within a contributor's own bundle**, items are still referenced by local `<id>` (resolved under `contributors/<handle>/catalog/<category>/<id>/`). Cross-contributor references are out of scope until remix (Phase 7).
- Bundle addressing is `<handle>/<bundle>`.

## Installer contract (handle-aware `install.sh`)

Addressing (the `<bundle>` argument becomes `<handle>/<bundle>`):

```
install.sh <handle>/<bundle>            # dry-run (default)
install.sh <handle>/<bundle> --apply    # write
install.sh --remove <handle>/<bundle>   # uninstall
```

Resolution:
- `BFILE = contributors/<handle>/bundles/<bundle>.json`
- catalog base = `contributors/<handle>/catalog`
- `HOOKDIR = $CLAUDE_HOME/hooks/loadout/<handle>` (per-handle → no cross-contributor script-name collision)

Markers (now carry the handle):
- CLAUDE.md sentinel: `<!-- >>> loadout:<handle>:<bundle>:<id> >>> -->` … `<<< loadout:<handle>:<bundle>:<id> <<< -->`
- settings.json hook-group tag: `"_loadout": "<handle>:<bundle>"`
- `--remove` filters hook groups by `._loadout == "<handle>:<bundle>"` — so it can never strip another contributor's identically-named hook.

All existing Phase-1/2 installer guarantees are preserved: dry-run default, timestamped backup before every mutation, idempotent `--apply`, byte-exact `--remove`, `jq` hard-dependency, `CLAUDE_HOME` override.

Validation: reject a `<handle>/<bundle>` arg that doesn't split into exactly two non-empty parts, or whose `BFILE` is missing.

## Tests to update (all under `test/`, must stay green)

- **test-config.sh:** bundles now globbed at `contributors/*/bundles/*.json`; `sources.json` unchanged. Add: every `contributors/<h>/profile.json` is valid JSON with required keys and `handle == dirname`.
- **test-catalog.sh:** items globbed at `contributors/*/catalog/**`; hook snippet checks unchanged in shape.
- **test-install.sh:** use `iamakbarsha1/guardrails`; assert the per-handle marker `_loadout=="iamakbarsha1:guardrails"`, hook script at `hooks/loadout/iamakbarsha1/block-dangerous-git.sh`, sentinel `loadout:iamakbarsha1:guardrails:stop-slop`, dry-run writes nothing, idempotent apply, byte-exact remove. Add a **second fake contributor** with an identically-named hook and assert removing one bundle does NOT touch the other's hook group (the collision the namespacing fixes).

## Migration of existing content

`contributors/iamakbarsha1/` receives the current 6 Phase-1 items + 7 Phase-2 promoted items + `lazy-mode.json` + `guardrails.json` + a new `profile.json`. Bundle files unchanged internally (local id refs still resolve). README updated for the new addressing (`scripts/install.sh iamakbarsha1/guardrails`).

## Acceptance

`bash test/run.sh` → `ALL TESTS PASSED`; a real dry-run `scripts/install.sh iamakbarsha1/lazy-mode` prints the plugin commands and writes nothing; the new collision test proves per-handle uninstall isolation.
