# loadout Statusline Redesign Implementation Plan
> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (- [ ]) syntax for tracking.

**Goal:** Reskin the loadout static site into a terminal-*inspired* "Statusline" developer UI (terminal DNA in typography + wayfinding, never fake-shell chrome) and surface the community the data model already supports — a build-time Contributors index and two leaderboards (Contributors by setup count, Trending by live GoatCounter views) — with no backend, no new dependencies, and the `renderMarkdown()` XSS boundary untouched.

**Architecture:** Static Astro SSG. Three shared presentational components (`Breadcrumb`, `CategoryDot`, `RankedRow`) are the reuse spine — the single `RankedRow` primitive renders both leaderboards, the contributors roster, and the profile manifest so the pages read as one system. Build-time data lives in `content.js` (per-contributor `counts`, `getContributorLeaderboard()`, deterministic `getTrendingCandidates()`, `TREND_MAX`). One progressive-enhancement browser module (`trending.js`) reuses `social.js` path helpers to live-re-sort the Trending board once and degrades silently when GoatCounter is blocked. `public/styles.css` is the single source of the CSS token system and every shared class.

**Tech Stack:** Astro `^7.2.0`, hand-written CSS with custom-property tokens (dark + light via `prefers-color-scheme`), minimal vanilla JS as ES modules, Node 22, `node:test` + `node:assert/strict` unit tests (`npm test` = `node --test 'test/**/*.test.mjs'`), GoatCounter analytics. Zero new dependencies (system font stacks only).

## Global Constraints

Verbatim locked rules every task must honor:

- **No backend, no live in-site submission** — contribution stays PR-based.
- **No new framework; no CSS/JS libraries.** Hand CSS + a little vanilla JS. Zero new dependencies (system font stacks only; self-hosted mono webfont is explicitly out of scope now). Node 22.
- **No fake terminal:** no `user@host$` prompt, no simulated stdout/typing, no window traffic-lights, no CRT/scanlines, no glyphs sprinkled through prose.
- **Do not touch the XSS boundary:** `renderMarkdown()` remains the single sanitization choke point — untouched. It stays the sole entry point for markdown→HTML.
- **Single amber accent** — `#e6b450` dark, `#a65e00` burnt-ember for light-mode AA. Accent is spent ONLY on: the caret, focus ring, active nav segment, meter-bar fill, top-3 rank left-rule. Never on body text or as a background wash → contrast stays AA everywhere.
- **Split typography:** Mono (`ui-monospace, SFMono-Regular, "SF Mono", Menlo, Consolas, monospace`) for wordmark, nav, headings, category labels, counts, code, breadcrumb. Sans (`system-ui, -apple-system, "Segoe UI", Roboto, sans-serif`) for "Why I use it", bios, any multi-sentence prose. Prose measure ~66ch. Hierarchy from size/weight/case/color, never from more families.
- **`font-variant-numeric: tabular-nums` on every count and rank** so columns align.
- **Category identity = colored dot + text label**, keyed to the real dirs `config / hooks / mcp / plugins / skills`, neutral fallback for unknown. Color is never the sole carrier of meaning — the dot is always paired with the label.
- **Light "paper" mode** darkens accent + category hues to hold 4.5:1.
- **Accessibility:** AA contrast dark + light; meter bars carry an `aria-label` with the count; category conveyed by dot AND label (never color alone); `:focus-visible` amber ring; caret blink OFF under `prefers-reduced-motion`; everything keyboard-reachable.
- **Command palette:** `/` and ⌘K ONLY focus the existing search input `#q` — no new nav model, no new search UI.
- **Trending JS never throws.** Full live re-sort that degrades to the stable server order with counts hidden if GoatCounter is blocked/lagging/offline. Cap candidates at `TREND_MAX = 40`. Reuse `gcPath` + `gcCounterUrl` from `social.js` — do not duplicate path logic. Sort descending once, reorder the DOM once (no per-row jitter).
- **Build:** all pages build (16 routes today → +`/contributors` +`/leaderboard` = 18). `npm test` = `node --test test/**/*.test.mjs` stays green (existing suite + new `rankByCount` test).

