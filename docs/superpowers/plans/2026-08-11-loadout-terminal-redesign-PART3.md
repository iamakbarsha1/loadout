# loadout Statusline Redesign — PART3 (restyles: Tasks 7–8)

> Part 3 of 3. **Global Constraints, File Structure, and shared interfaces live in the [index](./2026-08-11-loadout-terminal-redesign.md).** These tasks reuse the primitives from **[PART1](./2026-08-11-loadout-terminal-redesign-PART1.md)** (CSS tokens/classes + `Breadcrumb`/`CategoryDot`/`RankedRow`). Steps use checkbox (`- [ ]`) syntax. This is the final part.

---

### Task 7: Browse restyle — breadcrumb, category legend, category-dot cards, `/` + ⌘K search focus

Restyle `site/src/pages/index.astro` into the Statusline system: prepend the `loadout ▸ browse` breadcrumb, add a build-time category legend (dot + tabular count per real category), swap each card's plain `<span class="cat">` kicker for `<CategoryDot>`, and append a ~5-line keydown handler so `/` and ⌘K/Ctrl-K focus the existing `#q` search. The tag-filter + search-filter behavior and `#q` stay untouched. No node:test applies here (Astro markup + DOM JS, no pure function); verification is `npm run build` + a Playwright drive, as the contract's writing-plans note allows.

**Prerequisites (already landed by earlier tasks in this order):** Task 1 supplies the token rename (`--text`, `--mono`, `--accent`) plus `.card`, `.crumb`, `.catdot`/`.dot`, `.search`, and the `:focus-visible` amber ring in `site/public/styles.css`. Task 3 supplies `site/src/components/Breadcrumb.astro` and `site/src/components/CategoryDot.astro`. This task does **not** edit `styles.css` (Task 1 is its single source) — the only new CSS is a tiny scoped `<style>` in the page for the legend layout.

#### Files
- **Modify** `site/src/pages/index.astro` (whole file, 61 lines): frontmatter imports + legend data (lines 2-6), breadcrumb/legend/placeholder in `<main>` (lines 9-15), card kicker (lines 24-28), scoped style before the inline script (lines 32-35), keydown handler at the end of the inline script (lines 58-60).

#### Interfaces
Consumes:
- `Breadcrumb.astro` — `Props: { segments: { label: string, href?: string | null }[] }`. Called as `<Breadcrumb segments={[{ label: 'browse' }]} />` (component prepends the root `loadout` link itself).
- `CategoryDot.astro` — `Props: { category: string, label?: string }`. Called as `<CategoryDot category={i.category} />`; renders `<span class="catdot" data-cat={category}><span class="dot"></span>{label ?? category}</span>`.
- `getItems()` from `../lib/content.js` — returns `{ handle, category, name, sourceUrl, bundles, body, url }[]`; `url` is `/@${handle}/${category}/${name}` (no base). `base = import.meta.env.BASE_URL.replace(/\/$/, '')` → `/loadout`.
- Task 1 CSS classes/tokens: `.card`, `.crumb`, `.catdot`/`.dot`, `.search`, `:focus-visible` amber ring; tokens `--text`, `--mono`.

Produces (browse DOM contract for the Playwright drive):
- `<nav class="crumb">` reading `loadout ▸ browse`.
- `<div class="legend">` with one `.catdot` + tabular `<b>` count per present category (5 categories: config/hooks/mcp/plugins/skills), sorted by key ASC.
- Cards: each `#cards .card` keeps its `data-name`/`data-cat`/`data-tags` (filter JS unchanged) and now renders `<CategoryDot>` as the kicker.
- `#q` wrapped in `<div class="search-wrap">` with a sibling `<span class="search-caret" aria-hidden="true">` — the signature-motif #2 block caret that blinks (`caret-blink`, Task 1 CSS) while the field is empty and disappears once text is entered; off under `prefers-reduced-motion`.
- A global `keydown` listener that focuses `document.getElementById('q')` on `/` (skipped when focus is in an INPUT/TEXTAREA/SELECT) and on ⌘K/Ctrl-K (always, `preventDefault`).

