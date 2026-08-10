# Phase 6 — Astro static site (GitHub Pages)

**Date:** 2026-08-10
**Branch:** phase-6
**Status:** Approved design

## Goal

Render the `contributors/` catalog as a static site on GitHub Pages: profile
pages, a browse/search index with tag filtering, per-item detail pages with
**sanitized** markdown, a compare/remix view, and stable-URL tombstones for
removed items. Deploy via a Pages workflow. **No SSR, no runtime** — static
output only; the only client JS is two small hydrated islands.

Aligns with the locked platform decision (`2026-08-10-loadout-platform-design.md`
row "Site"): Astro → GitHub Pages + GoatCounter, islands only for search and
compare/remix, sanitize community markdown (stored-XSS), stable ids + tombstones.

## Non-goals

- No SSR/ISR/edge/serverless, no adapter.
- No search library (Pagefind/Fuse) — corpus is ~14 items / 1 contributor.
- No CSS framework (Tailwind), no React.
- No content collections — files live outside `src/`; we read them directly so
  we own the sanitization step.

## Data shape (input, already in repo)

```
contributors/<handle>/
  profile.json            # { handle, displayName, bio, links[{label,url}], tags[] }
  bundles/*.json          # { name, description, plugins[], hooks[], config[] }
  catalog/<cat>/<item>/item.md
                          # frontmatter: name, category, source-url, bundles[]
                          # body: markdown prose  ← the stored-XSS surface
  tombstones.json         # OPTIONAL [{ id: "<cat>/<name>", reason, replacedBy }]
```

Categories seen: `config`, `plugins`, `mcp`, `hooks`, `skills`.

## Architecture

- Astro project in **`site/`** (keeps npm/node out of the Python-tooling root).
- `astro.config.mjs`: `site: 'https://iamakbarsha1.github.io'`, `base: '/loadout'`,
  static output (default).
- Build reads `../contributors` via `fs` in `getStaticPaths`. Repo checkout at
  build time gives the files; no fetch, no runtime.
- New deps: `astro`, `gray-matter`, `markdown-it`. Nothing else.

### Units

| Unit | Path | Purpose | Depends on |
|---|---|---|---|
| Content loader | `src/lib/content.js` | glob + parse contributors, expose `getContributors()`, `getItems()`, `getBundles()`, `getTombstones()`, `renderMarkdown()`; emit `search-index.json` | fs, gray-matter, markdown-it |
| Base layout | `src/layouts/Base.astro` | HTML shell, CSS custom props (dark+light), GoatCounter snippet | — |
| Index page | `src/pages/index.astro` | browse all items + `SearchFilter` island | content loader |
| Profile page | `src/pages/@[handle].astro` | bio, links, tags, bundles + catalog for one handle | content loader |
| Item page | `src/pages/@[handle]/[cat]/[item].astro` | sanitized markdown body + frontmatter meta; tombstone variant for removed ids | content loader |
| Compare page | `src/pages/compare.astro` | `CompareRemix` island | content loader |
| SearchFilter | `src/components/SearchFilter.jsx`/`.astro` island | substring match + tag toggle over `search-index.json` | search-index.json |
| CompareRemix | `src/components/CompareRemix` island | select items → combined install-command block | search-index.json |

(Islands may be Astro components with `<script>` or a tiny framework-less JS
file — no React. Whichever is simplest in Astro 5; vanilla `<script>` preferred.)

## Sanitization — the security boundary

All community markdown flows through **one** function, `renderMarkdown()`:

- `markdown-it({ html: false })` → raw `<script>`/HTML in prose is **escaped to
  text**, never parsed as HTML. This is the stored-XSS close.
- markdown-it's default `validateLink` blocks `javascript:`, `vbscript:`, and
  `data:` hrefs (allows http/https/mailto and safe image data) — link injection
  covered without extra code.
- `profile.json` `links[].url`: whitelist `http`/`https` scheme only before
  rendering as an anchor; drop others.
- Plain-text fields (`displayName`, `bio`, frontmatter `name`, tags): rendered
  through Astro templates, which auto-escape. Never `set:html` on these.

Rule: **`set:html` is only ever fed the output of `renderMarkdown()`** — nowhere
else. Everything else uses `{expr}` interpolation (auto-escaped).

## Routes

| Route | Content |
|---|---|
| `/` | Browse all items, search box, tag chips (SearchFilter island) |
| `/@<handle>` | Profile: bio, links, tags, bundles + catalog |
| `/@<handle>/<cat>/<item>` | Item detail — sanitized markdown body |
| `/@<handle>/<cat>/<item>` (removed) | Tombstone page from `tombstones.json` |
| `/compare` | Compare/remix island |

## Tombstones

- Optional `contributors/<handle>/tombstones.json`: `[{ id, reason, replacedBy }]`
  where `id` is `"<cat>/<name>"`.
- Build merges tombstone ids into `getStaticPaths` for item routes and renders a
  "moved/removed" page (with `replacedBy` link if set) instead of a 404 at the
  stable URL.
- Empty now — mechanism only; no tombstones authored this phase.

## Deploy

`.github/workflows/pages.yml` (separate from `gate.yml`):

- Trigger: `push` to `main` (+ `workflow_dispatch`).
- Job: checkout → setup-node → `npm ci && npm run build` in `site/` →
  `actions/upload-pages-artifact` (path `site/dist`) → `actions/deploy-pages`.
- Permissions: `pages: write`, `id-token: write`, `contents: read`.
- Concurrency group `pages` (cancel-in-progress false).

Repo setting (manual, out of code): Pages source = GitHub Actions.

## Visual

Rich/polished, plain CSS (no Tailwind): hero, catalog cards with hover, tag
chips, dark+light via CSS custom properties. GoatCounter analytics snippet in
`Base.astro`. Monospace accents fit the Claude Code trust-brand.

## Testing

- `site/test/sanitize.test.mjs` — node built-in `--test`, no framework. Feeds a
  malicious `item.md` (`<script>alert(1)</script>`, `[x](javascript:alert(1))`)
  through `renderMarkdown()`; asserts the script tag is escaped (`&lt;script`)
  and the `javascript:` href is dropped/not present. This is the check that
  fails if the sanitization boundary regresses.
- `astro build` green in the Pages workflow = the integration check (missing
  files, bad frontmatter, broken routes all fail the build).
- Wire `npm test` in `site/package.json` to run the node test; optionally add it
  to CI later.

## Risks / ceilings

- `getStaticPaths` reading `../contributors` assumes the site builds from a full
  repo checkout (true for the Pages workflow). Ceiling: vanilla-JS search is
  O(n) client-side — fine to a few hundred items; swap to Pagefind past that.
- Tombstone registry is hand-authored JSON; no automated diff detection. Fine at
  current scale.
