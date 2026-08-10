# Phase 6 — Astro Static Site Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Render the `contributors/` catalog as a static GitHub Pages site — profiles, browse/search/tag-filter, per-item pages with sanitized markdown, compare/remix, tombstones — deployed via a Pages workflow. No SSR, no runtime.

**Architecture:** Astro static-output project in `site/`. A build-time content loader reads `../contributors` with `fs` + `gray-matter`, and renders all community markdown through one `renderMarkdown()` (markdown-it, `html:false`) — the single stored-XSS boundary. Two vanilla `<script>` islands (search/filter, compare/remix); everything else is static HTML.

**Tech Stack:** Astro 5, gray-matter, markdown-it, Node 20, plain CSS, node built-in test runner.

## Global Constraints

- Astro **static output** only — no adapter, no SSR/ISR/edge/serverless.
- Only new npm deps: `astro`, `gray-matter`, `markdown-it`. No search lib, no CSS framework, no React.
- `astro.config.mjs`: `site: 'https://iamakbarsha1.github.io'`, `base: '/loadout'`.
- **Sanitization rule:** `set:html` is fed ONLY the output of `renderMarkdown()`. Every other value uses `{expr}` interpolation (Astro auto-escapes). Never `set:html` a plain-text or frontmatter field.
- Internal links prefix `import.meta.env.BASE_URL` (base is `/loadout`).
- Node 20 in CI. Project root for all npm commands: `site/`.
- Contributor data is read-only input; the site never writes to `contributors/`.

---

### Task 1: Scaffold Astro project in `site/`

**Files:**
- Create: `site/package.json`
- Create: `site/astro.config.mjs`
- Create: `site/src/layouts/Base.astro`
- Create: `site/src/pages/index.astro` (placeholder, replaced in Task 3)
- Create: `site/.gitignore`
- Modify: `.gitignore` (repo root — ignore `site/node_modules`, `site/dist`)

**Interfaces:**
- Produces: a buildable Astro project; `Base.astro` accepting `{ title }` prop + default `<slot />`.

- [ ] **Step 1: Create `site/package.json`**

```json
{
  "name": "loadout-site",
  "private": true,
  "type": "module",
  "scripts": {
    "dev": "astro dev",
    "build": "astro build",
    "preview": "astro preview",
    "test": "node --test test/"
  },
  "dependencies": {
    "astro": "^5.0.0",
    "gray-matter": "^4.0.3",
    "markdown-it": "^14.0.0"
  }
}
```

- [ ] **Step 2: Create `site/astro.config.mjs`**

```js
import { defineConfig } from 'astro/config';

export default defineConfig({
  site: 'https://iamakbarsha1.github.io',
  base: '/loadout',
});
```

- [ ] **Step 3: Create `site/src/layouts/Base.astro`**

```astro
---
const { title } = Astro.props;
const base = import.meta.env.BASE_URL;
---
<!doctype html>
<html lang="en">
  <head>
    <meta charset="utf-8" />
    <meta name="viewport" content="width=device-width, initial-scale=1" />
    <title>{title ? `${title} · loadout` : 'loadout'}</title>
    <link rel="stylesheet" href={`${base}styles.css`} />
    <!-- GoatCounter: replace CODE once registered -->
    <script
      data-goatcounter="https://CODE.goatcounter.com/count"
      async src="//gc.zgo.at/count.js"></script>
  </head>
  <body>
    <slot />
  </body>
</html>
```

- [ ] **Step 4: Create placeholder `site/src/pages/index.astro`**

```astro
---
import Base from '../layouts/Base.astro';
---
<Base title="Home"><main><h1>loadout</h1></main></Base>
```

- [ ] **Step 5: Create `site/.gitignore`**

```
node_modules/
dist/
.astro/
```

- [ ] **Step 6: Add root `.gitignore` entries**

Append to repo-root `.gitignore`:

```
site/node_modules/
site/dist/
site/.astro/
```

- [ ] **Step 7: Install and build**

Run: `cd site && npm install && npm run build`
Expected: build succeeds, `site/dist/index.html` exists.

- [ ] **Step 8: Commit**

```bash
git add site/package.json site/package-lock.json site/astro.config.mjs site/src site/.gitignore .gitignore
git commit -m "feat(site): scaffold Astro project for Phase 6"
```

---

### Task 2: Content loader + sanitization boundary (TDD)

This is the security-critical unit. Test-drive `renderMarkdown()` and `safeLinkUrl()` first.