## File Structure

### Files to CREATE

- `site/src/components/Breadcrumb.astro` — command-path breadcrumb kicker; renders the `loadout ▸ …` linked segment trail from a `segments` prop.
- `site/src/components/CategoryDot.astro` — colored dot + text label for a category key (`config/hooks/mcp/plugins/skills`, neutral fallback); color driven by `data-cat` in CSS.
- `site/src/components/RankedRow.astro` — the single row primitive (`rank · monogram/category · name/@handle · sub · tabular count · meter · leader dots`); prop-toggled cells; the trending-mode data-attrs live here. Reused by both leaderboards, contributors roster, and profile manifest.
- `site/src/pages/contributors.astro` — NEW build-time roster page; two stat tiles + one `RankedRow` per contributor with an inline count strip. Zero JS.
- `site/src/pages/leaderboard.astro` — NEW page with two boards: Contributors (build-time, `getContributorLeaderboard()`) and Trending (server-renders `getTrendingCandidates()` in stable order with skeleton counts + `data-trend` container, loads `trending.js`).
- `site/public/trending.js` — NEW browser module (≤~45 lines) + exported pure `rankByCount` + `TREND_MAX`; reuses `gcPath`/`gcCounterUrl`/`parseCode` from `social.js`; fills/sorts/renumbers the `[data-trend]` rows once, degrades silently.
- `site/test/trending.test.mjs` — NEW node:test suite for `rankByCount` (tie stability, desc sort, empty input).

### Files to MODIFY

- `site/public/styles.css` — rewrite to the Statusline token system (rename `--fg→--text`, `--card→--surface`; add `--sans`, amber `--accent`, `--cat-*`), plus classes for breadcrumb, ranked row, meter, leader dots, category dot, stat tiles, caret, `:focus-visible` amber ring, `prefers-reduced-motion` caret-off, tabular-nums. Single source of all tokens/classes.
- `site/src/layouts/Base.astro` — extend top nav to `loadout · browse · contributors · leaderboard · compare`, mark active segment via `Astro.url.pathname` (amber `aria-current="page"`), add the one wordmark block caret. Keeps the existing global `social.js` script + GoatCounter tag.
- `site/src/lib/content.js` — add per-contributor `counts` to `getContributors()`, add `getContributorLeaderboard()`, `getTrendingCandidates()`, and `TREND_MAX`. Do NOT touch `renderMarkdown`/`safeLinkUrl` (XSS boundary).
- `site/src/pages/index.astro` — restyle browse: add `Breadcrumb`, category legend (CategoryDot), restyle cards with mono kicker + CategoryDot + tabular counts; add the `/` + ⌘K → `#q` focus handler. Keep the existing DOM-filter search behavior and `#q`.
- `site/src/pages/@[handle].astro` — restyle profile: `Breadcrumb`, keep `SocialBar`, render items as `RankedRow` manifest rows (category + name).
- `site/src/pages/@[handle]/[cat]/[item].astro` — restyle item: `Breadcrumb`, `CategoryDot`, "Why I use it"/"Payload" in sans prose via existing `renderMarkdown` (untouched), keep `SocialBar`.
- `site/src/pages/compare.astro` — restyle: `Breadcrumb`, rows in the shared rhythm, mono code block for the combined install output. Keep existing checkbox/remix behavior.

### Files REUSED unchanged (do not edit)

- `site/src/components/SocialBar.astro` — reused as-is on profile/item.
- `site/public/social.js` — reused; `trending.js` imports `gcPath`, `gcCounterUrl`, `parseCode` from it (no path-logic duplication).
- `site/src/pages/search-index.json.js` + `buildSearchIndex()` — unchanged; the browse search index stays.

## Shared interfaces (authoritative — copy names/values VERBATIM)

Task authors cannot see each other; these contracts are the only cross-task API.

