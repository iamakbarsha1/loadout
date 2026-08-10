# loadout Statusline Redesign — PART2 (new pages + trending JS: Tasks 4–6)

> Part 2 of 3. **Global Constraints, File Structure, and shared interfaces live in the [index](./2026-08-11-loadout-terminal-redesign.md).** Primitives (CSS tokens/classes, `content.js` data, the three components) are built in **[PART1](./2026-08-11-loadout-terminal-redesign-PART1.md)** — Tasks 4–6 depend on them. Steps use checkbox (`- [ ]`) syntax. Continue to **[PART3](./2026-08-11-loadout-terminal-redesign-PART3.md)** after Task 6.

---

### Task 4: Contributors roster page — two stat tiles + one RankedRow per contributor with count strip (zero JS)

**Depends on** Task 1 (Statusline CSS: `.stats/.stat/.stat-num/.stat-label`, `.ranked/.rrow/.mono-mark/.rname/.rhandle/.rsub`, `.crumb`, and the `contributors` nav link in `Base.astro`), Task 2 (`getContributorLeaderboard()` + per-contributor `counts`), Task 3 (`Breadcrumb.astro`, `RankedRow.astro`). Execute after those exist; the build step below is the integration check.

There is **no node:test** for this task — it produces a static Astro SSG page + a small CSS rule. An Astro page has no importable unit; verification is `npm run build` + a `dist/` HTML grep (proves server-render / zero page JS) + a Playwright MCP drive (breadcrumb, stat tiles, roster row, nav link). The one testable data function (`getContributorLeaderboard`, counts) is owned and unit-tested by Task 2.

#### Files
- **Create** `site/src/pages/contributors.astro` — the roster page.
- **Modify** `site/public/styles.css` — append the `.countstrip` / `.cs-item` rule only (unique names; does NOT collide with Task 1's enumerated classes). Real range: append after the existing final rule (current file ends at line 53 `.social .copywrap { display:inline; }`; after Task 1's rewrite, append at end-of-file).
- **Modify** `site/src/layouts/Base.astro` — nav `contributors` link is Task 1's job; this task adds it only as a guarded fallback (grep-guarded so it never double-writes when Task 1 already ran). Current nav is lines 19-22.

#### Interfaces

**Consumes (verbatim):**
```js
// site/src/lib/content.js  (Task 2)
getContributorLeaderboard()
//  -> Array<{ handle, displayName, bio, links, tags, bundles, items, tombstones,
//             counts: { total: number, byCategory: Record<string, number> } }>
//     sorted counts.total DESC, tie-break handle ASC (deterministic).
```
```ts
// Breadcrumb.astro (Task 3)  Props: { segments: { label: string, href?: string | null }[] }
// RankedRow.astro  (Task 3)  Props used here:
//   monogram: string   -> renders <span class="mono-mark">{monogram}</span>
//   name:     string   (REQUIRED) primary mono label
//   handle:   string   -> "@{handle}" muted mono
//   href:     string   (already base-prefixed) -> wraps name in <a>
//   sub:      string   one-line sans sub-text (bio)
//   + default <slot/>  -> extra right-aligned content (the count strip)
//   rank/category/count/meter OMITTED -> those cells not rendered (roster, not ranked board)
```
CSS classes consumed from Task 1's `site/public/styles.css`: `.stats` (flex-row tile container), `.stat` (tile), `.stat-num` (mono, `tabular-nums`), `.stat-label` (mono muted label); plus `.crumb`, `.ranked`, `.rrow`, `.mono-mark`, `.rname`, `.rhandle`, `.rsub`. (These are the reconciled stat-tile names — see the index's Assembly notes.)

**Produces:** route `/contributors` (built `site/dist/contributors/index.html`), zero page-level JS; new CSS classes `.countstrip`, `.cs-item`; guarded nav link to `${root}/contributors`.

#### Steps

- [ ] **1. Append the count-strip CSS to `site/public/styles.css`.** Read the file first (it will have been rewritten by Task 1), then append this block at the very end. Names are unique, so no collision with Task 1's rules:
```css

/* contributors roster count strip (Task 4) */
.countstrip { font-family: var(--mono); font-size: .8rem; color: var(--muted);
  font-variant-numeric: tabular-nums; white-space: nowrap; }
.countstrip .cs-item + .cs-item::before { content: " · "; color: var(--line); }
.countstrip b { color: var(--text); font-weight: 600; }
```

