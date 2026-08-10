# loadout Statusline Redesign — PART1 (primitives: Tasks 1–3)

> Part 1 of 3. **Global Constraints, File Structure, and shared interfaces live in the [index](./2026-08-11-loadout-terminal-redesign.md)** — read them first; they are the authoritative cross-task API. Steps use checkbox (`- [ ]`) syntax. Continue to **[PART2](./2026-08-11-loadout-terminal-redesign-PART2.md)** after Task 3.

---

### Task 1: Statusline CSS token system + Base shell (nav segments, active-amber, wordmark caret, focus ring, reduced-motion)

This task owns `site/public/styles.css` as the **single source of all tokens and classes** for the redesign. It writes the full token set (dark + light), the mono/sans role vars, and every shared class the later tasks only reference in markup (`.crumb`/`.sep`, `.catdot`/`.dot`, `.ranked`/`.rrow`/`.rank`/`.mono-mark`/`.rname`/`.rhandle`/`.rsub`/`.leaders`/`.rcount`/`.meter`, `.stats`/`.stat`/`.board`), plus the caret keyframes (wordmark caret + empty-search `.search-caret`), the bracket-token `.stat-label` treatment (signature motif #3), `:focus-visible` amber ring, `prefers-reduced-motion` caret-off, and `.tnum` tabular-nums util. It also restyles the `Base.astro` top nav to the five segments with amber active state and adds the one wordmark caret. Amber (`--accent`) is spent ONLY on caret, focus ring, active nav segment, meter fill, and the top-3 left-rule — the rewrite deliberately strips accent off links, card hover, tag chips and category kickers.

There is no node unit test for CSS/Astro output, so verification is `npm run build` (must still emit the current 16 routes with no error) plus a Playwright-MCP drive of a `npm run preview` build to read computed styles. Stated plainly: **this task has no `*.test.mjs` — the check is build-runs + Playwright/visual, per the area's verification contract.**

**Files**

- Modify `site/public/styles.css` — full rewrite of the whole file (current lines 1–53). Renames `--fg→--text`, `--card→--surface`; adds `--sans`, amber `--accent`, `--cat-*`; adds all new classes; sweeps every existing `var(--fg)`/`var(--card)` reference to the new names.
- Modify `site/src/layouts/Base.astro` — frontmatter + `<nav class="top">` block (current lines 1–5 and 19–22). Adds the nav-segment array + active detection and the wordmark caret. Leaves the `<head>` GoatCounter tag (lines 13–16), the `<slot/>`, `footer.bot`, and the global `social.js` module script (line 27) untouched.

**Interfaces**

- Consumes: `Astro.props.title`, `import.meta.env.BASE_URL`, `Astro.url.pathname` (all already available in Base.astro).
- Produces (downstream contract — Tasks 3–8 author markup against these, do not redefine them):
  - Tokens on `:root` / `@media (prefers-color-scheme: light)`: `--bg --surface --text --muted --line --chip --accent --mono --sans --cat-config --cat-hooks --cat-mcp --cat-plugins --cat-skills --cat-unknown`.
  - Classes: `.tnum`, `.caret` (+ `@keyframes caret-blink`), `.crumb .sep`, `.catdot .dot` (+ `[data-cat="…"] .dot`), `.ranked .rrow .rank .rank-top .mono-mark .rname .rhandle .rsub .leaders .rcount .meter .meter i`, `.stats .stat .stat-num .stat-label` (bracket-token label — motif #3), `.board`, and the restyled `.search .search-wrap .search-caret .tags .chip .grid .card .cat .prose .remix .social`.
  - Global `:focus-visible { outline:2px solid var(--accent) }`; `nav.top a[aria-current="page"]{ color:var(--accent) }`.

> **Assembly note (reconciliation #1):** the stat-tile classes are `.stats / .stat / .stat-num / .stat-label` (aligned to Task 4's markup + Playwright asserts). `.stat-num` / `.stat-label` are `display:block` so the `<span>`s stack.

**Steps**

- [ ] **Rewrite `site/public/styles.css` in full.** Replace the entire file with the tokens + all classes below (no `var(--fg)`/`var(--card)` may remain):

```css
/* ── Statusline design tokens ─────────────────────────────────────────── */
:root {
  --bg:#0d0f14; --surface:#161a22; --text:#e6e6e6; --muted:#8a8f98; --line:#262b36; --chip:#232833;
  --accent:#e6b450;
  --mono: ui-monospace, SFMono-Regular, "SF Mono", Menlo, Consolas, monospace;
  --sans: system-ui, -apple-system, "Segoe UI", Roboto, sans-serif;
  --cat-config:#6cb6ff; --cat-hooks:#56d364; --cat-mcp:#d2a8ff;
  --cat-plugins:#f778ba; --cat-skills:#39c5cf; --cat-unknown:#8a8f98;
}
@media (prefers-color-scheme: light) {
  :root {
    --bg:#f7f8fa; --surface:#ffffff; --text:#1a1d24; --muted:#5b616e; --line:#e2e5ec; --chip:#eceef3;
    --accent:#a65e00;
    --cat-config:#0969da; --cat-hooks:#1a7f37; --cat-mcp:#8250df;
    --cat-plugins:#bf3989; --cat-skills:#0e7490; --cat-unknown:#5b616e;
  }
}

/* ── Base ─────────────────────────────────────────────────────────────── */
* { box-sizing: border-box; }
body { margin:0; background:var(--bg); color:var(--text); font:16px/1.6 var(--sans); }
main { max-width:960px; margin:0 auto; padding:1.5rem; }
a { color:var(--text); text-decoration:none; }
a:hover { text-decoration:underline; }
h1, h2, h3 { font-family:var(--mono); line-height:1.25; letter-spacing:-.01em; }
.tnum { font-variant-numeric: tabular-nums; }
:focus-visible { outline:2px solid var(--accent); outline-offset:2px; border-radius:3px; }

/* ── Top nav + wordmark caret ─────────────────────────────────────────── */
nav.top { display:flex; flex-wrap:wrap; align-items:baseline; gap:.5rem;
  padding:1rem 1.5rem; border-bottom:1px solid var(--line);
  font-family:var(--mono); font-size:.9rem; max-width:960px; margin:0 auto; }
nav.top a { color:var(--muted); }
nav.top a:hover { color:var(--text); text-decoration:none; }
nav.top a.wordmark { color:var(--text); font-weight:600; }
nav.top a[aria-current="page"] { color:var(--accent); }
nav.top .navsep { color:var(--line); }
.caret { display:inline-block; width:.55ch; height:1.05em; margin-left:.1em;
  background:var(--accent); transform:translateY(.12em);
  animation:caret-blink 1.06s steps(1) infinite; }
@keyframes caret-blink { 50% { opacity:0; } }
@media (prefers-reduced-motion: reduce) { .caret { animation:none; } }

footer.bot { max-width:960px; margin:2rem auto; padding:1.5rem; color:var(--muted);
  border-top:1px solid var(--line); font-size:.85rem; }

/* ── Breadcrumb ───────────────────────────────────────────────────────── */
.crumb { display:flex; flex-wrap:wrap; align-items:center; gap:.4rem;
  font-family:var(--mono); font-size:.8rem; color:var(--muted); margin:0 0 1rem; }
.crumb a { color:var(--muted); }
.crumb a:hover { color:var(--text); text-decoration:none; }
.crumb [aria-current="page"] { color:var(--text); }
.crumb .sep { color:var(--line); }

/* ── Category dot + label ─────────────────────────────────────────────── */
.catdot { display:inline-flex; align-items:center; gap:.45ch;
  font-family:var(--mono); font-size:.75rem; letter-spacing:.02em; color:var(--muted); }
.catdot .dot { width:.55em; height:.55em; border-radius:50%; flex:none; background:var(--cat-unknown); }
[data-cat="config"]  .dot { background:var(--cat-config); }
[data-cat="hooks"]   .dot { background:var(--cat-hooks); }
[data-cat="mcp"]     .dot { background:var(--cat-mcp); }
[data-cat="plugins"] .dot { background:var(--cat-plugins); }
[data-cat="skills"]  .dot { background:var(--cat-skills); }

/* ── Ranked row primitive (leaderboards / contributors / manifest) ────── */
.ranked { list-style:none; margin:0; padding:0; }
.rrow { display:flex; align-items:baseline; gap:.6rem;
  padding:.55rem .75rem; border-bottom:1px solid var(--line);
  border-left:2px solid transparent; font-family:var(--mono); }
.rrow.rank-top { border-left-color:var(--accent); }
.rrow a { color:var(--text); }
.rrow .rank { min-width:2ch; text-align:right; color:var(--muted); font-variant-numeric:tabular-nums; }
.mono-mark { display:inline-flex; align-items:center; justify-content:center;
  width:1.8rem; height:1.8rem; flex:none; border-radius:6px;
  background:var(--chip); color:var(--text); font-size:.7rem; font-weight:600; align-self:center; }
.rname { color:var(--text); font-weight:500; }
.rhandle { color:var(--muted); font-size:.85em; margin-left:.4ch; }
.rsub { color:var(--muted); font-family:var(--sans); font-size:.85rem; margin-left:.5ch; }
.leaders { flex:1 1 auto; min-width:2rem; align-self:flex-end;
  border-bottom:2px dotted var(--line); transform:translateY(-.28em); }
.rcount { min-width:3ch; text-align:right; color:var(--text); font-variant-numeric:tabular-nums; }
.meter { display:inline-block; width:64px; height:6px; flex:none; align-self:center;
  background:var(--chip); border-radius:3px; overflow:hidden; }
.meter i { display:block; height:100%; width:0; background:var(--accent); border-radius:3px; }
@media (max-width:560px) { .leaders { display:none; } .meter { width:44px; } }

/* ── Stat tiles (bracket-token labels) + board headings ───────────────── */
/* (the contributors count strip `.countstrip`/`.cs-item` is appended by Task 4 — its sole owner) */
.stats { display:flex; flex-wrap:wrap; gap:1rem; margin:1rem 0 1.5rem; }
.stat { flex:1 1 12rem; padding:1rem 1.2rem; border:1px solid var(--line);
  border-radius:12px; background:var(--surface); font-family:var(--mono); }
.stat-num { display:block; font-size:1.8rem; font-weight:600; color:var(--text); font-variant-numeric:tabular-nums; }
.stat-label { display:block; color:var(--muted); font-size:.75rem; text-transform:uppercase; letter-spacing:.08em; }
/* stat-tile labels render as bracket tokens — signature motif #3 ("bracket tokens for labels") */
.stat-label::before { content:"["; }
.stat-label::after  { content:"]"; }
.board { margin:2rem 0; }
.board > h2 { font-size:1rem; text-transform:lowercase; letter-spacing:.01em;
  color:var(--text); border-bottom:1px solid var(--line); padding-bottom:.4rem; margin:0 0 .6rem; }

/* ── Browse (cards, search, tags) ─────────────────────────────────────── */
.hero { padding:2.5rem 0 1rem; }
.hero p { color:var(--muted); }
.search { display:block; width:100%; padding:.7rem 1rem; margin:0;
  background:var(--surface); border:1px solid var(--line); border-radius:10px;
  color:var(--text); font:inherit; }
/* Signature motif #2 (second half): a block caret inside the empty search.
   Shown only while the field is empty (:placeholder-shown); reuses caret-blink.
   The input's vertical margin moves to .search-wrap so the caret centers on the box. */
.search-wrap { position:relative; margin:.5rem 0 1rem; }
.search-caret { position:absolute; left:1rem; top:50%; transform:translateY(-50%);
  width:.55ch; height:1.05em; background:var(--accent); pointer-events:none;
  opacity:0; animation:caret-blink 1.06s steps(1) infinite; }
.search:placeholder-shown + .search-caret { opacity:1; }
.search:placeholder-shown { text-indent:1ch; }
@media (prefers-reduced-motion: reduce) { .search-caret { animation:none; } }
.tags { display:flex; flex-wrap:wrap; gap:.4rem; margin-bottom:1.2rem; }
.chip { font-family:var(--mono); font-size:.85rem; padding:.25rem .7rem; border-radius:999px;
  background:var(--chip); color:var(--text); border:1px solid var(--line); cursor:pointer; }
.chip.on { background:var(--text); color:var(--bg); border-color:var(--text); }
.grid { list-style:none; padding:0; display:grid; gap:1rem;
  grid-template-columns:repeat(auto-fill, minmax(220px,1fr)); }
.card { background:var(--surface); border:1px solid var(--line); border-radius:14px;
  padding:1rem; transition:transform .12s, border-color .12s; }
.card:hover { transform:translateY(-2px); border-color:var(--muted); }
.card h3 { margin:.3rem 0; font-family:var(--mono); }
.card a { display:block; }
.card label { display:block; cursor:pointer; }
.cat { font-family:var(--mono); font-size:.72rem; text-transform:uppercase; letter-spacing:.08em; color:var(--muted); }
.by, .muted { color:var(--muted); font-size:.85rem; }

/* ── Prose (sans, ~66ch) + code blocks ────────────────────────────────── */
.prose { border-top:1px solid var(--line); margin-top:1rem; padding-top:1rem; max-width:66ch; }
.prose p, .prose li { font-family:var(--sans); }
.prose a { text-decoration:underline; text-decoration-color:var(--muted); }
.prose pre, .remix { background:var(--surface); border:1px solid var(--line);
  border-radius:10px; padding:1rem; overflow:auto; font-family:var(--mono); font-size:.9rem; }
.prose code { font-family:var(--mono); }
.back { display:inline-block; margin-bottom:1rem; color:var(--muted); }
.tombstone { opacity:.85; }
.links { list-style:none; padding:0; display:flex; gap:1rem; flex-wrap:wrap; }

/* ── Social bar (unchanged behavior) ──────────────────────────────────── */
.social { display:flex; gap:.5rem; align-items:center; margin:.5rem 0; flex-wrap:wrap; }
.social .count { font-size:.85rem; color:var(--muted); }
.social .chip { cursor:pointer; }
.social .copywrap { display:inline; }
```

- [ ] **Prove the sweep is complete** (the rename must leave no dangling token refs anywhere in the site):

```bash
cd /Users/akbarsha/Documents/code/loadout/site && grep -rn -- "var(--fg)\|var(--card)" src public && echo "LEFTOVERS — fix before continuing" || echo "clean: no --fg/--card references"
```

Expect `clean: no --fg/--card references`. (Pages reference classes, not these vars, so a clean result confirms the stylesheet is the only place they lived.)

- [ ] **Restyle `site/src/layouts/Base.astro` nav + add the wordmark caret.** Replace the frontmatter (lines 1–5) with:

```astro
---
const { title } = Astro.props;
const base = import.meta.env.BASE_URL;
const root = base.replace(/\/$/, '');
const path = Astro.url.pathname.replace(/\/+$/, '') || '/';
const norm = (h) => h.replace(/\/+$/, '') || '/';
const nav = [
  { label: 'browse', href: root + '/' },
  { label: 'contributors', href: root + '/contributors' },
  { label: 'leaderboard', href: root + '/leaderboard' },
  { label: 'compare', href: root + '/compare' },
];
---
```

  and replace the `<nav class="top">…</nav>` block (lines 19–22) with:

```astro
    <nav class="top" aria-label="Primary">
      <a class="wordmark" href={root + '/'}>loadout</a><span class="caret" aria-hidden="true"></span>
      <span class="navsep" aria-hidden="true">·</span>
      {nav.map((n, i) => (
        <Fragment>
          <a href={n.href} aria-current={norm(n.href) === path ? 'page' : undefined}>{n.label}</a>
          {i < nav.length - 1 && <span class="navsep" aria-hidden="true">·</span>}
        </Fragment>
      ))}
    </nav>
```

  Leave `<head>`, GoatCounter, `<slot/>`, `footer.bot`, and the `social.js` module script exactly as they are. (`contributors` / `leaderboard` are 404 until Tasks 4–5 land; that's expected — the nav links are inert but valid.)

- [ ] **Build must still pass with the current route count** (no pages added yet):

```bash
cd /Users/akbarsha/Documents/code/loadout/site && npm run build
```

  Expect exit 0 and Astro's summary reporting the existing 16 routes (index, compare, `@[handle]`, `@[handle]/[cat]/[item]`, `search-index.json` fanned out). Any Astro parse error in the nav `Fragment`/`map` fails here.

- [ ] **Keep the existing suite green** (this task touches no JS helpers, so it must not regress):

```bash
cd /Users/akbarsha/Documents/code/loadout/site && npm test
```

  Expect the existing suite (`sanitize.test.mjs` + `social.test.mjs`) to pass.

- [ ] **Visual + a11y verification via preview + Playwright MCP** (no Playwright dependency is added — this drives the browser through the MCP tools). Serve the built site, then check computed styles:

```bash
cd /Users/akbarsha/Documents/code/loadout/site && npm run preview
```

  (run it in the background, default URL `http://localhost:4321/loadout/`). Then with the Playwright MCP tools:
  1. `browser_navigate` → `http://localhost:4321/loadout/`, then `browser_take_screenshot` (dark) for the record.
  2. `browser_evaluate` the assertions below; every one must be `true`:

```js
() => {
  const rgb = (el, p='color') => getComputedStyle(el)[p];
  const caret = document.querySelector('.caret');
  const active = document.querySelector('nav.top a[aria-current="page"]'); // "browse" on home
  const inactive = document.querySelector('nav.top a[href$="/contributors"]');
  const wordmark = document.querySelector('nav.top a.wordmark');
  return {
    caretIsAmber:      rgb(caret, 'backgroundColor') === 'rgb(230, 180, 80)',
    caretBlinks:       getComputedStyle(caret).animationName === 'caret-blink',
    activeIsAmber:     rgb(active) === 'rgb(230, 180, 80)' && active.textContent.trim() === 'browse',
    inactiveIsMuted:   rgb(inactive) === 'rgb(138, 143, 152)',
    wordmarkNotAccent: rgb(wordmark) !== 'rgb(230, 180, 80)',
    linkNotAccent:     rgb(document.querySelector('.card a') || document.body) !== 'rgb(230, 180, 80)',
  };
};
```

  3. Focus-ring: `browser_press_key` `Tab` a few times to land on a nav link, then `browser_take_screenshot` and confirm the amber `:focus-visible` outline is visible around the focused segment.
  4. Reduced-motion + light mode: use `browser_run_code_unsafe` to call `await page.emulateMedia({ reducedMotion: 'reduce', colorScheme: 'light' })`, reload, then `browser_evaluate` that `getComputedStyle(document.querySelector('.caret')).animationName === 'none'` and `getComputedStyle(document.querySelector('nav.top a[aria-current="page"]')).color === 'rgb(166, 94, 0)'` (burnt-ember `#a65e00`). If the MCP build cannot emulate media, fall back to asserting both blocks exist in source: `grep -n "prefers-reduced-motion" site/public/styles.css` and `grep -n "prefers-color-scheme: light" site/public/styles.css` each return a match — and note in the commit that live media emulation was unavailable.
  5. Mobile: `browser_resize` to 375×720 and screenshot; confirm nav wraps and `.leaders` would be hidden (rule present) — no horizontal scroll on the shell.

- [ ] **Commit** (no AI attribution per project rule — do not add a Co-Authored-By trailer):

```bash
cd /Users/akbarsha/Documents/code/loadout && git add site/public/styles.css site/src/layouts/Base.astro && git commit -m "feat(site): Statusline CSS tokens + nav shell, caret, a11y base"
```

---

### Task 2: content.js data — per-contributor counts, contributor leaderboard, trending default order

Additive changes to the build-time data layer. No page consumes the new exports yet (Tasks 4/5/8 do); this task only makes the data available and proves it correct with `node:test`. The `renderMarkdown`/`safeLinkUrl` XSS boundary is untouched.

**Contract names are locked — use verbatim:** `TREND_MAX = 40`, `counts: { total, byCategory }`, `getContributorLeaderboard()`, `getTrendingCandidates()`. (The area scope's `trendingDefaultOrder(items)` is a paraphrase of the locked `getTrendingCandidates()` — implement the contract name.)

#### Files
- **Modify** `site/src/lib/content.js`
  - `getContributors()` return object (lines ~65–78): compute `byCategory` from `items`, add `counts: { total, byCategory }` field. All existing fields (`handle, displayName, bio, links, tags, bundles, items, tombstones`) unchanged.
  - After the `getItems/getBundles/getTombstones` exports (lines 81–83): add `TREND_MAX`, a private `cmp` helper, `getContributorLeaderboard()`, `getTrendingCandidates()`.
  - Do NOT touch `renderMarkdown` (17–19) or `safeLinkUrl` (21–28).
- **Create** `site/test/content.test.mjs` — `node:test` suite (same style as `site/test/social.test.mjs`: `node:test` + `node:assert/strict`), run by the existing `npm test` = `node --test 'test/**/*.test.mjs'`.

#### Interfaces
Consumes (already in `content.js`):
- `getContributors()` → `{ handle, displayName, bio, links, tags, bundles, items, tombstones }[]`; each `items[i]` = `{ handle, category, name, sourceUrl, bundles, body, url }`, `url` = `/@${handle}/${category}/${name}`.
- `getItems()` → `getContributors().flatMap(c => c.items)` (fresh array each call).

Produces (exact signatures, copy verbatim):
```
export const TREND_MAX = 40;

// getContributors()[i].counts = { total: number, byCategory: Record<string, number> }
//   byCategory has an entry only for categories with >=1 item; values sum to total.

export function getContributorLeaderboard()
//   -> getContributors() sorted by counts.total DESC, tie-break handle ASC (deterministic).
//      Full contributor objects (with counts).

export function getTrendingCandidates()
//   -> getItems() elements sorted category ASC then name ASC, capped at TREND_MAX.
```

---

- [ ] **Step 1 — Write the failing test file.** Create `site/test/content.test.mjs`:

```js
import { test } from 'node:test';
import assert from 'node:assert/strict';
import {
  getContributors,
  getContributorLeaderboard,
  getTrendingCandidates,
  TREND_MAX,
} from '../src/lib/content.js';

// codepoint compare — mirrors the implementation's tie-break/order exactly
const cmp = (a, b) => (a < b ? -1 : a > b ? 1 : 0);

test('TREND_MAX is 40', () => {
  assert.equal(TREND_MAX, 40);
});

test('each contributor carries counts derived from items', () => {
  const contributors = getContributors();
  assert.ok(contributors.length > 0, 'fixture must have >=1 contributor');
  for (const c of contributors) {
    assert.equal(typeof c.counts, 'object');
    assert.equal(c.counts.total, c.items.length, `${c.handle} total === items.length`);

    // byCategory values sum to total
    const sum = Object.values(c.counts.byCategory).reduce((a, n) => a + n, 0);
    assert.equal(sum, c.counts.total, `${c.handle} byCategory sums to total`);

    // every byCategory entry is >=1 and matches the item count for that category
    for (const [cat, n] of Object.entries(c.counts.byCategory)) {
      assert.ok(n >= 1, `${c.handle} byCategory[${cat}] >= 1`);
      assert.equal(n, c.items.filter(i => i.category === cat).length);
    }

    // no category that has items is missing from byCategory
    for (const i of c.items) {
      assert.ok(c.counts.byCategory[i.category] >= 1, `${c.handle} ${i.category} present`);
    }
  }
});

test('getContributorLeaderboard: total desc, tie-break handle asc, deterministic', () => {
  const board = getContributorLeaderboard();
  assert.equal(board.length, getContributors().length);

  for (let i = 1; i < board.length; i++) {
    const prev = board[i - 1], cur = board[i];
    if (prev.counts.total === cur.counts.total) {
      // equal totals -> handle strictly ascending (unique handles)
      assert.ok(cmp(prev.handle, cur.handle) < 0,
        `tie broken by handle asc: ${prev.handle} < ${cur.handle}`);
    } else {
      assert.ok(prev.counts.total > cur.counts.total, 'totals non-increasing');
    }
  }

  // deterministic run-to-run
  const again = getContributorLeaderboard();
  assert.deepEqual(board.map(c => c.handle), again.map(c => c.handle));
});

test('getContributorLeaderboard preserves full contributor shape incl. counts', () => {
  const [c] = getContributorLeaderboard();
  assert.ok(c, 'at least one entry');
  for (const k of ['handle', 'displayName', 'bio', 'links', 'tags',
                   'bundles', 'items', 'tombstones', 'counts']) {
    assert.ok(k in c, `leaderboard entry has ${k}`);
  }
});

test('getTrendingCandidates: category asc then name asc, capped, deterministic', () => {
  const cand = getTrendingCandidates();
  assert.ok(cand.length <= TREND_MAX, 'capped at TREND_MAX');

  for (let i = 1; i < cand.length; i++) {
    const a = cand[i - 1], b = cand[i];
    const byCat = cmp(a.category, b.category);
    const ordered = byCat < 0 || (byCat === 0 && cmp(a.name, b.name) <= 0);
    assert.ok(ordered, `${a.category}/${a.name} <= ${b.category}/${b.name}`);
  }

  // shape matches getItems() elements
  for (const it of cand) {
    for (const k of ['handle', 'category', 'name', 'sourceUrl', 'bundles', 'body', 'url']) {
      assert.ok(k in it, `candidate has ${k}`);
    }
  }

  // deterministic run-to-run
  const again = getTrendingCandidates();
  assert.deepEqual(cand.map(i => i.url), again.map(i => i.url));
});
```

- [ ] **Step 2 — Run it, watch it fail.** From `site/`:

```
npm test
```

Expected red: `content.test.mjs` fails to link with `SyntaxError: The requested module '../src/lib/content.js' does not provide an export named 'getContributorLeaderboard'` (ESM resolves named imports at link time; the new exports don't exist yet). This is the expected failing state — do not "fix" it by removing imports. The existing `social.test.mjs` still passes.

- [ ] **Step 3 — Add `counts` to `getContributors()`.** In `site/src/lib/content.js`, replace the tombstones-through-return block:

```js
    const tombFile = join(base, 'tombstones.json');
    const tombstones = existsSync(tombFile)
      ? readJSON(tombFile).map(t => ({ handle, ...t, url: `/@${handle}/${t.id}` }))
      : [];

    return {
      handle,
      displayName: profile.displayName ?? handle,
      bio: profile.bio ?? '',
      links: (profile.links ?? []).filter(l => safeLinkUrl(l.url)),
      tags: profile.tags ?? [],
      bundles, items, tombstones,
    };
```

with:

```js
    const tombFile = join(base, 'tombstones.json');
    const tombstones = existsSync(tombFile)
      ? readJSON(tombFile).map(t => ({ handle, ...t, url: `/@${handle}/${t.id}` }))
      : [];

    // Per-contributor setup counts, derived from items (no new content files).
    // byCategory holds only categories that have >=1 item.
    const byCategory = {};
    for (const it of items) byCategory[it.category] = (byCategory[it.category] ?? 0) + 1;

    return {
      handle,
      displayName: profile.displayName ?? handle,
      bio: profile.bio ?? '',
      links: (profile.links ?? []).filter(l => safeLinkUrl(l.url)),
      tags: profile.tags ?? [],
      bundles, items, tombstones,
      counts: { total: items.length, byCategory },
    };
```

- [ ] **Step 4 — Add `TREND_MAX`, leaderboard, and trending order.** In `site/src/lib/content.js`, after:

```js
export const getItems = () => getContributors().flatMap(c => c.items);
export const getBundles = () => getContributors().flatMap(c => c.bundles);
export const getTombstones = () => getContributors().flatMap(c => c.tombstones);
```

add:

```js
// Cap on trending candidates — must equal TREND_MAX in public/trending.js.
export const TREND_MAX = 40;

// Codepoint compare for deterministic, locale-independent tie-breaks.
const cmp = (a, b) => (a < b ? -1 : a > b ? 1 : 0);

// Contributors ranked by total setups (desc), ties broken by handle (asc).
// getContributors() returns a fresh array, so the in-place sort is safe.
export function getContributorLeaderboard() {
  return getContributors().sort(
    (a, b) => b.counts.total - a.counts.total || cmp(a.handle, b.handle)
  );
}

// Trending candidates in a stable default order (category asc, then name asc)
// so the pre-JS render and the CORS-blocked fallback are identical. Capped at
// TREND_MAX. getItems() returns a fresh array, so the in-place sort is safe.
export function getTrendingCandidates() {
  return getItems()
    .sort((a, b) => cmp(a.category, b.category) || cmp(a.name, b.name))
    .slice(0, TREND_MAX);
}
```

- [ ] **Step 5 — Run it, watch it pass.** From `site/`:

```
npm test
```

Expected green: all `content.test.mjs` tests plus the existing `social.test.mjs` tests. With the current fixture (`iamakbarsha1`: config 6, hooks 3, mcp 1, plugins 2, skills 1 = 13 items) `counts.total === 13`, `byCategory` sums to 13, the single-contributor leaderboard is deterministic, and 13 trending candidates come back in `config → hooks → mcp → plugins → skills` order, name-sorted within each — all `<= TREND_MAX`.

- [ ] **Step 6 — Regression check: build still produces the existing routes.** From `site/`:

```
npm run build
```

Expected: build succeeds. The change is additive (a new field + two new exports), so the current 16 routes still build; profile/browse pages that already call `getContributors()` keep working because every prior field is preserved. (`/contributors` and `/leaderboard` arrive in Tasks 4/5.)

- [ ] **Step 7 — Commit.**

```
git add site/src/lib/content.js site/test/content.test.mjs
git commit -m "feat(site): contributor counts, leaderboard + trending order in content.js"
```

**Coverage note (honest):** the current fixture has one contributor and 13 items, so there are no real total-ties and the `.slice(0, TREND_MAX)` truncation isn't exercised. The tests assert the *invariants* instead of hard-coded values — the adjacent-pair check (`equal totals ⇒ handle ascending`) is exactly the tie-break guarantee and will catch a regression the moment a second contributor with an equal total exists; `length <= TREND_MAX` covers the cap; double-call `deepEqual` covers run-to-run determinism. No synthetic fixture contributor is added (it would create a 19th build route and break the contract's 18-route invariant), and no private comparator is exported (the contract's `content.js` surface is exactly `TREND_MAX` + the two functions). This is deliberate: test the contract, not the current row count.

---

### Task 3: Shared components — Breadcrumb, CategoryDot, RankedRow (incl. trending data-attrs + slot)

Three presentational Astro components per the locked interfaces. They are pure markup (no runtime JS logic of their own), so there is **no node:test** for this task — the honest verification is `astro build` (proves they compile) plus a Playwright DOM check driven through the Playwright MCP browser against a **temporary** `probe.astro` page that imports all three with representative props, then delete the probe. (Astro only compiles components that a *route* imports; an underscore-prefixed page is skipped by Astro, so the probe must be a real route named `probe.astro` and removed at the end.)

**Files**

- Create: `/Users/akbarsha/Documents/code/loadout/site/src/components/CategoryDot.astro`
- Create: `/Users/akbarsha/Documents/code/loadout/site/src/components/Breadcrumb.astro`
- Create: `/Users/akbarsha/Documents/code/loadout/site/src/components/RankedRow.astro`
- Create (temporary, deleted in this task): `/Users/akbarsha/Documents/code/loadout/site/src/pages/probe.astro`

**Interfaces**

- Consumes: `import.meta.env.BASE_URL` (= `/loadout/`; strip trailing slash → `/loadout`, matching every existing page e.g. `site/src/pages/index.astro:4`). `RankedRow` consumes `CategoryDot` via `./CategoryDot.astro`.
- Produces (copy verbatim; downstream Tasks 4-8 depend on these exact names):
  - `CategoryDot.astro` props `{ category: string, label?: string }` → `<span class="catdot" data-cat={category}><span class="dot" aria-hidden="true"></span>{label ?? category}</span>`.
  - `Breadcrumb.astro` props `{ segments: { label: string, href?: string | null }[] }` → `<nav class="crumb" aria-label="Breadcrumb">`, prepends a `loadout` link to `${base}/`, segments joined by `<span class="sep" aria-hidden="true">▸</span>`, href→`<a>`, no href→`<span aria-current="page">`. Callers pass hrefs already base-prefixed.
  - `RankedRow.astro` root `<li class="rrow">` (place inside `<ol class="ranked">`); props `rank?/href?/monogram?/category?/name(required)/handle?/sub?/count?/countLabel?/meter?/top?/leaders?/trend?/path?`. Trend mode emits `data-path` on the `<li>`, `data-trend-rank` on `.rank`, `data-trend-count` on `.rcount` (initial text `····`), `data-trend-meter` on the meter `<i>` (initial `width:0`). Trending MUST NOT use `data-count` (that belongs to `social.js`). Trailing `<slot/>` for the contributors count strip.

---

- [ ] **Step 1 — Create `CategoryDot.astro`.** Write `/Users/akbarsha/Documents/code/loadout/site/src/components/CategoryDot.astro`. The raw `category` becomes `data-cat`; unknown keys resolve to `--cat-unknown` via the CSS default `.dot` rule (no normalization here). Exact content:

```astro
---
const { category, label } = Astro.props;
---
<span class="catdot" data-cat={category}>
  <span class="dot" aria-hidden="true"></span>{label ?? category}
</span>
```

- [ ] **Step 2 — Create `Breadcrumb.astro`.** Write `/Users/akbarsha/Documents/code/loadout/site/src/components/Breadcrumb.astro`. Root `loadout` link is always first and always a link; separators sit only *between* items. Exact content:

```astro
---
const { segments } = Astro.props;
const root = import.meta.env.BASE_URL.replace(/\/$/, '');
const all = [{ label: 'loadout', href: root + '/' }, ...segments];
---
<nav class="crumb" aria-label="Breadcrumb">
  {all.map((s, i) => (
    <>
      {i > 0 && <span class="sep" aria-hidden="true">▸</span>}
      {s.href ? <a href={s.href}>{s.label}</a> : <span aria-current="page">{s.label}</span>}
    </>
  ))}
</nav>
```

- [ ] **Step 3 — Create `RankedRow.astro`.** Write `/Users/akbarsha/Documents/code/loadout/site/src/components/RankedRow.astro`. Cell rendering is prop-toggled; trend forces the count + meter cells to render (with skeleton `····` and `width:0`) even when their props are null. `class:list` (array form) merges the base `rrow` with the optional `rank-top`. Exact content:

```astro
---
import CategoryDot from './CategoryDot.astro';
const {
  rank = null, href = null, monogram = null, category = null,
  name, handle = null, sub = null, count = null, countLabel = null,
  meter = null, top = false, leaders = false, trend = false, path = null,
} = Astro.props;
const meterLabel = count != null ? `${count} ${countLabel ?? ''}`.trim() : (countLabel ?? 'count');
---
<li class:list={["rrow", { "rank-top": top }]} data-path={trend ? path : undefined}>
  {(rank != null || trend) && (
    <span class="rank" data-trend-rank={trend ? '' : undefined}>{rank}</span>
  )}
  {monogram ? (
    <span class="mono-mark">{monogram}</span>
  ) : category ? (
    <CategoryDot category={category} />
  ) : null}
  <span class="rname">{href ? <a href={href}>{name}</a> : name}</span>
  {handle && <span class="rhandle">@{handle}</span>}
  {sub && <span class="rsub">{sub}</span>}
  {leaders && <span class="leaders" aria-hidden="true"></span>}
  {(count != null || trend) && (
    <span class="rcount" data-trend-count={trend ? '' : undefined}>{trend ? '····' : count}</span>
  )}
  {(meter != null || trend) && (
    <span class="meter" aria-label={meterLabel}>
      <i data-trend-meter={trend ? '' : undefined} style={trend ? 'width:0' : `width:${Math.round(meter * 100)}%`}></i>
    </span>
  )}
  <slot />
</li>
```

> Known ceiling (matches locked contract): `trending.js`'s DOM wiring only rewrites `[data-trend-rank]`/`[data-trend-count]`/`[data-trend-meter]`, never `aria-label`; so a live trending meter's label stays the pre-fill `views`. That is the contracted behavior, not a defect to fix here.

- [ ] **Step 4 — Create the temporary probe route.** Write `/Users/akbarsha/Documents/code/loadout/site/src/pages/probe.astro`. It exercises every branch: breadcrumb (link + current), a known and an unknown CategoryDot, and three RankedRow shapes (contributor: monogram+count+meter+leaders+slot+top; profile: href+category, no rank/count; trending: `trend` + skeleton). Exact content:

```astro
---
import Base from '../layouts/Base.astro';
import Breadcrumb from '../components/Breadcrumb.astro';
import CategoryDot from '../components/CategoryDot.astro';
import RankedRow from '../components/RankedRow.astro';
const base = import.meta.env.BASE_URL.replace(/\/$/, '');
---
<Base title="probe">
  <main>
    <Breadcrumb segments={[
      { label: '@akbarsha', href: base + '/@akbarsha' },
      { label: 'skills/whetstone' },
    ]} />

    <p>
      <CategoryDot category="skills" />
      <CategoryDot category="mystery" label="mystery" />
    </p>

    <ol class="ranked" id="board">
      <RankedRow rank={1} monogram="AK" name="akbarsha" handle="akbarsha"
        sub="tools for thought" count={7} countLabel="setups" meter={1}
        top={true} leaders={true}>
        <span class="strip">skills 4 · total 7</span>
      </RankedRow>
      <RankedRow href={base + '/@akbarsha/skills/whetstone'} category="skills"
        name="whetstone" />
    </ol>

    <ol class="ranked" id="trend" data-trend>
      <RankedRow trend={true} rank={1} category="skills" name="whetstone"
        path={base + '/@akbarsha/skills/whetstone'} countLabel="views" />
    </ol>
  </main>
</Base>
```

- [ ] **Step 5 — Build (proves the three components compile).** Run:

```bash
npm --prefix /Users/akbarsha/Documents/code/loadout/site run build
```

Expect exit 0. Because `probe.astro` imports all three components, a syntax/prop error in any of them fails the build here. Confirm the probe emitted a route:

```bash
ls /Users/akbarsha/Documents/code/loadout/site/dist/probe/index.html
```

- [ ] **Step 6 — Serve the build and run the Playwright DOM check.** Start preview in the background:

```bash
npm --prefix /Users/akbarsha/Documents/code/loadout/site run preview -- --port 4321
```

(run_in_background: true). Then with the Playwright MCP: `mcp__playwright__browser_navigate` to `http://localhost:4321/loadout/probe/`, then `mcp__playwright__browser_evaluate` with this function and confirm the returned object matches the expected values in the comments:

```js
() => {
  const q = (s, r = document) => r.querySelector(s);
  const qa = (s, r = document) => [...r.querySelectorAll(s)];
  const crumb = q('nav.crumb');
  const crumbLinks = qa('nav.crumb a');
  const seps = qa('nav.crumb .sep');
  const current = q('nav.crumb [aria-current="page"]');
  const cat = q('.catdot[data-cat="skills"]');
  const catUnknown = q('.catdot[data-cat="mystery"]');
  const top = q('#board .rrow.rank-top');
  const profile = q('#board .rrow:not(.rank-top)');
  const trend = q('#trend .rrow');
  return {
    crumbExists: !!crumb && crumb.getAttribute('aria-label') === 'Breadcrumb', // true
    crumbRootFirst: crumbLinks[0]?.textContent.trim(),        // 'loadout'
    crumbRootHref: crumbLinks[0]?.getAttribute('href'),       // '/loadout/'
    crumbLinkCount: crumbLinks.length,                        // 2 (loadout, @akbarsha)
    sepCount: seps.length,                                    // 2
    sepGlyph: seps[0]?.textContent,                           // '▸'
    currentText: current?.textContent.trim(),                // 'skills/whetstone'
    catLabel: cat?.textContent.trim(),                        // 'skills'
    catHasDot: !!cat?.querySelector('.dot[aria-hidden="true"]'), // true
    catUnknownData: catUnknown?.getAttribute('data-cat'),    // 'mystery'
    catUnknownLabel: catUnknown?.textContent.trim(),         // 'mystery'
    rowCount: qa('#board .rrow').length,                      // 2
    topRank: q('.rank', top)?.textContent.trim(),            // '1'
    topRankNoTrendAttr: !q('.rank', top)?.hasAttribute('data-trend-rank'), // true
    topMono: q('.mono-mark', top)?.textContent.trim(),       // 'AK'
    topName: q('.rname', top)?.textContent.trim(),           // 'akbarsha'
    topNoLink: !q('.rname a', top),                           // true
    topHandle: q('.rhandle', top)?.textContent.trim(),       // '@akbarsha'
    topSub: q('.rsub', top)?.textContent.trim(),             // 'tools for thought'
    topLeaders: !!q('.leaders[aria-hidden="true"]', top),    // true
    topCount: q('.rcount', top)?.textContent.trim(),         // '7'
    topMeterLabel: q('.meter', top)?.getAttribute('aria-label'), // '7 setups'
    topMeterWidth: q('.meter i', top)?.getAttribute('style'),    // 'width:100%'
    topSlot: q('.strip', top)?.textContent.trim(),           // 'skills 4 · total 7'
    profileLink: q('.rname a', profile)?.getAttribute('href'),   // '/loadout/@akbarsha/skills/whetstone'
    profileCat: !!q('.catdot[data-cat="skills"]', profile),  // true
    profileNoRank: !q('.rank', profile),                     // true
    profileNoCount: !q('.rcount', profile),                  // true
    trendPath: trend?.getAttribute('data-path'),             // '/loadout/@akbarsha/skills/whetstone'
    trendRank: q('[data-trend-rank]', trend)?.textContent.trim(), // '1'
    trendCountSkeleton: q('[data-trend-count]', trend)?.textContent, // '····'
    trendMeterZero: q('[data-trend-meter]', trend)?.getAttribute('style'), // 'width:0'
    trendMeterLabel: q('.meter', trend)?.getAttribute('aria-label'), // 'views'
    noDataCount: !q('#trend [data-count]'),                  // true (must not collide with social.js)
  };
}
```

All comment-annotated expectations must hold. If any differs, fix the component (not the probe) and re-run Steps 5-6.

- [ ] **Step 7 — Tear down the probe and confirm it leaves no route.** Stop the background preview job, then:

```bash
rm /Users/akbarsha/Documents/code/loadout/site/src/pages/probe.astro
npm --prefix /Users/akbarsha/Documents/code/loadout/site run build
test ! -e /Users/akbarsha/Documents/code/loadout/site/dist/probe && echo "probe route gone"
```

Expect build exit 0 and `probe route gone`. (At this point in taskOrder the real consumers of these components don't exist yet — Tasks 4-8 wire them into pages — so a clean build with the probe removed is the correct end state.)

- [ ] **Step 8 — Confirm the existing suite is still green and commit.** Run:

```bash
npm --prefix /Users/akbarsha/Documents/code/loadout/site test
```

Expect the existing `sanitize.test.mjs` + `social.test.mjs` (plus `content.test.mjs` from Task 2) to pass (this task adds no test). Then commit the three components only:

```bash
git -C /Users/akbarsha/Documents/code/loadout add site/src/components/Breadcrumb.astro site/src/components/CategoryDot.astro site/src/components/RankedRow.astro
git -C /Users/akbarsha/Documents/code/loadout commit -m "feat(site): shared Breadcrumb, CategoryDot, RankedRow components"
```

(Verify `git -C /Users/akbarsha/Documents/code/loadout status --porcelain` shows no stray `site/src/pages/probe.astro` before committing.)

---

**Continue to [PART2](./2026-08-11-loadout-terminal-redesign-PART2.md)** — Tasks 4–6 (contributors page, leaderboard page, trending.js).
