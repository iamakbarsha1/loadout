# Phase 7 Social / Counts Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Add live view counts, install-event tracking, and share affordances (copy-link + native Web Share) to the Astro site, static-only.

**Architecture:** One browser ES module (`site/public/social.js`) does progressive enhancement over `data-*` attributes; one Astro component (`SocialBar.astro`) emits that markup on item, profile, and compare pages. GoatCounter (already scaffolded in `Base.astro`) is the count backend; the site code is parsed out of the existing `data-goatcounter` attribute so it lives in exactly one place.

**Tech Stack:** Astro 7, plain browser JS (ES modules), GoatCounter, `node --test`. No new npm dependencies.

## Global Constraints

- No backend, no database, no new npm dependency. Static build only.
- Site lives under `site/`; all commands run from `site/`.
- `package.json` is `"type": "module"` — `.js` and `.mjs` are ESM.
- Test command is the existing script: `npm test` → `node --test 'test/**/*.test.mjs'` (version-robust quoted glob). Test files MUST be named `*.test.mjs` to be collected.
- GoatCounter site code has exactly one source of truth: the `data-goatcounter` attribute in `site/src/layouts/Base.astro`. Never hardcode the code anywhere else.
- All new behavior degrades to nothing when GoatCounter / Clipboard API / Web Share is unavailable. No errors, no layout shift when a count is absent.

---

### Task 1: Pure helpers in `social.js` + unit test

**Files:**
- Create: `site/public/social.js` (helpers only in this task)
- Test: `site/test/social.test.mjs`

**Interfaces:**
- Consumes: nothing.
- Produces:
  - `parseCode(attr: string|null) => string|null` — extracts `CODE` from a `https://CODE.goatcounter.com/count` string; returns `null` for the literal placeholder `"CODE"` or an unparseable value.
  - `gcCounterUrl(code: string, path: string) => string` — builds `https://<code>.goatcounter.com/counter/<encodeURIComponent(path)>.json`.

- [ ] **Step 1: Write the failing test**

Create `site/test/social.test.mjs`:

```js
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { parseCode, gcCounterUrl } from '../public/social.js';

test('parseCode extracts a real code', () => {
  assert.equal(parseCode('https://myloadout.goatcounter.com/count'), 'myloadout');
});

test('parseCode rejects the placeholder and garbage', () => {
  assert.equal(parseCode('https://CODE.goatcounter.com/count'), null);
  assert.equal(parseCode('not a url'), null);
  assert.equal(parseCode(null), null);
});

test('gcCounterUrl builds a percent-encoded counter URL', () => {
  assert.equal(
    gcCounterUrl('abc', '/loadout/@me/hooks/x'),
    'https://abc.goatcounter.com/counter/%2Floadout%2F%40me%2Fhooks%2Fx.json'
  );
});
```

- [ ] **Step 2: Run test to verify it fails**

Run (from `site/`): `node --test test/social.test.mjs`
Expected: FAIL — cannot resolve `../public/social.js` (module not found).

- [ ] **Step 3: Write minimal implementation**

Create `site/public/social.js` with ONLY the helpers for now (DOM wiring is Task 2). The `export` keywords are inert in the browser module scope.