**Files:**
- Create: `site/src/lib/content.js`
- Create: `site/test/sanitize.test.mjs`

**Interfaces:**
- Produces (all imported by pages in later tasks):
  - `renderMarkdown(md: string): string` — sanitized HTML (markdown-it `html:false`).
  - `safeLinkUrl(url: string): string | null` — returns url if scheme is http/https, else null.
  - `getContributors(): Contributor[]` where `Contributor = { handle, displayName, bio, links: {label,url}[], tags: string[], bundles: Bundle[], items: Item[], tombstones: Tombstone[] }`.
  - `Item = { handle, category, name, sourceUrl, bundles: string[], body: string, url: string }` (`url` is base-relative, e.g. `/@h/plugins/ponytail`, WITHOUT the `/loadout` base prefix — pages add `import.meta.env.BASE_URL`).
  - `Bundle = { handle, name, description, plugins: any[], hooks: any[], config: any[] }`.
  - `Tombstone = { handle, id, reason, replacedBy, url }` (`id` = `"<cat>/<name>"`).
  - `getItems()`, `getBundles()`, `getTombstones()` — flat arrays across all contributors.
  - `buildSearchIndex(): {name,category,handle,tags,url,blurb}[]`.

- [ ] **Step 1: Write the failing sanitization test**

```js
// site/test/sanitize.test.mjs
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { renderMarkdown, safeLinkUrl } from '../src/lib/content.js';

test('raw script tags are escaped, not rendered', () => {
  const html = renderMarkdown('hi <script>alert(1)</script> bye');
  assert.ok(!html.includes('<script>'), 'must not emit a live <script> tag');
  assert.ok(html.includes('&lt;script&gt;'), 'script must be escaped to text');
});

test('javascript: link href is dropped', () => {
  const html = renderMarkdown('[x](javascript:alert(1))');
  assert.ok(!html.includes('javascript:'), 'javascript: href must be blocked');
});

test('normal http link and markdown still render', () => {
  const html = renderMarkdown('[gh](https://example.com) **bold**');
  assert.ok(html.includes('href="https://example.com"'));
  assert.ok(html.includes('<strong>bold</strong>'));
});

test('safeLinkUrl allows http/https only', () => {
  assert.equal(safeLinkUrl('https://a.com'), 'https://a.com');
  assert.equal(safeLinkUrl('http://a.com'), 'http://a.com');
  assert.equal(safeLinkUrl('javascript:alert(1)'), null);
  assert.equal(safeLinkUrl('data:text/html,x'), null);
  assert.equal(safeLinkUrl('mailto:a@b.com'), null);
});
```

- [ ] **Step 2: Run test to verify it fails**

Run: `cd site && node --test test/sanitize.test.mjs`
Expected: FAIL — `renderMarkdown` / `safeLinkUrl` not exported.

- [ ] **Step 3: Implement `content.js`**

