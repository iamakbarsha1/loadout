# Phase 7 — Social / Counts (design)

**Date:** 2026-08-10
**Branch:** `phase-7` (off `phase-6`; site lives only there until PR #3 merges)
**Goal:** Add view counts, install-event tracking, and share affordances to the
Astro site. Static-only, no backend, no new dependencies.

## Decisions (locked with user)

- **Counts:** view counts displayed live; install tracked as a GoatCounter
  event, display-optional.
- **Placement:** item detail pages, profile pages, compare page.
- **Share targets:** copy-link + native Web Share only (no X/Bluesky).
- **Install action:** items have no install command — the real install action
  is *copying the item's setup content* (the markdown body). Copy fires the
  install event.

## Architecture

One shared client module + one Astro component. Everything is progressive
enhancement over `data-*` attributes and degrades to nothing when
GoatCounter, the Clipboard API, or Web Share is unavailable.

### CODE source of truth (DRY)

`Base.astro` already holds the GoatCounter site code once, in the
`data-goatcounter` attribute of the count.js `<script>` tag (from Phase 6).
`social.js` parses CODE out of that same attribute. No second copy of the
code; swapping the placeholder later updates both count.js and the counter
display.

### `site/public/social.js`

Plain JS (no build step), copied by Astro to `dist/` and served at
`/loadout/social.js`. Loaded once from `Base.astro` with `defer`.

Exposes two pure helpers (unit-tested) plus DOM wiring:

- `parseCode(attr)` — extract `CODE` from a
  `https://CODE.goatcounter.com/count` string; returns `null` for the literal
  placeholder `CODE` or an unparseable value.
- `gcCounterUrl(code, path)` — build
  `https://<code>.goatcounter.com/counter/<encoded path>.json`.

DOM behaviors:

- `[data-count]` → if CODE resolves, fetch the counter JSON for
  `location.pathname`, write `count` into the element, reveal it. Any failure
  (placeholder CODE, network, CORS, non-OK) leaves it hidden. No layout shift
  when absent.
- `[data-share]` → on click: `navigator.share({ title, url })` when available,
  else copy `location.href` via `navigator.clipboard.writeText` and flip the
  button label to "copied" briefly. `title` from `data-share` value, `url` =
  current page.
- `[data-copy-setup]` → on click: copy raw text from the adjacent hidden
  `<textarea data-setup>`, then
  `window.goatcounter?.count?.({ path: 'install:' + location.pathname, event: true })`,
  and flip label to "copied". `window.goatcounter.count` exists as soon as the
  count.js loader runs (loader host `gc.zgo.at` is always reachable); it
  no-ops against the placeholder CODE host, so events are wired now and go live
  when CODE is registered.

### `site/src/components/SocialBar.astro`

Props: `shareTitle: string`, `copyText?: string`.

Renders a small inline row:

- View-count chip: `<span class="count" data-count hidden>` (revealed by JS).
- Share button: `<button data-share={shareTitle}>Share</button>`.
- When `copyText` is provided: `<button data-copy-setup>Copy setup</button>`
  plus `<textarea data-setup hidden>{copyText}</textarea>` holding the raw body.

Consumers:

- **Item page** (`@[handle]/[cat]/[item].astro`) — `SocialBar` with
  `shareTitle={item.name}` and `copyText={item.body}`. Only on the live-item
  branch, not on tombstones.
- **Profile page** (`@[handle].astro`) — `SocialBar` with the profile display
  name as `shareTitle`, no `copyText`.
- **Compare page** (`compare.astro`) — `SocialBar` with a fixed
  `shareTitle="loadout comparison"`, no `copyText`. Shares the current page
  URL as-is.

## View-count display: assumption + ceiling

The JSON counter endpoint must send `Access-Control-Allow-Origin` for a
cross-origin `fetch` to succeed. This is GoatCounter's documented embed use
case, but it is **unverifiable until CODE is registered** (live probes during
design hit non-existent instances). The design degrades safely if CORS is
blocked (chip stays hidden).

`ponytail:` CORS assumption — if the deploy-time check shows the JSON endpoint
blocks cross-origin fetch, the one-line pivot is to render the count as
`<img src="https://<code>.goatcounter.com/counter/<path>.svg">` instead of a
`fetch`-filled span; image loads are never CORS-gated. Documented here so the
fallback is a known, bounded change rather than a redesign.

## Testing

`site/test/social.test.js` run via `node --test test/social.test.js` (explicit
file, not a bare directory — version-robust across Node versions). Asserts:

- `parseCode` returns the code for a real URL, `null` for the `CODE`
  placeholder and for garbage.
- `gcCounterUrl` builds the expected URL and percent-encodes the path.

DOM/clipboard/share glue is not unit-tested (jsdom-free by choice); it is
exercised by the real build producing the enhanced markup.

## Verification

- `npm run build` succeeds; item/profile/compare pages contain the SocialBar
  markup and reference `/loadout/social.js`.
- `node --test test/social.test.js` passes.
- Existing `renderMarkdown` XSS test still passes.

## Out of scope (skipped)

- X / Bluesky share intents (user chose copy + native only).
- Install-count *display* (event is wired; display is optional per decision).
- Encoding the compare selection into the shared URL (shares the page as-is).
- Any server, database, or new npm dependency.