- [ ] **2. Create `site/src/pages/contributors.astro`** with the full page. `initials()` handles single-word handles (`akbarsha` → `AK`) and multi-word display names; `countParts()` renders categories in the locked canonical order, then any unknown key sorted, so the strip is deterministic regardless of `byCategory` insertion order:
```astro
---
import Base from '../layouts/Base.astro';
import Breadcrumb from '../components/Breadcrumb.astro';
import RankedRow from '../components/RankedRow.astro';
import { getContributorLeaderboard } from '../lib/content.js';

const base = import.meta.env.BASE_URL.replace(/\/$/, '');
const contributors = getContributorLeaderboard();
const totalContributors = contributors.length;
const totalSetups = contributors.reduce((n, c) => n + c.counts.total, 0);

const CAT_ORDER = ['config', 'hooks', 'mcp', 'plugins', 'skills'];

function initials(name) {
  const parts = String(name).trim().split(/\s+/).filter(Boolean);
  const raw = parts.length > 1 ? parts[0][0] + parts[1][0] : (parts[0] ?? '').slice(0, 2);
  return raw.toUpperCase();
}

function countParts(counts) {
  const known = CAT_ORDER.filter(k => counts.byCategory[k]);
  const extra = Object.keys(counts.byCategory).filter(k => !CAT_ORDER.includes(k)).sort();
  return [...known, ...extra].map(k => ({ label: k, n: counts.byCategory[k] }));
}
---
<Base title="Contributors">
  <main>
    <Breadcrumb segments={[{ label: 'contributors' }]} />
    <h1>Contributors</h1>

    <div class="stats">
      <div class="stat">
        <span class="stat-num">{totalContributors}</span>
        <span class="stat-label">contributors</span>
      </div>
      <div class="stat">
        <span class="stat-num">{totalSetups}</span>
        <span class="stat-label">setups</span>
      </div>
    </div>

    <ol class="ranked">
      {contributors.map(c => (
        <RankedRow
          monogram={initials(c.displayName)}
          name={c.displayName}
          handle={c.handle}
          href={`${base}/@${c.handle}`}
          sub={c.bio}
        >
          <span class="countstrip">
            {countParts(c.counts).map(p => (
              <span class="cs-item">{p.label} <b>{p.n}</b></span>
            ))}
            <span class="cs-item cs-total">total <b>{c.counts.total}</b></span>
          </span>
        </RankedRow>
      ))}
    </ol>
  </main>
</Base>
```