```js
// site/src/lib/content.js
import { readFileSync, readdirSync, existsSync } from 'node:fs';
import { join, dirname } from 'node:path';
import { fileURLToPath } from 'node:url';
import matter from 'gray-matter';
import MarkdownIt from 'markdown-it';

const ROOT = join(dirname(fileURLToPath(import.meta.url)), '../../..');
const CONTRIB = join(ROOT, 'contributors');

// html:false escapes raw HTML; default validateLink blocks javascript:/vbscript:/data:
const md = new MarkdownIt({ html: false, linkify: true, breaks: false });

export function renderMarkdown(src) {
  return md.render(src ?? '');
}

export function safeLinkUrl(url) {
  try {
    const u = new URL(url, 'https://x.invalid');
    return (u.protocol === 'http:' || u.protocol === 'https:') ? url : null;
  } catch {
    return null;
  }
}

function readJSON(p) { return JSON.parse(readFileSync(p, 'utf8')); }
function dirs(p) {
  return existsSync(p)
    ? readdirSync(p, { withFileTypes: true }).filter(d => d.isDirectory()).map(d => d.name)
    : [];
}

export function getContributors() {
  return dirs(CONTRIB).map(handle => {
    const base = join(CONTRIB, handle);
    const profile = readJSON(join(base, 'profile.json'));

    const bundlesDir = join(base, 'bundles');
    const bundles = existsSync(bundlesDir)
      ? readdirSync(bundlesDir).filter(f => f.endsWith('.json'))
          .map(f => ({ handle, ...readJSON(join(bundlesDir, f)) }))
      : [];

    const items = [];
    const catDir = join(base, 'catalog');
    for (const cat of dirs(catDir)) {
      for (const name of dirs(join(catDir, cat))) {
        const file = join(catDir, cat, name, 'item.md');
        if (!existsSync(file)) continue;
        const { data, content } = matter(readFileSync(file, 'utf8'));
        items.push({
          handle, category: cat, name,
          sourceUrl: data['source-url'] ?? null,
          bundles: data.bundles ?? [],
          body: content,
          url: `/@${handle}/${cat}/${name}`,
        });
      }
    }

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
  });
}

export const getItems = () => getContributors().flatMap(c => c.items);
export const getBundles = () => getContributors().flatMap(c => c.bundles);
export const getTombstones = () => getContributors().flatMap(c => c.tombstones);

export function buildSearchIndex() {
  return getItems().map(i => ({
    name: i.name, category: i.category, handle: i.handle,
    tags: i.bundles, url: i.url,
    blurb: i.body.replace(/[#*`_>\-]/g, '').replace(/\s+/g, ' ').trim().slice(0, 140),
  }));
}
```

- [ ] **Step 4: Run test to verify it passes**

Run: `cd site && node --test test/sanitize.test.mjs`
Expected: PASS (4 tests).

- [ ] **Step 5: Commit**

```bash
git add site/src/lib/content.js site/test/sanitize.test.mjs
git commit -m "feat(site): content loader + sanitized markdown boundary"
```

---

### Task 3: Index page — browse + search + tag filter island

**Files:**
- Modify: `site/src/pages/index.astro`
- Create: `site/public/search-index.json` is generated at build — instead emit via an endpoint (below)
- Create: `site/src/pages/search-index.json.js` (static endpoint emitting the index)

**Interfaces:**
- Consumes: `getItems()`, `getContributors()`, `buildSearchIndex()`.
- Produces: `/search-index.json` static file; index page with a `<script>` filter island.

- [ ] **Step 1: Create the search-index endpoint**

```js
// site/src/pages/search-index.json.js
import { buildSearchIndex } from '../lib/content.js';
export function GET() {
  return new Response(JSON.stringify(buildSearchIndex()), {
    headers: { 'content-type': 'application/json' },
  });
}
```

- [ ] **Step 2: Write the index page with an inline vanilla-JS filter island**

```astro
---
// site/src/pages/index.astro
import Base from '../layouts/Base.astro';
import { getItems } from '../lib/content.js';
const base = import.meta.env.BASE_URL;
const items = getItems();
const allTags = [...new Set(items.flatMap(i => i.bundles))].sort();
---
<Base title="Browse">
  <main>
    <header class="hero">
      <h1>loadout</h1>
      <p>Browse and remix Claude Code setups.</p>
    </header>

    <input id="q" class="search" type="search" placeholder="Search setups…" />
    <div class="tags" id="tagbar">
      {allTags.map(t => <button class="chip" data-tag={t}>{t}</button>)}
    </div>

    <ul class="grid" id="cards">
      {items.map(i => (
        <li class="card" data-name={i.name.toLowerCase()}
            data-cat={i.category} data-tags={i.bundles.join(' ')}>
          <a href={`${base.replace(/\/$/, '')}${i.url}`}>
            <span class="cat">{i.category}</span>
            <h3>{i.name}</h3>
            <span class="by">@{i.handle}</span>
          </a>
        </li>
      ))}
    </ul>
  </main>

  <script is:inline>
    const q = document.getElementById('q');
    const cards = [...document.querySelectorAll('#cards .card')];
    const active = new Set();
    document.getElementById('tagbar').addEventListener('click', e => {
      const b = e.target.closest('.chip'); if (!b) return;
      const t = b.dataset.tag;
      active.has(t) ? active.delete(t) : active.add(t);
      b.classList.toggle('on'); apply();
    });
    q.addEventListener('input', apply);
    function apply() {
      const term = q.value.trim().toLowerCase();
      for (const c of cards) {
        const tags = c.dataset.tags.split(' ');
        const okTerm = !term || c.dataset.name.includes(term) || c.dataset.cat.includes(term);
        const okTags = active.size === 0 || [...active].every(t => tags.includes(t));
        c.style.display = (okTerm && okTags) ? '' : 'none';
      }
    }
  </script>