### CSS custom-property tokens (`site/public/styles.css`, `:root`)
Names are the ONLY token API. Old `--fg`/`--card` are renamed — do not reference them.

DARK (`:root`):
```
--bg:#0d0f14; --surface:#161a22; --text:#e6e6e6; --muted:#8a8f98; --line:#262b36; --chip:#232833;
--accent:#e6b450;
--mono: ui-monospace, SFMono-Regular, "SF Mono", Menlo, Consolas, monospace;
--sans: system-ui, -apple-system, "Segoe UI", Roboto, sans-serif;
--cat-config:#6cb6ff; --cat-hooks:#56d364; --cat-mcp:#d2a8ff; --cat-plugins:#f778ba; --cat-skills:#39c5cf; --cat-unknown:#8a8f98;
```
LIGHT (`@media (prefers-color-scheme: light)`):
```
--bg:#f7f8fa; --surface:#ffffff; --text:#1a1d24; --muted:#5b616e; --line:#e2e5ec; --chip:#eceef3;
--accent:#a65e00;
--cat-config:#0969da; --cat-hooks:#1a7f37; --cat-mcp:#8250df; --cat-plugins:#bf3989; --cat-skills:#0e7490; --cat-unknown:#5b616e;
```
`--mono`/`--sans` are mode-independent. `body{font-family:var(--sans)}`. CategoryDot color resolves via `[data-cat="config"] .dot{background:var(--cat-config)}` … `[data-cat="skills"]`, default `.dot{background:var(--cat-unknown)}`.

### Category → color-key map (authoritative keys)
`config, hooks, mcp, plugins, skills` → `--cat-config/--cat-hooks/--cat-mcp/--cat-plugins/--cat-skills`; any other key → `--cat-unknown`. (Note: catalog dirs use plural `plugins`; use `plugins` as the key. Category display label = the key string.)

### Breadcrumb.astro
```
Props: { segments: { label: string, href?: string | null }[] }
```
Always prepends a root `loadout` link to `${BASE_URL_no_trailing_slash}/`. Renders `<nav class="crumb" aria-label="Breadcrumb">`; segments joined by `<span class="sep" aria-hidden="true">▸</span>`; a segment with `href` → `<a>`, without → `<span aria-current="page">`. Callers pass hrefs ALREADY base-prefixed. Usage per page: browse `[{label:'browse'}]`; contributors `[{label:'contributors'}]`; leaderboard `[{label:'leaderboard'}]`; compare `[{label:'compare'}]`; profile `[{label:'@'+handle}]`; item `[{label:'@'+handle, href: base+'/@'+handle}, {label: cat+'/'+name}]`.

### CategoryDot.astro
```
Props: { category: string, label?: string }
```
Renders `<span class="catdot" data-cat={category}><span class="dot" aria-hidden="true"></span>{label ?? category}</span>`. Dot color comes from CSS via `data-cat`; unknown keys fall back to `--cat-unknown`.

