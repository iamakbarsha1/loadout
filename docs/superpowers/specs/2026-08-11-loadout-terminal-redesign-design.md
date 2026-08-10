# loadout — "Statusline" terminal-inspired redesign + community & leaderboards

Date: 2026-08-11
Status: design (awaiting review)
Branch: `phase-8-terminal-redesign`

## Goal

Reskin the loadout site into a terminal-*inspired* (not literal) developer UI and
surface the community that the data model already supports:

1. A cohesive **"Statusline"** visual system — terminal DNA lives in typography
   and wayfinding, never in fake-shell chrome.
2. A **Contributors index** page so the site reads as multi-contributor.
3. **Two leaderboards** — Contributors ranked by setup count (build-time) and
   Trending setups ranked by live view counts (client-side).

## Non-goals

- No backend, no live in-site submission (contribution stays PR-based).
- No new framework; no CSS/JS libraries. Hand CSS + a little vanilla JS.
- No fake terminal: no `user@host$` prompt, no simulated stdout/typing, no window
  traffic-lights, no CRT/scanlines, no glyphs sprinkled through prose.
- Do not touch the XSS boundary: `renderMarkdown()` stays the sole entry point.

## Locked decisions (from brainstorming)

| Fork | Decision |
|------|----------|
| Direction | **Statusline** (editorial, mono chrome + sans prose) |
| Accent | **Single amber** — `#e6b450` dark, `#a65e00` burnt-ember for light-mode AA |
| Prose type | **Split** — mono for chrome/labels/counts/code, system sans for prose |
| Contributors board | **Build-time**, ranked by total setups, zero JS |
| Trending board | **Full live re-sort**, degrades to a stable order (counts hidden) on GoatCounter failure; candidate cap for scale |
| Command palette | **`/` + ⌘K focus** the existing search (no new nav model) |

## Design system — "Statusline"

### Typography (two roles, one job each)
- **Mono** (`ui-monospace, SFMono-Regular, "SF Mono", Menlo, Consolas, monospace`):
  wordmark, nav, headings, category labels, counts, code, breadcrumb.
- **Sans** (`system-ui, -apple-system, Segoe UI, Roboto, sans-serif`): "Why I use
  it", bios, any multi-sentence prose. Measure ~66ch.
- Hierarchy from size / weight / case / color, not from mixing more families.
- `font-variant-numeric: tabular-nums` on every count and rank so columns align.

### Color tokens (CSS custom properties, dark + light)
- `--bg` near-black, `--surface` one step up, `--text` warm off-white, `--muted`.
- `--accent` = amber. **Spent only** on: the caret, focus ring, active nav
  segment, meter-bar fill, top-3 rank left-rule. Never on body text or as a
  background wash → contrast stays AA everywhere.
- Category identity = a small colored **dot + text label**, keyed to the real
  dirs `config / hooks / mcp / plugins / skills`, neutral fallback for unknown.
  Color is never the sole carrier of meaning (dot always paired with the label).
- Light "paper" mode darkens accent + category hues to hold 4.5:1.

### Signature motifs
1. **Command-path breadcrumb** — every page's title kicker IS its URL rendered as
   linked segments: `loadout ▸ @akbarsha ▸ skills/whetstone`. Structure and
   navigation are the same object.
2. **One block caret** — a single CSS-blink caret after the wordmark and inside
   the empty/focused search. Nothing else blinks; nothing pretends to accept a
   typed command. Disabled under `prefers-reduced-motion`.
3. **Leader dots** (`whetstone ········ 42`) on wide screens; **thin htop-style
   meter bars** for counts; **bracket tokens** for labels.

## Shared components (Astro)

- **`Breadcrumb.astro`** — builds linked path segments from the page's URL/props.
- **`RankedRow.astro`** — the one row primitive reused everywhere: `rank · monogram
  · name/@handle · right-aligned tabular count · thin meter · leader dots`. Props
  toggle which cells show. Used by both leaderboards, the contributors roster, and
  the profile "manifest".
- **`CategoryDot.astro`** — dot + label for a category key.
- Reuse existing `SocialBar.astro`, the client search, and `Base.astro` shell.

Keeping one row primitive is what makes leaderboards, contributors, and profiles
read as one system instead of three layouts.

## Pages