</Base>
```

- [ ] **Step 3: Build and verify**

Run: `cd site && npm run build`
Expected: build succeeds; `site/dist/search-index.json` and `site/dist/index.html` exist; index HTML lists all catalog items.

- [ ] **Step 4: Commit**

```bash
git add site/src/pages/index.astro site/src/pages/search-index.json.js
git commit -m "feat(site): browse index with search + tag filter island"
```

---

### Task 4: Profile pages

**Files:**
- Create: `site/src/pages/@[handle].astro`

**Interfaces:**
- Consumes: `getContributors()`, `safeLinkUrl()`.
- Produces: `/@<handle>` per contributor.

- [ ] **Step 1: Write the profile page**

```astro
---
// site/src/pages/@[handle].astro
import Base from '../layouts/Base.astro';
import { getContributors } from '../lib/content.js';

export function getStaticPaths() {
  return getContributors().map(c => ({ params: { handle: c.handle }, props: { c } }));
}
const { c } = Astro.props;
const base = import.meta.env.BASE_URL.replace(/\/$/, '');
---
<Base title={c.displayName}>
  <main>
    <a class="back" href={base + '/'}>← browse</a>
    <h1>{c.displayName} <span class="by">@{c.handle}</span></h1>
    <p>{c.bio}</p>
    <ul class="links">
      {c.links.map(l => <li><a href={l.url} rel="noopener noreferrer">{l.label}</a></li>)}
    </ul>
    <div class="tags">{c.tags.map(t => <span class="chip">{t}</span>)}</div>

    <h2>Bundles</h2>
    <ul class="grid">
      {c.bundles.map(b => (
        <li class="card"><h3>{b.name}</h3><p>{b.description}</p></li>
      ))}
    </ul>

    <h2>Catalog</h2>
    <ul class="grid">
      {c.items.map(i => (
        <li class="card">
          <a href={base + i.url}>
            <span class="cat">{i.category}</span><h3>{i.name}</h3>
          </a>
        </li>
      ))}
    </ul>
  </main>
</Base>
```

- [ ] **Step 2: Build and verify**

Run: `cd site && npm run build`
Expected: `site/dist/@iamakbarsha1/index.html` exists and shows bio, links, bundles, catalog.

- [ ] **Step 3: Commit**

```bash
git add "site/src/pages/@[handle].astro"
git commit -m "feat(site): contributor profile pages"
```

---

### Task 5: Item detail pages + tombstones

**Files:**
- Create: `site/src/pages/@[handle]/[cat]/[item].astro`

**Interfaces:**
- Consumes: `getContributors()`, `getItems()`, `getTombstones()`, `renderMarkdown()`, `safeLinkUrl()`.
- Produces: `/@<handle>/<cat>/<item>` for live items AND tombstoned ids.

- [ ] **Step 1: Write the item page (live + tombstone variants)**

```astro
---
// site/src/pages/@[handle]/[cat]/[item].astro
import Base from '../../../layouts/Base.astro';
import { getItems, getTombstones, renderMarkdown, safeLinkUrl } from '../../../lib/content.js';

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
const src = item && safeLinkUrl(item.sourceUrl);
const bodyHtml = item ? renderMarkdown(item.body) : '';
---
<Base title={item ? item.name : 'Removed'}>
  <main>
    <a class="back" href={base + `/@${Astro.params.handle}`}>← @{Astro.params.handle}</a>
    {tomb ? (
      <section class="tombstone">
        <h1>{Astro.params.item} was removed</h1>
        <p>{tomb.reason}</p>
        {tomb.replacedBy && (
          <p>Replaced by <a href={base + `/@${tomb.handle}/${tomb.replacedBy}`}>{tomb.replacedBy}</a>.</p>
        )}
      </section>
    ) : (
      <article>
        <span class="cat">{item.category}</span>
        <h1>{item.name}</h1>
        {src && <p><a href={src} rel="noopener noreferrer">source ↗</a></p>}
        <div class="prose" set:html={bodyHtml} />
      </article>
    )}
  </main>