### RankedRow.astro (root element is `<li class="rrow">`; place inside `<ol class="ranked">`)
```
Props (all optional unless noted):
  rank?:       number | null   // left tabular rank cell; omit cell if null
  href?:       string | null   // if set, name is a link to this (already base-prefixed) URL
  monogram?:   string | null   // initials block (contributors); omit if null
  category?:   string | null   // renders <CategoryDot category={category}/> as identity marker; omit if null
  name:        string          // REQUIRED — primary mono label
  handle?:     string | null   // renders "@{handle}" muted mono after name; omit if null
  sub?:        string | null   // one-line sans sub-text (e.g. bio); omit if null
  count?:      number | null   // right-aligned tabular count; omit cell if null (unless trend)
  countLabel?: string | null   // unit for meter aria-label (e.g. "setups","views")
  meter?:      number | null   // 0..1 fraction -> thin meter fill width; meter carries aria-label "{count} {countLabel}"; omit if null
  top?:        boolean          // default false; adds amber top-3 left-rule (class "rank-top")
  leaders?:    boolean          // default false; render leader-dot filler (wide screens, CSS)
  trend?:      boolean          // default false; trending mode (emits the data-attrs below)
  path?:       string | null    // REQUIRED when trend=true; base-prefixed item URL for data-path
```
Structure: `<li class="rrow" class:list={{'rank-top':top}} data-path={trend?path:undefined}>` → rank cell `<span class="rank">` (also `data-trend-rank` when trend), monogram `<span class="mono-mark">` OR `<CategoryDot>`, `<span class="rname">` (wrapped in `<a href={href}>` if href) + `<span class="rhandle">@{handle}</span>`, optional `<span class="rsub">` (sans), optional `<span class="leaders" aria-hidden="true">`, count `<span class="rcount">` (also `data-trend-count` when trend; tabular), meter `<span class="meter" aria-label="{count} {countLabel}"><i></i></span>` (the `<i>` gets `data-trend-meter` when trend), and a default `<slot/>` for extra right-aligned content (contributors count strip). In trend mode the count cell initial text is the skeleton `····` and the meter `<i>` width starts at 0.

### content.js additions (`site/src/lib/content.js`)
```
export const TREND_MAX = 40;

// getContributors() now returns each contributor object ALSO carrying:
//   counts: { total: number, byCategory: Record<string, number> }  // byCategory: only categories with >=1 item
// (all existing fields unchanged: handle, displayName, bio, links, tags, bundles, items, tombstones)

export function getContributorLeaderboard()
//   -> getContributors() sorted by counts.total DESC, tie-break handle ASC (deterministic).
//      Returns the full contributor objects (with counts).

export function getTrendingCandidates()
//   -> item objects (same shape as getItems() element:
//        { handle, category, name, sourceUrl, bundles, body, url })
//      sorted category ASC then name ASC (deterministic; stable pre-JS + CORS-fallback order),
//      capped at TREND_MAX.
```
Item `url` shape is `/@${handle}/${category}/${name}` (no base, no trailing slash) — unchanged.

### trending.js (`site/public/trending.js`)
```
import { gcPath, gcCounterUrl, parseCode } from './social.js';
export const TREND_MAX = 40;                 // must equal content.js TREND_MAX (DOM-collection cap)
export function rankByCount(entries)
//   entries: { path: string, count: number }[]   (coerce missing/NaN count -> 0)
//   -> NEW array sorted by count DESC, STABLE on ties (input order preserved; rely on Array.sort stability),
//      each element extended with rank (1..n): { path, count, rank }[]
//   rankByCount([]) === []
```
DOM wiring (untested, thin): resolve code via `parseCode(document.querySelector('[data-goatcounter]')?.getAttribute('data-goatcounter'))`; scope to the single `[data-trend]` container; collect rows via `[data-trend] [data-path]` (cap slice `TREND_MAX`); `fetch(gcCounterUrl(code, gcPath(path)))` per row concurrently, tolerate any per-row failure; if ≥1 succeeds → `rankByCount`, reorder rows once (append in new order into `[data-trend]`), set `[data-trend-rank]` textContent, `[data-trend-count]` textContent = count, `[data-trend-meter].style.width = pct%`; if EVERY fetch fails → leave order, hide every `[data-trend-count]` and its `.meter`. Never throws.

### Trending DOM data-attributes (cross-task contract; leaderboard.astro emits, trending.js consumes)
- `[data-trend]` — the `<ol class="ranked" data-trend>` wrapping trending rows (scope + reorder root). Distinct from social.js which reads `[data-count]` — trending MUST NOT use `data-count`.
- `data-path` — on each row `<li>`, value = base-prefixed item URL `${base}${item.url}` (e.g. `/loadout/@iamakbarsha1/skills/whetstone`).
- `data-trend-rank` — element whose textContent is the (re)numbered rank.
- `data-trend-count` — element whose textContent is the skeleton `····` then the filled count.
- `data-trend-meter` — the meter fill `<i>` whose `style.width` is set to a percent.