### `/` browse (reskin)
Breadcrumb `loadout ▸ browse`; search input with `/` + ⌘K to focus; a category
legend (dots). Keep the existing **card grid** but restyle it with Statusline
tokens (mono kicker + category dot, amber hover/focus, tabular counts) — cards
stay for browsing; `RankedRow` is reserved for leaderboards / contributors /
profile. Uses the existing `search-index.json`.

### `/contributors` (NEW)
Build-time roster. Header shows two mono stat tiles: **total contributors**,
**total setups**. Each contributor is a `RankedRow`: monogram, `displayName`,
`@handle`, one-line bio, and an inline count strip (`skills 4 · hooks 2 · total
7`) computed from their `items`. Zero JS.

### `/leaderboard` (NEW) — two boards on one page
- **Contributors** — build-time, ranked by total setup count. Top-3 get the amber
  left-rule; meter width scaled to the top count. Always works, zero JS.
- **Trending setups** — server-renders items in a **stable default order** with
  skeleton counts, then a small client module (below) fetches per-item GoatCounter
  counts, fills them, **sorts once**, and renumbers. Degrades to the static order
  with counts hidden if GoatCounter is blocked/lagging.

### `/@handle` profile (reskin)
Breadcrumb `loadout ▸ @handle`; bio + safe links; their items as `RankedRow`
manifest rows.

### `/@handle/cat/name` item (reskin)
Breadcrumb `loadout ▸ @handle ▸ cat/name`; category dot; **"Why I use it"** and
**"Payload"** in sans prose (markdown via existing `renderMarkdown`); `SocialBar`.

### `/compare` remix (reskin)
Breadcrumb; checkbox rows in the shared rhythm; the combined install block in a
mono code block. Keep existing behavior.

### Top nav
`loadout · browse · contributors · leaderboard · compare` — active segment amber.

## The only new risky code: Trending JS

A small module (target ≤ ~45 lines) that **reuses `gcPath` + `gcCounterUrl`** from
`social.js` (do not duplicate path logic):

1. Collect trending candidates from the DOM (each row carries `data-path` = the
   item path). Cap at `TREND_MAX = 40`.
2. `fetch` each item's GoatCounter counter JSON concurrently; tolerate any
   failure per row.
3. After all settle: parse counts, **sort descending once**, reorder the DOM a
   single time (no per-row jitter), renumber ranks, fill count text + meter width.
4. If every fetch fails (CORS/offline/lag) → leave the static order, hide the
   count skeletons. Never throws.

Extract the pure `rankByCount(items) -> sorted+ranked` helper and unit-test it
(assert stable order on ties, correct desc sort, empty input). The DOM wiring
stays untested (thin), the ranking logic is the part that can break.

## Build / data additions (`content.js`)

- Add per-contributor counts (by category + total) — derived from `items`, no new
  content files.
- Add `getContributorLeaderboard()` → contributors sorted by total setups desc.
- Trending default order: deterministic (e.g., category then name) so the
  pre-JS render and the CORS-blocked fallback are stable. No dates in the model,
  so no "newest"; a manual pin can come later.

## Accessibility

- AA contrast in dark + light; `tabular-nums` on all counts.
- Meter bars carry `aria-label` with the count; category conveyed by dot **and**
  label (never color alone).
- `:focus-visible` amber ring; caret blink off under `prefers-reduced-motion`.
- Everything keyboard-reachable; `/` and ⌘K only focus the existing search.

## Constraints preserved

- `renderMarkdown()` remains the single sanitization choke point — untouched.
- Zero new dependencies (system font stacks; a self-hosted mono webfont is a
  future lever, explicitly out of scope now).

## Testing / verification

- `npm test`: existing suite + the new `rankByCount` test (+ `gcPath` already in).
- `npm run build`: all pages build (16 today → +`/contributors` +`/leaderboard`).
- Playwright drive on the deployed/preview build: breadcrumb on each page,
  contributors roster + stat tiles, both leaderboards (contributors always
  renders; trending fills or degrades), mobile widths (~375px), light mode toggle,
  `prefers-reduced-motion`.

## Rollout

One branch (`phase-8-terminal-redesign`) → PR to `main`. Deploy pipeline is
already fixed (Node 22 + Pages enabled).