</Base>
```

- [ ] **Step 2: Build and verify sanitization end-to-end**

Run: `cd site && npm run build`
Then confirm a rendered item page escaped any HTML in its prose:
Run: `grep -rl 'class="prose"' site/dist/@iamakbarsha1 | head -1`
Expected: build succeeds; item pages exist; `<div class="prose">` contains rendered markdown, no live injected `<script>`.

- [ ] **Step 3: Commit**

```bash
git add "site/src/pages/@[handle]/[cat]/[item].astro"
git commit -m "feat(site): item detail pages with sanitized markdown + tombstones"
```

---

### Task 6: Compare / remix page

**Files:**
- Create: `site/src/pages/compare.astro`

**Interfaces:**
- Consumes: `getItems()`.
- Produces: `/compare` — select items, get a combined install-command block.

- [ ] **Step 1: Write the compare/remix page + island**

```astro
---
// site/src/pages/compare.astro
import Base from '../layouts/Base.astro';
import { getItems } from '../lib/content.js';
const base = import.meta.env.BASE_URL.replace(/\/$/, '');
const items = getItems();
// install line: prefer source-url plugin form; fall back to a doc link
function installLine(i) {
  if (i.category === 'plugin' && i.sourceUrl?.startsWith('http'))
    return `/plugin marketplace add ${i.sourceUrl.replace('https://github.com/', '')}`;
  return `# ${i.category}: ${i.name} — see ${base}${i.url}`;
}
---
<Base title="Compare & remix">
  <main>
    <a class="back" href={base + '/'}>← browse</a>
    <h1>Compare &amp; remix</h1>
    <p>Select items to assemble a combined install block.</p>
    <ul class="grid">
      {items.map(i => (
        <li class="card">
          <label>
            <input type="checkbox" class="pick" data-line={installLine(i)} />
            <span class="cat">{i.category}</span> {i.name} <span class="by">@{i.handle}</span>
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

- [ ] **Step 2: Build and verify**

Run: `cd site && npm run build`
Expected: `site/dist/compare/index.html` exists with a checkbox per item.

- [ ] **Step 3: Commit**

```bash
git add site/src/pages/compare.astro
git commit -m "feat(site): compare/remix page"
```

---

### Task 7: Visual polish — CSS + nav

**Files:**
- Create: `site/public/styles.css`
- Modify: `site/src/layouts/Base.astro` (add nav header + footer)

**Interfaces:**
- Consumes: nothing new. Purely presentational.

- [ ] **Step 1: Write `site/public/styles.css`**

```css
:root {
  --bg: #0d0f14; --fg: #e6e6e6; --muted: #8a8f98; --card: #161a22;
  --accent: #7c9cff; --chip: #232833; --line: #262b36;
  --mono: ui-monospace, SFMono-Regular, Menlo, monospace;
}
@media (prefers-color-scheme: light) {
  :root { --bg:#f7f8fa; --fg:#1a1d24; --muted:#5b616e; --card:#fff;
          --accent:#3a5bd9; --chip:#eceef3; --line:#e2e5ec; }
}
* { box-sizing: border-box; }
body { margin:0; background:var(--bg); color:var(--fg);
  font: 16px/1.6 system-ui, sans-serif; }
main { max-width: 960px; margin: 0 auto; padding: 1.5rem; }
a { color: var(--accent); text-decoration: none; }
a:hover { text-decoration: underline; }
.hero { padding: 2.5rem 0 1rem; }
.hero h1, h1 { font-family: var(--mono); letter-spacing:-.02em; }
.hero p { color: var(--muted); }
.search { width:100%; padding:.7rem 1rem; margin:.5rem 0 1rem;
  background:var(--card); border:1px solid var(--line); border-radius:10px; color:var(--fg); }
.tags { display:flex; flex-wrap:wrap; gap:.4rem; margin-bottom:1.2rem; }
.chip { font:inherit; font-size:.85rem; padding:.25rem .7rem; border-radius:999px;
  background:var(--chip); color:var(--fg); border:1px solid var(--line); cursor:pointer; }
.chip.on { background:var(--accent); color:#fff; border-color:var(--accent); }
.grid { list-style:none; padding:0; display:grid; gap:1rem;
  grid-template-columns: repeat(auto-fill, minmax(220px,1fr)); }
.card { background:var(--card); border:1px solid var(--line); border-radius:14px;
  padding:1rem; transition:transform .12s, border-color .12s; }
.card:hover { transform:translateY(-2px); border-color:var(--accent); }
.card h3 { margin:.3rem 0; font-family:var(--mono); }
.cat { font-size:.72rem; text-transform:uppercase; letter-spacing:.08em; color:var(--accent); }
.by, .muted { color:var(--muted); font-size:.85rem; }
.prose { border-top:1px solid var(--line); margin-top:1rem; padding-top:1rem; }
.prose pre, .remix { background:var(--card); border:1px solid var(--line);
  border-radius:10px; padding:1rem; overflow:auto; font-family:var(--mono); }
.back { display:inline-block; margin-bottom:1rem; color:var(--muted); }
.tombstone { opacity:.85; } .links { list-style:none; padding:0; display:flex; gap:1rem; }
nav.top { display:flex; gap:1.2rem; padding:1rem 1.5rem; border-bottom:1px solid var(--line);
  font-family:var(--mono); max-width:960px; margin:0 auto; }
footer.bot { max-width:960px; margin:2rem auto; padding:1.5rem; color:var(--muted);
  border-top:1px solid var(--line); font-size:.85rem; }
```

- [ ] **Step 2: Add nav + footer to `Base.astro`**

Inside `<body>`, wrap the slot:

```astro
    <nav class="top">
      <a href={base}>loadout</a>
      <a href={`${base.replace(/\/$/, '')}/compare`}>compare</a>
    </nav>
    <slot />
    <footer class="bot">
      Community Claude Code setups · <a href="https://github.com/iamakbarsha1/loadout">source</a>
    </footer>
```

- [ ] **Step 3: Build and verify**

Run: `cd site && npm run build`
Expected: build succeeds; `styles.css` copied to `site/dist/styles.css`; pages link it.

- [ ] **Step 4: Commit**

```bash
git add site/public/styles.css site/src/layouts/Base.astro
git commit -m "feat(site): visual design — cards, chips, dark/light CSS"
```

---

### Task 8: GitHub Pages deploy workflow

**Files:**
- Create: `.github/workflows/pages.yml`

**Interfaces:**
- Consumes: the `site/` build. Independent of `gate.yml`.

- [ ] **Step 1: Write the workflow**

```yaml
name: Deploy site to Pages
on:
  push:
    branches: [main]
  workflow_dispatch:

permissions:
  contents: read
  pages: write
  id-token: write

concurrency:
  group: pages
  cancel-in-progress: false

jobs:
  build:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v4
      - uses: actions/setup-node@v4
        with: { node-version: 20, cache: npm, cache-dependency-path: site/package-lock.json }
      - run: npm ci
        working-directory: site
      - run: npm test
        working-directory: site
      - run: npm run build
        working-directory: site
      - uses: actions/upload-pages-artifact@v3
        with: { path: site/dist }

  deploy:
    needs: build
    runs-on: ubuntu-latest
    environment:
      name: github-pages
      url: ${{ steps.deploy.outputs.page_url }}
    steps:
      - id: deploy
        uses: actions/deploy-pages@v4
```

- [ ] **Step 2: Validate YAML locally**

Run: `cd site && npm ci && npm test && npm run build`
Expected: the exact CI steps pass locally (test green, `site/dist` produced).

- [ ] **Step 3: Commit**

```bash
git add .github/workflows/pages.yml
git commit -m "ci(site): GitHub Pages deploy workflow"
```

- [ ] **Step 4: Note the manual repo step**

After merge to `main`: set repo **Settings → Pages → Source = GitHub Actions**, and register a GoatCounter site, replacing `CODE` in `Base.astro`. (Not code — recorded for the operator.)

---

## Self-Review

**Spec coverage:**
- Astro in `site/`, static, base `/loadout` → Task 1. ✓
- Content loader reading `../contributors` → Task 2. ✓
- Sanitization boundary (`html:false`, link scheme, `set:html` only on renderMarkdown) → Task 2 (TDD) + Task 5 (only `set:html` use). ✓
- Index browse + search + tag filter (JSON index + vanilla island) → Task 3. ✓
- Profile pages → Task 4. ✓
- Item detail + tombstones → Task 5. ✓
- Compare/remix island → Task 6. ✓
- Rich/polished visuals + GoatCounter → Task 7 (CSS) + Task 1 (GoatCounter snippet). ✓
- Pages deploy workflow → Task 8. ✓
- Testing: `sanitize.test.mjs` → Task 2; build-green integration → Tasks 3–8; test wired into CI → Task 8. ✓

**Placeholder scan:** GoatCounter `CODE` is an operator-supplied value, flagged in Task 1 comment + Task 8 Step 4 — not a plan placeholder. No TBD/TODO in code steps.

**Type consistency:** `renderMarkdown`, `safeLinkUrl`, `getItems`, `getContributors`, `getTombstones`, `buildSearchIndex`, and the `Item.url` (base-relative) convention are defined in Task 2 and consumed with matching signatures in Tasks 3–6. Pages consistently add `import.meta.env.BASE_URL` to `Item.url`. ✓