### Search input id (for `/` + ⌘K)
The existing browse search is `<input id="q" class="search" …>`. Task 7 wraps it in `<div class="search-wrap">` with a sibling `<span class="search-caret" aria-hidden="true">` placed **immediately after** the input — the signature-motif #2 empty-search block caret. Task 1's CSS shows it only while the field is empty via `.search:placeholder-shown + .search-caret` and blinks it with `@keyframes caret-blink` (off under `prefers-reduced-motion`); the input's vertical margin moves to `.search-wrap`. The `/` + ⌘K handler focuses `document.getElementById('q')` (guard for existence; ignore `/` when focus is already in an input/textarea/select; ⌘K/Ctrl-K always focuses). No new search *input* or search UI is created (the caret is a decorative sibling, not a form field).

## Assembly notes (reconciliations applied during merge)

These are the only deviations from the raw task blocks; they resolve genuine cross-task inconsistencies so each task is self-consistent and executable:

1. **Stat-tile class names.** The contributors page (Task 4) markup + its Playwright asserts consume `.stats / .stat / .stat-num / .stat-label`. Task 1's CSS block has been aligned to emit exactly those class names (previously `.tiles / .tile / .num / .lbl`), and `.stat-num` / `.stat-label` are `display:block` so the `<span>`s stack. Task 1 is the single CSS source, so this keeps the one producer matching the one consumer.
2. **Existing test suite.** Two test files exist today: `sanitize.test.mjs` and `social.test.mjs`. Regression checks that say "existing suite stays green" mean both run under `npm test`.
3. **`trendingDefaultOrder` paraphrase.** The area scope's `trendingDefaultOrder(items)` is a paraphrase of the locked `getTrendingCandidates()`; implement the contract name `getTrendingCandidates()`.
4. **Fixture facts (verified).** One contributor `iamakbarsha1` with config 6, hooks 3, mcp 1, plugins 2, skills 1 = **13 items**. So `counts.total === 13`, the leaderboard is single-row, and there are 13 trending candidates (< `TREND_MAX = 40`). Playwright/grep assertions that hard-code `13` / `iamakbarsha1` rely on this fixture.

## Tasks — execution order

Execute strictly in this order; later tasks depend on the primitives built earlier. Full step-by-step task bodies live in the part files below (split to stay under the ~500-line-per-file limit). Each part is self-contained and cross-references the next.

**[→ PART1](./2026-08-11-loadout-terminal-redesign-PART1.md) — primitives**
- Task 1 — Statusline CSS token system + Base shell (nav segments, active-amber, wordmark caret, focus ring, reduced-motion)
- Task 2 — content.js data: per-contributor counts, `getContributorLeaderboard`, `getTrendingCandidates`, `TREND_MAX`
- Task 3 — Shared components: Breadcrumb, CategoryDot, RankedRow (incl. trending data-attrs + slot)

**[→ PART2](./2026-08-11-loadout-terminal-redesign-PART2.md) — new pages + trending JS**
- Task 4 — Contributors roster page: two stat tiles + RankedRow per contributor with count strip (zero JS)
- Task 5 — Leaderboard page: Contributors board + Trending board (stable server order, skeleton counts, `data-trend`, loads trending.js)
- Task 6 — trending.js live re-sort module + rankByCount unit test (reuses social.js path helpers, degrades silently)

**[→ PART3](./2026-08-11-loadout-terminal-redesign-PART3.md) — restyles**
- Task 7 — Browse restyle: breadcrumb, category legend, restyled cards, `/` + ⌘K focus of `#q` (keep existing filter search)
- Task 8 — Detail restyle: profile manifest rows, item sans prose + CategoryDot, compare mono block (all with Breadcrumb; renderMarkdown untouched)

**Commit rule (all tasks):** No AI co-author trailer — per this repo's attribution rule, commits carry the user identity only. Branch: `phase-8-terminal-redesign` (the checked-out work branch; commit steps only `git add`/`git commit`, no checkout — do not switch branches).