- [ ] **3. Guard-add the nav link in `site/src/layouts/Base.astro`.** Task 1 owns the full nav rewrite (`loadout · browse · contributors · leaderboard · compare` + active-amber + caret); this step only fills the gap if Task 4 is executed before Task 1. Run the guard first:
```bash
grep -q "'/contributors'" /Users/akbarsha/Documents/code/loadout/site/src/layouts/Base.astro \
  && echo "nav link present (Task 1 done) — skip Edit" \
  || echo "nav link MISSING — apply fallback Edit below"
```
Only if it prints `MISSING`, apply this minimal Edit (adds just the one anchor; does not touch the rest of the nav, so it cannot conflict with Task 1's later rewrite). old_string:
```astro
      <a href={root + '/compare'}>compare</a>
```
new_string:
```astro
      <a href={root + '/contributors'}>contributors</a>
      <a href={root + '/compare'}>compare</a>
```
(In the standard task order, Task 1 lands first and its frontmatter already contains `{ label: 'contributors', href: root + '/contributors' }`, so the guard prints "present" and no edit is made.)

- [ ] **4. Build and prove the route + zero page-JS render.** No `cd` (avoids the sandbox prompt); assertions are structural (no magic setup-count):
```bash
npm --prefix /Users/akbarsha/Documents/code/loadout/site run build \
  && D=/Users/akbarsha/Documents/code/loadout/site/dist/contributors/index.html \
  && test -f "$D" \
  && echo "rows=$(grep -o 'class=\"rrow\"' "$D" | wc -l | tr -d ' ') contributors=$(ls -1 /Users/akbarsha/Documents/code/loadout/contributors | wc -l | tr -d ' ')" \
  && echo "statnum=$(grep -o 'stat-num' "$D" | wc -l | tr -d ' ')" \
  && grep -q 'countstrip' "$D" \
  && grep -q '▸' "$D" \
  && ( grep -q 'addEventListener' "$D" && echo "FAIL: page-level JS found (not zero-JS)" || echo "OK: zero page JS" )
```
Expect: build succeeds; `dist/contributors/index.html` exists; `rows` == `contributors`; `statnum` == `2`; `countstrip` and the `▸` breadcrumb separator present; `OK: zero page JS`.

- [ ] **5. Playwright drive the built page.** Start preview in the background (serves base `/loadout/`), then verify structure through the accessibility tree + one evaluate assert:
```bash
npm --prefix /Users/akbarsha/Documents/code/loadout/site run preview
```
(run_in_background). Then with the Playwright MCP tools:
  - `browser_navigate` → `http://localhost:4321/loadout/contributors/`
  - `browser_snapshot` → confirm the tree shows: a `Breadcrumb` nav containing `loadout` (link) then `contributors`; heading `Contributors`; two stat numbers with bracket-token labels rendered `[contributors]` / `[setups]` (the `[`/`]` come from Task 1's `.stat-label::before/::after` — motif #3); a list whose row shows the display name (linking to `/loadout/@<handle>`), `@<handle>`, the bio, and a `skills N · … · total N` strip; and a top-nav `contributors` link.
  - `browser_evaluate` with this function and assert every field is truthy/correct:
```js
() => {
  const rows = document.querySelectorAll('ol.ranked > li.rrow');
  const crumb = document.querySelector('nav.crumb')?.textContent?.replace(/\s+/g, ' ').trim();
  return {
    statNums: document.querySelectorAll('.stat-num').length,           // expect 2
    rowCount: rows.length,                                              // expect = contributor dirs
    firstMonogram: rows[0]?.querySelector('.mono-mark')?.textContent,   // e.g. "AK"
    firstHandle: rows[0]?.querySelector('.rhandle')?.textContent,       // "@iamakbarsha1"
    hasCountStrip: !!rows[0]?.querySelector('.countstrip b'),           // expect true
    crumbHasContributors: /loadout.*contributors/.test(crumb || ''),    // expect true
    navContributors: !!document.querySelector('nav.top a[href$="/contributors"]'), // expect true
  };
}
```
  - `browser_close`, then stop the background preview job. Fix `contributors.astro` and re-run steps 4-5 if any assertion fails.

- [ ] **6. Confirm no regression and commit.** The existing suite must stay green (this task adds no test):
```bash
npm --prefix /Users/akbarsha/Documents/code/loadout/site test
```
Expect all existing `test/**/*.test.mjs` pass. Then stage and commit (`site/src/pages/contributors.astro`, the `styles.css` count-strip block, and the `Base.astro` nav change only if the guard applied it) with message `feat(site): contributors roster page (stat tiles + RankedRow, zero JS)`.

---

### Task 5: Leaderboard page — Contributors board (build-time) + Trending board (server-rendered skeleton + trending.js data-attrs)

Creates the `/leaderboard` route with two `<ol class="ranked">` boards built from the shared `RankedRow` primitive. Contributors board is fully build-time (always renders). Trending board server-renders items in `getTrendingCandidates()` stable order with skeleton counts and emits the exact DOM contract `trending.js` consumes (`[data-trend]`, `data-path`, `data-trend-rank/-count/-meter`), then loads `trending.js`.

**Depends on (separate tasks, must land first):** Task 1 (`Base.astro` nav/slot + `.ranked/.rrow/.board/.muted` CSS), Task 2 (`getContributorLeaderboard()`, `getTrendingCandidates()`, per-contributor `counts` in `content.js`), Task 3 (`Breadcrumb.astro`, `RankedRow.astro`), Task 6 (`site/public/trending.js`). The failing check below is honest before this file exists regardless of deps; the passing build requires Tasks 1–3 present, and the trending *fill* half of the Playwright drive requires Task 6.

**No node unit test applies here** — `leaderboard.astro` is a static Astro page with no pure logic of its own (ranking lives in `content.js` Task 2 and `trending.js` Task 6, each unit-tested in their own tasks). Verification is therefore `npm run build` markup assertions + an MCP-Playwright drive of `astro preview`, and the gate is "Contributors board always renders" per the scope.

**Files:**
- Create: `/Users/akbarsha/Documents/code/loadout/site/src/pages/leaderboard.astro`
- Modify: none.

**Interfaces:**

Consumes:
- `Base.astro` — `<Base title="Leaderboard">…</Base>` (default slot; global `social.js` + GoatCounter tag already emitted by the layout).
- `Breadcrumb.astro` — `Props: { segments: { label: string, href?: string|null }[] }`; called as `<Breadcrumb segments={[{ label: 'leaderboard' }]} />` (root `loadout` link auto-prepended).
- `RankedRow.astro` — props used here: `rank?:number|null`, `href?:string|null`, `name:string` (required), `handle?:string|null`, `count?:number|null`, `countLabel?:string|null`, `meter?:number|null` (0..1), `top?:boolean`, `leaders?:boolean`, `trend?:boolean`, `path?:string|null` (required when `trend=true`), `category?:string|null`. Root element `<li class="rrow">` sits inside my `<ol class="ranked">`.
- `content.js` — `getContributorLeaderboard()` → contributor objects sorted by `counts.total` DESC, tie-break handle ASC, each carrying `{ displayName, handle, counts:{ total, byCategory } }`; `getTrendingCandidates()` → item objects `{ handle, category, name, sourceUrl, bundles, body, url }` sorted category ASC then name ASC, capped at `TREND_MAX=40`; item `url` = `/@${handle}/${category}/${name}` (no base, no trailing slash).
- `site/public/trending.js` — loaded via `<script type="module" src={base + '/trending.js'}>`; reads `[data-trend]` scope, per-row `data-path`, and fills `[data-trend-rank]`/`[data-trend-count]`/`[data-trend-meter]`.

Produces (cross-task DOM contract that `trending.js` in Task 6 relies on):
- Route `/loadout/leaderboard` → `dist/leaderboard/index.html`.
- Contributors board: `<ol class="ranked">` (no `data-trend`), one `RankedRow` per contributor, `rank`, `count=counts.total`, `countLabel="setups"`, `meter=total/topCount`, `top={i<3}` (amber top-3 left-rule), `leaders`.
- Trending board: `<ol class="ranked" data-trend>`, one `RankedRow` per candidate with `trend`, `rank`, `path={base+item.url}`, `href={base+item.url}`, `category`, `name`, `handle`, `countLabel="views"`, `meter={0}` (so the meter `<i data-trend-meter>` exists for `trending.js` to size). Row `data-path` value = `${base}${item.url}`, e.g. `/loadout/@iamakbarsha1/skills/whetstone`.

**Steps:**

- [ ] **Run-it-fails (route absent).** Confirm the build has no leaderboard route yet, so the marker assertion fails:
  ```bash
  cd /Users/akbarsha/Documents/code/loadout/site && npm run build && grep -q 'data-trend' dist/leaderboard/index.html
  ```
  Expected: build succeeds but the final `grep` exits non-zero (no `dist/leaderboard/index.html`). If it somehow passes, stop — the file already exists.

- [ ] **Minimal impl.** Create `/Users/akbarsha/Documents/code/loadout/site/src/pages/leaderboard.astro` with exactly:
  ```astro
  ---
  import Base from '../layouts/Base.astro';
  import Breadcrumb from '../components/Breadcrumb.astro';
  import RankedRow from '../components/RankedRow.astro';
  import { getContributorLeaderboard, getTrendingCandidates } from '../lib/content.js';

  const base = import.meta.env.BASE_URL.replace(/\/$/, '');
  const board = getContributorLeaderboard();
  const topCount = board[0]?.counts.total ?? 0;
  const trending = getTrendingCandidates();
  ---
  <Base title="Leaderboard">
    <main>
      <Breadcrumb segments={[{ label: 'leaderboard' }]} />
      <h1>leaderboard</h1>

      <section class="board">
        <h2>Contributors</h2>
        <ol class="ranked">
          {board.map((c, i) => (
            <RankedRow
              rank={i + 1}
              href={`${base}/@${c.handle}`}
              name={c.displayName}
              handle={c.handle}
              count={c.counts.total}
              countLabel="setups"
              meter={topCount ? c.counts.total / topCount : 0}
              top={i < 3}
              leaders={true}
            />
          ))}
        </ol>
      </section>

      <section class="board">
        <h2>Trending setups</h2>
        <p class="muted">Ranked by live views. Counts fill in your browser; if analytics is blocked they stay hidden and the order below holds.</p>
        <ol class="ranked" data-trend>
          {trending.map((item, i) => (
            <RankedRow
              trend={true}
              rank={i + 1}
              path={`${base}${item.url}`}
              href={`${base}${item.url}`}
              category={item.category}
              name={item.name}
              handle={item.handle}
              countLabel="views"
              meter={0}
              leaders={true}
            />
          ))}
        </ol>
      </section>
    </main>
    <script type="module" src={base + '/trending.js'}></script>
  </Base>
  ```
  Note the `<script type="module" src={base + '/trending.js'}>` mirrors the working `social.js` load in `Base.astro`: the dynamic `src` expression is not statically analyzable, so Astro passes it through instead of bundling — that is exactly why it can reference the public asset by URL.

- [ ] **Run-it-passes (build + markup assertions).** Rebuild and assert the emitted contract. `13` is the real candidate count (all items, under `TREND_MAX=40`); two `ol.ranked` = contributors + trending:
  ```bash
  cd /Users/akbarsha/Documents/code/loadout/site
  npm run build
  test -f dist/leaderboard/index.html
  grep -q 'class="ranked" data-trend' dist/leaderboard/index.html          # trending scope root
  grep -q 'data-path="/loadout/@iamakbarsha1/' dist/leaderboard/index.html  # base-prefixed item path
  grep -q 'data-trend-count' dist/leaderboard/index.html                     # skeleton count cells present
  grep -q 'iamakbarsha1' dist/leaderboard/index.html                         # contributor rendered
  test "$(grep -o 'data-path=' dist/leaderboard/index.html | wc -l | tr -d ' ')" -eq 13   # one row per candidate
  test "$(grep -o 'class="ranked"' dist/leaderboard/index.html | wc -l | tr -d ' ')" -ge 2   # both boards
  echo OK
  ```
  Expected: prints `OK`. Astro emits the built HTML on a single line, so these count *occurrences* with `grep -o … | wc -l` — NOT `grep -c`, which counts matching *lines* and would return `1` for both (making `1 -eq 13` / `1 -ge 2` false on correct output). If the `data-path=` occurrence count is `0`, RankedRow (Task 3) is not emitting `data-path` for `trend` rows — that is a Task 3 defect, not this page.

- [ ] **Playwright drive (contributors board always renders; trending fills or degrades).** Serve the built site and drive it with the MCP Playwright browser tools (no `@playwright/test` dependency added).
  1. Start preview in the background: `Bash(run_in_background=true)` →
     ```bash
     cd /Users/akbarsha/Documents/code/loadout/site && npm run preview
     ```
     (Astro `preview` honors `base: '/loadout'`; default `http://localhost:4321/`.)
  2. `mcp__playwright__browser_navigate` → `http://localhost:4321/loadout/leaderboard`
  3. `mcp__playwright__browser_evaluate` with:
     ```js
     () => {
       const boards = [...document.querySelectorAll('ol.ranked')];
       const contrib = boards.find(o => !o.hasAttribute('data-trend'));
       const trend = document.querySelector('ol.ranked[data-trend]');
       return {
         contribRows: contrib ? contrib.querySelectorAll('li.rrow').length : 0,
         firstCount: contrib?.querySelector('.rcount')?.textContent.trim() ?? null,
         topRuled: !!contrib?.querySelector('li.rrow.rank-top'),
         trendRows: trend ? trend.querySelectorAll('li.rrow[data-path]').length : 0,
         crumb: !!document.querySelector('nav.crumb'),
       };
     }
     ```
     **Hard gate:** `contribRows >= 1`, `firstCount === '13'`, `topRuled === true`, `trendRows === 13`, `crumb === true`.
  4. Trending fill is soft (GoatCounter reachability is environment-dependent). `mcp__playwright__browser_wait_for` ~2s, then `mcp__playwright__browser_evaluate`:
     ```js
     () => {
       const cells = [...document.querySelectorAll('[data-trend] [data-trend-count]')];
       const filled = cells.filter(c => /\d/.test(c.textContent)).length;
       const skeleton = cells.filter(c => c.textContent.includes('····')).length;
       const hidden = cells.filter(c => c.offsetParent === null).length;
       return { filled, skeleton, hidden, total: cells.length };
     }
     ```
     Accept EITHER outcome: `filled > 0` (GoatCounter reachable, live re-sort ran) OR `hidden + skeleton === total` (blocked → degraded to stable order with counts hidden). Console must have no uncaught errors (`mcp__playwright__browser_console_messages`) — `trending.js` never throws.
  5. `mcp__playwright__browser_close`, then stop the background preview job.

- [ ] **Commit.**
  ```bash
  cd /Users/akbarsha/Documents/code/loadout
  git add site/src/pages/leaderboard.astro
  git commit -m "feat(site): leaderboard page — contributors + trending boards"
  ```
  (No AI co-author trailer — per this repo's attribution rule commits carry the user identity only.)

---

### Task 6: trending.js live re-sort module + rankByCount unit test

> Runs after Task 2 (content.js exports `TREND_MAX`) and Task 5 (leaderboard.astro emits the `[data-trend]` container + skeleton rows). This task creates the browser module and its unit test, and wires the module include onto the leaderboard page.

**Files**

- Create `site/public/trending.js` — browser ES module; reuses `gcPath`/`gcCounterUrl`/`parseCode` from `./social.js`; exports pure `rankByCount` + `TREND_MAX`.
- Create `site/test/trending.test.mjs` — `node:test` suite for `rankByCount` (desc sort, stable ties, coercion, empty input) + a `TREND_MAX` cross-check.
- Modify `site/src/pages/leaderboard.astro` (created by Task 5) — ensure it loads `trending.js` (add the module include only if absent, to avoid a double-load).

**Interfaces**

Consumes (verbatim, do NOT re-implement):
- From `site/public/social.js`: `parseCode(attr) -> string|null`, `gcCounterUrl(code, path) -> string`, `gcPath(path) -> string`.
- DOM contract emitted by `leaderboard.astro` (Task 5): `<ol class="ranked" data-trend>` container; each row `<li ... data-path="${base}${item.url}">`; per-row descendants `[data-trend-rank]`, `[data-trend-count]` (skeleton text `····`), and a meter `<i data-trend-meter>` inside `<span class="meter">`.
- `[data-goatcounter]` attribute on the GoatCounter `<script>` in `Base.astro` head (value `https://loadout.goatcounter.com/count`).
- From `site/src/lib/content.js` (Task 2, test-only): `TREND_MAX` (for the equality cross-check).

Produces (verbatim):
```
export const TREND_MAX = 40;
export function rankByCount(entries)
//   entries: { path: string, count: number }[]  (missing/NaN count -> 0)
//   -> NEW array, count DESC, STABLE on ties, each element extended with rank 1..n
//   rankByCount([]) deep-equals []
```
Browser side effect (untested by unit tests, per spec — verified via Playwright): fills/sorts/renumbers the single `[data-trend]` once; degrades silently (hides counts+meters, keeps static order) when GoatCounter is unreachable or the code is a placeholder; never throws.

---

- [ ] **Step 1 — Write the failing unit test.** Create `site/test/trending.test.mjs`:
```js
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { rankByCount, TREND_MAX } from '../public/trending.js';
import { TREND_MAX as CONTENT_TREND_MAX } from '../src/lib/content.js';

test('rankByCount sorts by count descending and assigns ranks 1..n', () => {
  const out = rankByCount([
    { path: '/a', count: 3 },
    { path: '/b', count: 10 },
    { path: '/c', count: 7 },
  ]);
  assert.deepEqual(out.map(e => [e.path, e.count, e.rank]), [
    ['/b', 10, 1],
    ['/c', 7, 2],
    ['/a', 3, 3],
  ]);
});

test('rankByCount is stable on ties (input order preserved)', () => {
  const out = rankByCount([
    { path: '/first', count: 5 },
    { path: '/second', count: 5 },
    { path: '/third', count: 5 },
  ]);
  assert.deepEqual(out.map(e => e.path), ['/first', '/second', '/third']);
  assert.deepEqual(out.map(e => e.rank), [1, 2, 3]);
});

test('rankByCount coerces missing/NaN counts to 0 and keeps them stable', () => {
  const out = rankByCount([
    { path: '/x' },
    { path: '/y', count: NaN },
    { path: '/z', count: 4 },
  ]);
  assert.equal(out[0].path, '/z');
  assert.equal(out[0].count, 4);
  assert.deepEqual([out[1].path, out[1].count, out[1].rank], ['/x', 0, 2]);
  assert.deepEqual([out[2].path, out[2].count, out[2].rank], ['/y', 0, 3]);
});

test('rankByCount returns an empty array for empty input', () => {
  assert.deepEqual(rankByCount([]), []);
});

test('TREND_MAX is 40 and matches content.js', () => {
  assert.equal(TREND_MAX, 40);
  assert.equal(TREND_MAX, CONTENT_TREND_MAX);
});
```

- [ ] **Step 2 — Run it; watch it fail.** From `site/`: `npm test`. Expect the suite to error on the missing module (`Cannot find module '../public/trending.js'`), proving the test executes and gates on real code.

- [ ] **Step 3 — Create the module with the pure ranking (make the unit tests pass).** Create `site/public/trending.js` — start with only the pure surface so Step 4 can be verified independently:
```js
// site/public/trending.js — Trending leaderboard live re-sort (progressive enhancement).
// ES module: the browser loads it via <script type="module">; node imports rankByCount
// for tests. The DOM wiring runs only in a browser and never throws.
import { gcPath, gcCounterUrl, parseCode } from './social.js';

export const TREND_MAX = 40; // must equal content.js TREND_MAX (DOM-collection cap)

// Pure: NEW array sorted by count DESC, stable on ties, each row extended with rank 1..n.
export function rankByCount(entries) {
  return entries
    .map(e => ({ ...e, count: Number(e.count) || 0 }))
    .sort((a, b) => b.count - a.count)
    .map((e, i) => ({ ...e, rank: i + 1 }));
}
```
Then run `npm test` (from `site/`). Existing `social.test.mjs` + `sanitize.test.mjs` + `content.test.mjs` stay green and the five new `rankByCount`/`TREND_MAX` assertions pass. (`Array.prototype.sort` is stable in Node 22, so the comparator returning `0` on ties preserves input order.)

- [ ] **Step 4 — Append the DOM wiring (browser-only; never throws).** Add to the bottom of `site/public/trending.js`:
```js
async function fetchCount(code, path) {
  const res = await fetch(gcCounterUrl(code, gcPath(path)));
  if (!res.ok) throw new Error('bad status');
  const data = await res.json();
  // counter JSON count may be a formatted string ("1,234") — keep digits only.
  return Number(String(data?.count ?? '').replace(/[^\d]/g, '')) || 0;
}

function hideCounts(rows) {
  for (const li of rows) {
    const c = li.querySelector('[data-trend-count]'); if (c) c.hidden = true;
    const m = li.querySelector('.meter'); if (m) m.hidden = true;
  }
}

async function run() {
  const container = document.querySelector('[data-trend]');
  if (!container) return;
  const rows = [...container.querySelectorAll('[data-path]')].slice(0, TREND_MAX);
  if (!rows.length) return;
  const code = parseCode(
    document.querySelector('[data-goatcounter]')?.getAttribute('data-goatcounter'));
  if (!code) { hideCounts(rows); return; }

  const settled = await Promise.all(rows.map(async li => {
    const path = li.getAttribute('data-path');
    try { return { li, path, count: await fetchCount(code, path) }; }
    catch { return { li, path, count: 0, failed: true }; }
  }));
  if (settled.every(r => r.failed)) { hideCounts(rows); return; }

  const ranked = rankByCount(settled);
  const max = ranked[0].count;
  for (const e of ranked) {
    const r = e.li.querySelector('[data-trend-rank]'); if (r) r.textContent = String(e.rank);
    const c = e.li.querySelector('[data-trend-count]'); if (c) c.textContent = String(e.count);
    const m = e.li.querySelector('[data-trend-meter]');
    if (m) m.style.width = (max > 0 ? Math.round(e.count / max * 100) : 0) + '%';
    container.appendChild(e.li); // move node → single reorder into ranked order
  }
}

if (typeof document !== 'undefined') {
  const start = () => run().catch(() => {}); // belt-and-suspenders: never throws
  if (document.readyState === 'loading') document.addEventListener('DOMContentLoaded', start);
  else start();
}
```
Notes locking the contract: fetches run concurrently (`Promise.all` over per-row `try/catch`); DOM is scoped to the single `[data-trend]`; rows capped at `TREND_MAX`; `appendChild` in ranked order reorders once; degrade path fires only when every row failed OR the code is a placeholder/absent; the `if (typeof document !== 'undefined')` guard keeps node imports side-effect-free. It never uses `[data-count]` (that's social.js's namespace).

- [ ] **Step 5 — Re-run unit tests; confirm the added wiring did not break the pure exports.** From `site/`: `npm test` → all green (importing the module in node still runs no DOM code because of the `typeof document` guard, and `social.js`'s own DOM init is likewise guarded).

- [ ] **Step 6 — Ensure the leaderboard page loads the module (idempotent).** Task 5 is contracted to load `trending.js`; verify and only add if missing to avoid a double-load (a second copy would double-fetch and reorder twice). From repo root:
```bash
grep -n "trending.js" site/src/pages/leaderboard.astro || echo MISSING
```
If it prints `MISSING`, add the include as the last child of the page's `<Base>` wrapper in `site/src/pages/leaderboard.astro` (the `base` const already exists per the page pattern `const base = import.meta.env.BASE_URL.replace(/\/$/, '')`; add that line to the frontmatter if it is not present):
```astro
  <script type="module" src={base + '/trending.js'}></script>
</Base>
```
This resolves to `/loadout/trending.js`; its relative `import './social.js'` resolves to the sibling `/loadout/social.js` (already emitted to `dist/` root), and ES-module singleton semantics mean `social.js` executes once even though `Base.astro` also loads it — no double init.

- [ ] **Step 7 — Build; confirm the asset and include landed.** From `site/`:
```bash
npm run build
ls dist/trending.js
grep -o '/loadout/trending.js' dist/leaderboard/index.html
```
Expect a clean build (18 routes total: 16 existing + `/contributors` + `/leaderboard`), `dist/trending.js` present (public assets copy verbatim), and the leaderboard HTML referencing `/loadout/trending.js`.

- [ ] **Step 8 — Playwright drive: fill path (deterministic, mocked GoatCounter).** The DOM wiring is intentionally not unit-tested (spec: "DOM wiring stays untested (thin)"), so verify it live. Start `npm run preview` from `site/` (serves `http://localhost:4321/loadout/`). Then drive with `mcp__playwright__browser_run_code_unsafe` (has `page`, so `page.route` can stub counts before load):
```js
await page.route('**/*.goatcounter.com/counter/**', route => {
  const p = decodeURIComponent(route.request().url());
  const n = p.includes('whetstone') ? 99 : p.includes('/hooks/') ? 42 : 5; // fixed, path-keyed
  route.fulfill({ status: 200, contentType: 'application/json', body: JSON.stringify({ count: String(n) }) });
});
await page.goto('http://localhost:4321/loadout/leaderboard/');
await page.waitForFunction(() =>
  document.querySelector('[data-trend] [data-trend-count]')?.textContent !== '····');
const ranks = await page.$$eval('[data-trend] [data-trend-rank]', els => els.map(e => e.textContent));
const counts = await page.$$eval('[data-trend] [data-trend-count]', els => els.map(e => Number(e.textContent)));
const topWidth = await page.$eval('[data-trend] li [data-trend-meter]', i => i.style.width);
if (ranks.join(',') !== ranks.map((_, i) => i + 1).join(',')) throw new Error('ranks not 1..n after sort');
for (let i = 1; i < counts.length; i++) if (counts[i] > counts[i - 1]) throw new Error('counts not descending');
if (topWidth !== '100%') throw new Error('top meter should be 100%, got ' + topWidth);
```
Pass criteria: rows reordered so counts are non-increasing, ranks renumbered `1..n`, the leading meter fills to `100%`. This confirms the single-reorder/renumber/fill path against the real DOM Task 5 emitted.

- [ ] **Step 9 — Playwright drive: degrade path + never-throws (mocked failure).** In a fresh `browser_run_code_unsafe` run against the same preview:
```js
const errors = [];
page.on('pageerror', e => errors.push(e.message));
await page.route('**/*.goatcounter.com/counter/**', route => route.abort());
await page.goto('http://localhost:4321/loadout/leaderboard/');
await page.waitForTimeout(1500);
const staticOrder = await page.$$eval('[data-trend] [data-path]', els => els.map(e => e.getAttribute('data-path')));
const countsHidden = await page.$$eval('[data-trend] [data-trend-count]', els => els.every(e => e.hidden));
const metersHidden = await page.$$eval('[data-trend] .meter', els => els.every(e => e.hidden));
const serverOrder = await page.$$eval('#trend-server [data-path]', els => els.map(e => e.getAttribute('data-path'))).catch(() => staticOrder);
if (!countsHidden) throw new Error('skeleton counts not hidden on degrade');
if (!metersHidden) throw new Error('meters not hidden on degrade');
if (errors.length) throw new Error('trending.js threw: ' + errors[0]);
```
Pass criteria: every `[data-trend-count]` and every `.meter` is hidden, DOM order is unchanged from the server-rendered (deterministic category-then-name) order, and zero uncaught page errors. Also spot-check ~375px width and `prefers-reduced-motion` on this page while here (both boards still render; contributors board is unaffected by JS state).

- [ ] **Step 10 — Commit.** On branch `phase-8-terminal-redesign` (already the checked-out work branch — do not switch; commit in place):
```bash
git add site/public/trending.js site/test/trending.test.mjs site/src/pages/leaderboard.astro
git commit -m "feat(site): trending live re-sort module + rankByCount test"
```
(No AI co-author trailer, per repo commit rules.)

---

**Continue to [PART3](./2026-08-11-loadout-terminal-redesign-PART3.md)** — Tasks 7–8 (browse restyle, detail restyle).