```js
// site/public/social.js — social/counts progressive enhancement.
// ES module: the browser loads it via <script type="module">; node imports the
// pure helpers for tests. Nothing here touches the DOM at import time.

export function parseCode(attr) {
  const m = /^https?:\/\/([^.]+)\.goatcounter\.com/.exec(attr ?? '');
  const code = m && m[1];
  return code && code !== 'CODE' ? code : null;
}

export function gcCounterUrl(code, path) {
  return `https://${code}.goatcounter.com/counter/${encodeURIComponent(path)}.json`;
}
```

- [ ] **Step 4: Run test to verify it passes**

Run (from `site/`): `node --test test/social.test.mjs`
Expected: PASS — 3 tests.

- [ ] **Step 5: Commit**

```bash
git add site/public/social.js site/test/social.test.mjs
git commit -m "feat(site): GoatCounter code + counter-url helpers with tests"
```

---

### Task 2: DOM wiring, SocialBar component, page integration, build

**Files:**
- Modify: `site/public/social.js` (append DOM wiring below the helpers)
- Create: `site/src/components/SocialBar.astro`
- Modify: `site/src/layouts/Base.astro` (load `social.js` once)
- Modify: `site/src/pages/@[handle]/[cat]/[item].astro` (SocialBar on live items)
- Modify: `site/src/pages/@[handle].astro` (SocialBar on profile)
- Modify: `site/src/pages/compare.astro` (SocialBar on compare)
- Modify: `site/public/styles.css` (small `.social` block)

**Interfaces:**
- Consumes: `parseCode`, `gcCounterUrl` from Task 1.
- Produces: browser-only behavior; nothing later tasks import. `SocialBar.astro` props: `shareTitle: string`, `copyText?: string`.

- [ ] **Step 1: Append DOM wiring to `site/public/social.js`**

Append below the helpers from Task 1:

```js
function resolveCode() {
  const el = document.querySelector('[data-goatcounter]');
  return el ? parseCode(el.getAttribute('data-goatcounter')) : null;
}

async function fillCounts(code) {
  if (!code) return; // placeholder CODE or none → leave chips hidden
  for (const el of document.querySelectorAll('[data-count]')) {
    try {
      const res = await fetch(gcCounterUrl(code, location.pathname));
      if (!res.ok) continue;
      const data = await res.json();
      if (data && data.count) {
        el.textContent = `${data.count} views`;
        el.hidden = false;
      }
    } catch { /* CORS/network/parse → leave hidden */ }
  }
}

async function copyText(text) {
  try { await navigator.clipboard.writeText(text); return true; }
  catch { return false; }
}

function flash(btn, msg) {
  const orig = btn.textContent;
  btn.textContent = msg;
  setTimeout(() => { btn.textContent = orig; }, 1500);
}

function wireShare() {
  for (const btn of document.querySelectorAll('[data-share]')) {
    btn.addEventListener('click', async () => {
      const title = btn.getAttribute('data-share') || document.title;
      const url = location.href;
      if (navigator.share) {
        try { await navigator.share({ title, url }); return; }
        catch { /* cancelled/unsupported → fall through to copy */ }
      }
      if (await copyText(url)) flash(btn, 'copied');
    });
  }
}

function wireCopySetup() {
  for (const btn of document.querySelectorAll('[data-copy-setup]')) {
    btn.addEventListener('click', async () => {
      const ta = btn.parentElement && btn.parentElement.querySelector('[data-setup]');
      if (await copyText(ta ? ta.value : '')) flash(btn, 'copied');
      try { window.goatcounter?.count?.({ path: 'install:' + location.pathname, event: true }); }
      catch { /* count.js not loaded / placeholder → no-op */ }
    });
  }
}

if (typeof document !== 'undefined') {
  const start = () => { fillCounts(resolveCode()); wireShare(); wireCopySetup(); };
  if (document.readyState === 'loading') document.addEventListener('DOMContentLoaded', start);
  else start();
}
```

- [ ] **Step 2: Create `site/src/components/SocialBar.astro`**

```astro
---
const { shareTitle, copyText } = Astro.props;
---
<div class="social">
  <span class="count" data-count hidden></span>
  <button type="button" class="chip" data-share={shareTitle}>Share</button>
  {copyText && (
    <span class="copywrap">
      <button type="button" class="chip" data-copy-setup>Copy setup</button>
      <textarea data-setup hidden set:text={copyText}></textarea>
    </span>
  )}
</div>
```

Note: `set:text` escapes the raw body, so a body containing `</textarea>` is stored as an entity and read back correctly via `.value`; no HTML injection.

- [ ] **Step 3: Load `social.js` once from `Base.astro`**

In `site/src/layouts/Base.astro`, add before `</body>` (the `root` const already exists in the frontmatter):

```astro
    <script type="module" src={root + '/social.js'}></script>
  </body>