> Note on "tabular counts": the data model gives a browse card no per-item number (live per-item view counts are the leaderboard's Trending job, Task 5/6, not browse). So the page's tabular counts live in the category legend; cards get the mono `CategoryDot` kicker only. This is deliberate — no fabricated per-card number.

---

- [ ] **Step 1 — Add component imports + build the legend data (frontmatter).** In `site/src/pages/index.astro`, replace:
  ```
  import Base from '../layouts/Base.astro';
  import { getItems } from '../lib/content.js';
  const base = import.meta.env.BASE_URL.replace(/\/$/, '');
  const items = getItems();
  const allTags = [...new Set(items.flatMap(i => i.bundles))].sort();
  ```
  with:
  ```
  import Base from '../layouts/Base.astro';
  import Breadcrumb from '../components/Breadcrumb.astro';
  import CategoryDot from '../components/CategoryDot.astro';
  import { getItems } from '../lib/content.js';
  const base = import.meta.env.BASE_URL.replace(/\/$/, '');
  const items = getItems();
  const allTags = [...new Set(items.flatMap(i => i.bundles))].sort();
  const byCat = {};
  for (const i of items) byCat[i.category] = (byCat[i.category] ?? 0) + 1;
  const legend = Object.entries(byCat).sort((a, b) => a[0].localeCompare(b[0]));
  ```

- [ ] **Step 2 — Add breadcrumb + category legend, hint the `/` shortcut in the placeholder.** Replace:
  ```
    <main>
      <header class="hero">
        <h1>loadout</h1>
        <p>Browse and remix Claude Code setups.</p>
      </header>

      <input id="q" class="search" type="search" placeholder="Search setups…" />
  ```
  with:
  ```
    <main>
      <Breadcrumb segments={[{ label: 'browse' }]} />
      <header class="hero">
        <h1>loadout</h1>
        <p>Browse and remix Claude Code setups.</p>
      </header>

      <div class="legend">
        {legend.map(([cat, n]) => (
          <span class="legend-item"><CategoryDot category={cat} /><b>{n}</b></span>
        ))}
      </div>

      <div class="search-wrap">
        <input id="q" class="search" type="search" placeholder="Search setups…  ·  press /" />
        <span class="search-caret" aria-hidden="true"></span>
      </div>
  ```
  (The `.search-caret` is the immediate next sibling of `#q` so Task 1's `.search:placeholder-shown + .search-caret` rule can show it while the field is empty — signature motif #2. `#q`'s id/behavior are unchanged, so the filter script's `document.getElementById('q')` still resolves.)

- [ ] **Step 3 — Swap each card's plain category kicker for `CategoryDot`.** Replace:
  ```
            <a href={`${base}${i.url}`}>
              <span class="cat">{i.category}</span>
              <h3>{i.name}</h3>
              <span class="by">@{i.handle}</span>
            </a>
  ```
  with:
  ```
            <a href={`${base}${i.url}`}>
              <CategoryDot category={i.category} />
              <h3>{i.name}</h3>
              <span class="by">@{i.handle}</span>
            </a>
  ```
  (The `<li class="card" data-name … data-cat … data-tags …>` wrapper is left exactly as-is so the existing DOM filter keeps working.)

- [ ] **Step 4 — Add the scoped legend layout (only new CSS; does not touch `styles.css`).** Replace:
  ```
      <p class="muted" id="empty" hidden>No setups match.</p>
    </main>

    <script is:inline>
  ```
  with:
  ```
      <p class="muted" id="empty" hidden>No setups match.</p>
    </main>

    <style>
      .legend { display:flex; flex-wrap:wrap; gap:.5rem 1.1rem; margin:.4rem 0 1.3rem;
        font-family:var(--mono); font-size:.8rem; }
      .legend-item { display:inline-flex; align-items:center; gap:.35rem; }
      .legend-item b { font-weight:600; color:var(--text); font-variant-numeric:tabular-nums; }
    </style>

    <script is:inline>
  ```

- [ ] **Step 5 — Append the `/` + ⌘K focus handler to the existing inline script (reuses the `q` it already grabs).** Replace:
  ```
        empty.hidden = shown !== 0;
      }
    </script>
  ```
  with:
  ```
        empty.hidden = shown !== 0;
      }
      // '/' and ⌘K / Ctrl-K focus the search: ⌘K always; '/' unless already typing.
      document.addEventListener('keydown', e => {
        const cmdK = (e.key === 'k' || e.key === 'K') && (e.metaKey || e.ctrlKey);
        const tag = (document.activeElement && document.activeElement.tagName) || '';
        const slash = e.key === '/' && !/^(INPUT|TEXTAREA|SELECT)$/.test(tag);
        if (cmdK || slash) { e.preventDefault(); q.focus(); }
      });
    </script>
  ```

- [ ] **Step 6 — Build and assert the static output (no node:test applies).** Run:
  ```
  npm --prefix /Users/akbarsha/Documents/code/loadout/site run build
  ```
  Expect exit 0 and the browse route in the build log. Then confirm the restyle reached the HTML (base is a URL prefix, so the browse page is `dist/index.html`):
  ```
  f=$(find /Users/akbarsha/Documents/code/loadout/site/dist -maxdepth 2 -name index.html | head -1)
  grep -c 'class="crumb"'  "$f"   # expect 1  (breadcrumb rendered)
  grep -c 'class="legend"' "$f"   # expect 1  (legend container)
  grep -o 'class="catdot"' "$f" | wc -l   # expect 5 (legend) + one per card, i.e. > 5
  grep -c 'id="q"' "$f"           # expect 1  (search input preserved)
  grep -c 'search-caret'   "$f"   # expect 1  (empty-search block caret markup landed)
  ```
  If any count is 0/absent, the corresponding edit didn't land — fix before proceeding.

- [ ] **Step 7 — Playwright drive the focus behavior against the preview build.** Start the preview server in the background and note the printed URL (`astro preview` serves at the base, e.g. `http://localhost:4321/loadout/`):
  ```
  npm --prefix /Users/akbarsha/Documents/code/loadout/site run preview
  ```
  (run in background). Then, using the Playwright MCP tools:
  1. `browser_navigate` → the printed preview URL.
  2. `browser_evaluate` (DOM present):
     ```js
     () => ({
       crumbText: document.querySelector('nav.crumb')?.textContent.replace(/\s+/g,' ').trim(),
       legendDots: document.querySelectorAll('.legend .catdot').length,
       cardDots: document.querySelectorAll('#cards .card .catdot').length,
       hasQ: !!document.getElementById('q'),
       searchCaret: (() => { const c = document.querySelector('.search-wrap .search-caret');
         return !!c && getComputedStyle(c).animationName === 'caret-blink'; })(),
     })
     ```
     Expect `crumbText` contains `loadout ▸ browse`, `legendDots === 5`, `cardDots > 0`, `hasQ === true`, `searchCaret === true` (the empty-search block caret exists and blinks; under `prefers-reduced-motion` its `animationName` is `none`). Optionally type into `#q` and re-check `getComputedStyle(caret, null).opacity` drops (the `:placeholder-shown` rule no longer matches once the field has text).
  3. `browser_evaluate` (`/` focuses from page body, and is prevented there):
     ```js
     () => {
       if (document.activeElement) document.activeElement.blur();
       const ev = new KeyboardEvent('keydown', { key: '/', bubbles: true, cancelable: true });
       document.dispatchEvent(ev);
       return { id: document.activeElement?.id, prevented: ev.defaultPrevented };
     }
     ```
     Expect `{ id: 'q', prevented: true }`.
  4. `browser_evaluate` (`/` NOT intercepted while typing in a field → it types normally):
     ```js
     () => {
       const q = document.getElementById('q');
       q.value = ''; q.focus();
       const ev = new KeyboardEvent('keydown', { key: '/', bubbles: true, cancelable: true });
       q.dispatchEvent(ev);
       return { id: document.activeElement?.id, prevented: ev.defaultPrevented };
     }
     ```
     Expect `{ id: 'q', prevented: false }` (focus stayed in `#q`, default not prevented → the `/` types into the field, not swallowed). Confirm the real keystroke inserts by `browser_type` into `#q` the text `/` and asserting via `browser_evaluate` `document.getElementById('q').value === '/'`.
  5. `browser_evaluate` (⌘K and Ctrl-K both focus `#q` from body):
     ```js
     () => {
       if (document.activeElement) document.activeElement.blur();
       const m = new KeyboardEvent('keydown', { key: 'k', metaKey: true, bubbles: true, cancelable: true });
       document.dispatchEvent(m);
       const metaOk = document.activeElement?.id === 'q';
       document.activeElement.blur();
       const c = new KeyboardEvent('keydown', { key: 'k', ctrlKey: true, bubbles: true, cancelable: true });
       document.dispatchEvent(c);
       return { metaOk, ctrlOk: document.activeElement?.id === 'q', prevented: m.defaultPrevented };
     }
     ```
     Expect `{ metaOk: true, ctrlOk: true, prevented: true }`.
  6. `browser_take_screenshot` with `#q` focused (for the amber `:focus-visible` ring from Task 1) as a visual record, then `browser_close` and stop the background preview. All five expectations must hold.

- [ ] **Step 8 — Commit.** (No AI co-author trailer, per repo rule.)
  ```
  git -C /Users/akbarsha/Documents/code/loadout add site/src/pages/index.astro
  git -C /Users/akbarsha/Documents/code/loadout commit -m "feat(site): restyle browse — breadcrumb, category legend, category-dot cards, / and ⌘K search focus"
  ```

**Signature motif #2 (empty-search block caret):** implemented here — `#q` is wrapped in `<div class="search-wrap">` with a sibling `<span class="search-caret" aria-hidden="true">` that blinks (Task 1's `caret-blink`) while the field is empty (`:placeholder-shown`) and hides once text is entered. This is the second half of the "one block caret" motif — the wordmark caret is Task 1's job. Task 1 owns the CSS (`.search-wrap`/`.search-caret`, off under `prefers-reduced-motion`); this task only adds the wrapper markup. The amber `:focus-visible` ring still stacks with it as the focus affordance.

**Deliberate skips (ponytail):** no per-card numeric count — none exists in the data model; per-item live counts belong to the leaderboard Trending board. Legend CSS is a scoped `<style>` (3 rules) rather than an edit to `styles.css`, keeping Task 1 as the single source of the token system.

---

### Task 8: Detail restyle — profile manifest, item sans prose + CategoryDot, compare mono block (all with Breadcrumb; renderMarkdown untouched)

Restyle the three detail routes onto the Statusline system: swap the `← back` links for the command-path `Breadcrumb`, render the profile Catalog as `RankedRow` manifest rows, replace the bare `<span class="cat">` markers with `CategoryDot`, and keep the item body rendering through the existing `renderMarkdown` into `.prose` (which Task 1 styles as sans, ~66ch). Compare keeps its checkbox/remix behavior verbatim; only the marker and breadcrumb change.

This area touches only Astro page templates and reuses components/CSS from Tasks 1 & 3. A node:test would only assert on already-tested helpers (`renderMarkdown`, `getContributors`), so no new unit test applies here — verification is `npm run build` (route compiles, no errors) + `npm test` (existing suite stays green, proves imports resolve) + a Playwright drive against `npm run preview`. This is stated deliberately per the plan rules.

**Files**

- Modify: `site/src/pages/@[handle].astro` (full rewrite, current lines 1-45)
- Modify: `site/src/pages/@[handle]/[cat]/[item].astro` (full rewrite, current lines 1-44)
- Modify: `site/src/pages/compare.astro` (rewrite frontmatter + `<main>`, lines 1-32; keep the `<script is:inline>` at lines 34-42 byte-for-byte)

**Interfaces**

Consumes (all names verbatim from the shared contract, delivered by Tasks 1-3):
- `Breadcrumb.astro` — `Props: { segments: { label: string, href?: string | null }[] }`; always prepends the root `loadout` link. Callers pass hrefs already base-prefixed.
- `CategoryDot.astro` — `Props: { category: string, label?: string }`; keys `config/hooks/mcp/plugins/skills`, neutral fallback.
- `RankedRow.astro` — root `<li class="rrow">`, must sit inside `<ol class="ranked">`. Uses `{ category, name (required), href }` only here (no rank/count/meter).
- `SocialBar.astro` — reused unchanged (`shareTitle`, optional `copyText`).
- `content.js` — `getContributors()`, `getItems()`, `getTombstones()`, `renderMarkdown()`, `safeLinkUrl()` (all unchanged; the XSS boundary is not touched).

Produces: no new exports. DOM contracts preserved so `social.js` keeps working — item page keeps `.prose` + `SocialBar`'s `[data-count]`/`[data-share]`/`[data-copy-setup]`; compare keeps `.pick[data-line]` and `#out.remix`. Item `category` values are the real dir keys (plural: `config/hooks/mcp/plugins/skills`).

---

- [ ] **Step 8.1 — Rewrite the profile page** (`site/src/pages/@[handle].astro`). Replace `← browse` with the breadcrumb and the Catalog card grid with a `RankedRow` manifest. Keep bio (plain `<p>` = sans by body default), links, tags, and Bundles as-is (they pick up Task 1's restyled `.card`/`.chip`/`.grid`). Full file:

```astro
---
import Base from '../layouts/Base.astro';
import { getContributors } from '../lib/content.js';
import SocialBar from '../components/SocialBar.astro';
import Breadcrumb from '../components/Breadcrumb.astro';
import RankedRow from '../components/RankedRow.astro';

export function getStaticPaths() {
  return getContributors().map(c => ({ params: { handle: c.handle }, props: { c } }));
}
const { c } = Astro.props;
const base = import.meta.env.BASE_URL.replace(/\/$/, '');
---
<Base title={c.displayName}>
  <main>
    <Breadcrumb segments={[{ label: '@' + c.handle }]} />
    <h1>{c.displayName} <span class="by">@{c.handle}</span></h1>
    <SocialBar shareTitle={c.displayName} />
    <p>{c.bio}</p>
    <ul class="links">
      {c.links.map(l => <li><a href={l.url} rel="noopener noreferrer">{l.label}</a></li>)}
    </ul>
    <div class="tags">{c.tags.map(t => <span class="chip">{t}</span>)}</div>

    {c.bundles.length > 0 && (
      <>
        <h2>Bundles</h2>
        <ul class="grid">
          {c.bundles.map(b => (
            <li class="card"><h3>{b.name}</h3><p class="muted">{b.description}</p></li>
          ))}
        </ul>
      </>
    )}

    <h2>Catalog</h2>
    <ol class="ranked">
      {c.items.map(i => (
        <RankedRow category={i.category} name={i.name} href={base + i.url} />
      ))}
    </ol>
  </main>
</Base>
```

- [ ] **Step 8.2 — Rewrite the item page** (`site/src/pages/@[handle]/[cat]/[item].astro`). `getStaticPaths` is unchanged. Add the two-segment breadcrumb (works for live and tombstone since both provide `handle`/`cat`/`item` params), swap the `.cat` span for `CategoryDot`, keep `renderMarkdown` → `.prose` (sans) and `SocialBar` exactly. Rename the `item` param to `name` to avoid clashing with the `item` prop. Full file:

```astro
---
import Base from '../../../layouts/Base.astro';
import { getItems, getTombstones, renderMarkdown, safeLinkUrl } from '../../../lib/content.js';
import SocialBar from '../../../components/SocialBar.astro';
import Breadcrumb from '../../../components/Breadcrumb.astro';
import CategoryDot from '../../../components/CategoryDot.astro';

export function getStaticPaths() {
  const live = getItems().map(i => ({
    params: { handle: i.handle, cat: i.category, item: i.name },
    props: { item: i, tomb: null },
  }));
  const dead = getTombstones().map(t => {
    const [cat, item] = t.id.split('/');
    return { params: { handle: t.handle, cat, item }, props: { item: null, tomb: t } };
  });
  return [...live, ...dead];
}

const { item, tomb } = Astro.props;
const base = import.meta.env.BASE_URL.replace(/\/$/, '');
const { handle, cat, item: name } = Astro.params;
const src = item && safeLinkUrl(item.sourceUrl);
const bodyHtml = item ? renderMarkdown(item.body) : '';
const crumbs = [
  { label: '@' + handle, href: base + '/@' + handle },
  { label: cat + '/' + name },
];
---
<Base title={item ? item.name : 'Removed'}>
  <main>
    <Breadcrumb segments={crumbs} />
    {tomb ? (
      <section class="tombstone">
        <h1>{name} was removed</h1>
        <p>{tomb.reason}</p>
        {tomb.replacedBy && (
          <p>Replaced by <a href={base + `/@${tomb.handle}/${tomb.replacedBy}`}>{tomb.replacedBy}</a>.</p>
        )}
      </section>
    ) : (
      <article>
        <CategoryDot category={item.category} />
        <h1>{item.name}</h1>
        {src && <p><a href={src} rel="noopener noreferrer">source ↗</a></p>}
        <SocialBar shareTitle={item.name} copyText={item.body} />
        <div class="prose" set:html={bodyHtml} />
      </article>
    )}
  </main>
</Base>
```

- [ ] **Step 8.3 — Rewrite compare** (`site/src/pages/compare.astro`). Swap `← browse` for the breadcrumb and the `.cat` span for `CategoryDot`. Preserve `installLine` verbatim — the `i.category === 'plugin'` branch predates this work (catalog dirs are plural `plugins`, so it never fires); "keep existing behavior" means do NOT touch it. Keep `.grid`/`.card`/`.pick[data-line]`/`#out.remix` and the `<script is:inline>` byte-for-byte. Full file:

```astro
---
import Base from '../layouts/Base.astro';
import { getItems } from '../lib/content.js';
import SocialBar from '../components/SocialBar.astro';
import Breadcrumb from '../components/Breadcrumb.astro';
import CategoryDot from '../components/CategoryDot.astro';
const base = import.meta.env.BASE_URL.replace(/\/$/, '');
const items = getItems();
// install line: prefer plugin marketplace form; fall back to a doc pointer
function installLine(i) {
  if (i.category === 'plugin' && i.sourceUrl?.startsWith('https://github.com/'))
    return `/plugin marketplace add ${i.sourceUrl.replace('https://github.com/', '')}`;
  return `# ${i.category}: ${i.name} — see ${base}${i.url}`;
}
---
<Base title="Compare & remix">
  <main>
    <Breadcrumb segments={[{ label: 'compare' }]} />
    <h1>Compare &amp; remix</h1>
    <p class="muted">Select items to assemble a combined install block.</p>
    <SocialBar shareTitle="loadout comparison" />
    <ul class="grid">
      {items.map(i => (
        <li class="card">
          <label>
            <input type="checkbox" class="pick" data-line={installLine(i)} />
            <CategoryDot category={i.category} /> {i.name} <span class="by">@{i.handle}</span>
          </label>
        </li>
      ))}
    </ul>
    <h2>Remix</h2>
    <pre id="out" class="remix">Select items above…</pre>
  </main>

  <script is:inline>
    const out = document.getElementById('out');
    const picks = [...document.querySelectorAll('.pick')];
    for (const p of picks) p.addEventListener('change', render);
    function render() {
      const lines = picks.filter(p => p.checked).map(p => p.dataset.line);
      out.textContent = lines.length ? lines.join('\n') : 'Select items above…';
    }
  </script>
</Base>
```

- [ ] **Step 8.4 — Build (compile check, replaces a unit test)**. Run from `site/`:

```bash
cd /Users/akbarsha/Documents/code/loadout/site && npm run build
```

Expect exit 0 with no errors. Confirm the three routes are in the output: `/@iamakbarsha1`, `/@iamakbarsha1/skills/whetstone`, `/compare`. If Astro reports "Breadcrumb/CategoryDot/RankedRow is not exported", Tasks 1/3 are incomplete — stop and fix those before continuing (do not stub components here).

- [ ] **Step 8.5 — Existing suite stays green**. Run:

```bash
cd /Users/akbarsha/Documents/code/loadout/site && npm test
```

Expect the current `sanitize.test.mjs` + `social.test.mjs` (+ `content.test.mjs` + `trending.test.mjs` from Tasks 2/6) to pass (this area adds no new test; a passing run proves the page imports still resolve and the XSS boundary is untouched).

- [ ] **Step 8.6 — Playwright drive against the built site**. Serve the build and drive the three routes:

```bash
cd /Users/akbarsha/Documents/code/loadout/site && npm run preview -- --port 4321
```

(run in background; base path is `/loadout`, so root is `http://localhost:4321/loadout/`). Then, using the Playwright MCP tools:
  1. `mcp__playwright__browser_navigate` → `http://localhost:4321/loadout/@iamakbarsha1`; `mcp__playwright__browser_snapshot` — assert the breadcrumb reads `loadout ▸ @iamakbarsha1` (root is a link to `/loadout/`), the Catalog is an `<ol class="ranked">` of `RankedRow`s each showing a category dot + label + item name linking to `/loadout/@iamakbarsha1/<cat>/<name>`.
  2. `browser_navigate` → `http://localhost:4321/loadout/@iamakbarsha1/skills/whetstone`; snapshot — breadcrumb `loadout ▸ @iamakbarsha1 ▸ skills/whetstone`, a `skills` CategoryDot, the `.prose` block shows the `## Why I use it` and `## Install` markdown rendered as sans prose, and the SocialBar `Share` button is present.
  3. `browser_navigate` → `http://localhost:4321/loadout/compare`; snapshot — breadcrumb `loadout ▸ compare`, checkbox rows each with a CategoryDot. Then `mcp__playwright__browser_evaluate` to check two `.pick` boxes and dispatch `change`, and assert `#out.remix` textContent becomes the two `data-line` values joined by a newline (remix behavior intact).
  4. `mcp__playwright__browser_console_messages` on each page — assert zero error-level messages.

Stop the background preview when done.

- [ ] **Step 8.7 — Commit**:

```bash
cd /Users/akbarsha/Documents/code/loadout && git add site/src/pages/@\[handle\].astro 'site/src/pages/@[handle]/[cat]/[item].astro' site/src/pages/compare.astro && git commit -m "feat(site): restyle profile, item, compare onto Statusline (breadcrumb, CategoryDot, RankedRow manifest)"
```

---

## Plan complete

All 8 tasks span 3 parts: **[PART1](./2026-08-11-loadout-terminal-redesign-PART1.md)** (Tasks 1–3, primitives) → **[PART2](./2026-08-11-loadout-terminal-redesign-PART2.md)** (Tasks 4–6, new pages + trending JS) → **PART3** (Tasks 7–8, restyles). Shared constraints/interfaces live in the **[index](./2026-08-11-loadout-terminal-redesign.md)**. Final state: 18 build routes (16 + `/contributors` + `/leaderboard`), `npm test` green (`sanitize` + `social` + `content` + `trending` suites), `renderMarkdown()` XSS boundary untouched.