```

- [ ] **Step 4: Add SocialBar to the item page (live items only)**

In `site/src/pages/@[handle]/[cat]/[item].astro`, add the import in the frontmatter:

```astro
import SocialBar from '../../../components/SocialBar.astro';
```

Inside the `<article>` branch (the live-item side of the ternary, not the tombstone), after the source link line and before `<div class="prose" .../>`:

```astro
        <SocialBar shareTitle={item.name} copyText={item.body} />
```

- [ ] **Step 5: Add SocialBar to the profile page**

In `site/src/pages/@[handle].astro`, add the import (adjust relative depth to `../components/SocialBar.astro`) and render it near the top of the profile header, e.g. right after the display name heading:

```astro
<SocialBar shareTitle={c.displayName} />
```

(Use whatever the profile's contributor variable is named in that file — inspect the frontmatter; it holds `displayName`. No `copyText`.)

- [ ] **Step 6: Add SocialBar to the compare page**

In `site/src/pages/compare.astro`, add the import (`../components/SocialBar.astro`) and render once near the page heading:

```astro
<SocialBar shareTitle="loadout comparison" />
```

- [ ] **Step 7: Add minimal styles**

Append to `site/public/styles.css`:

```css
.social { display: flex; gap: .5rem; align-items: center; margin: .5rem 0; flex-wrap: wrap; }
.social .count { font-size: .85rem; opacity: .75; }
.social .chip { cursor: pointer; }
.social .copywrap { display: inline; }
```

(If `.chip` already carries button styling in this file, these rules only add the pointer/layout; reuse the existing look.)

- [ ] **Step 8: Build and verify markup**

Run (from `site/`):

```bash
npm run build
```

Expected: build succeeds. Then verify the enhancement shipped:

```bash
grep -rl 'data-share' dist/ | head            # item + profile + compare pages
grep -rl 'data-copy-setup' dist/ | head       # item pages only
grep -rl '/loadout/social.js' dist/ | head    # every page (from Base)
test -f dist/social.js && echo "social.js copied"
```

Expected: `data-share` in item/profile/compare HTML; `data-copy-setup` only under item paths; `/loadout/social.js` referenced; `dist/social.js` exists.

- [ ] **Step 9: Run the full test suite**

Run (from `site/`): `npm test`
Expected: PASS — Task 1's 3 social tests plus the existing `sanitize.test.mjs` tests.

- [ ] **Step 10: Commit**

```bash
git add site/public/social.js site/src/components/SocialBar.astro \
        site/src/layouts/Base.astro site/src/pages/ site/public/styles.css
git commit -m "feat(site): SocialBar — view counts, install events, share"
```

---

## Deploy-time follow-ups (not code; manual, after CODE is registered)

- Register the GoatCounter site, replace `CODE` in `Base.astro`'s `data-goatcounter`.
- Enable "Allow adding visitor counts on your website" in GoatCounter settings (required for the counter endpoint).
- Verify the counter JSON endpoint returns `Access-Control-Allow-Origin` for a cross-origin fetch from the Pages origin. **If it does not**, apply the documented one-line pivot from the spec: render `[data-count]` as `<img src="<code>.goatcounter.com/counter/<path>.svg">` instead of a fetch-filled span (image loads are never CORS-gated).

## Self-Review (done)

- **Spec coverage:** view counts (Task 2 `fillCounts` + chip) ✓; install events (Task 2 `wireCopySetup`) ✓; share copy+native (Task 2 `wireShare`) ✓; placement item/profile/compare (Task 2 steps 4-6) ✓; DRY CODE source (Task 2 `resolveCode`) ✓; test of pure helpers (Task 1) ✓; CORS ceiling + pivot (deploy follow-ups) ✓; no new deps / static-only (Global Constraints) ✓.
- **Placeholders:** none — all code blocks are complete.
- **Type consistency:** `parseCode`/`gcCounterUrl` signatures identical across Task 1 def, test, and Task 2 use; `data-count`/`data-share`/`data-copy-setup`/`data-setup` attribute names consistent between `SocialBar.astro` and `social.js`; `SocialBar` props `shareTitle`/`copyText` consistent across all three call sites.
