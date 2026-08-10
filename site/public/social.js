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

// GoatCounter stores paths without a trailing slash (except root "/"); Astro
// serves pages with one, so match the stored form before querying the counter.
export function gcPath(path) {
  return path.length > 1 ? path.replace(/\/+$/, '') : path;
}

function resolveCode() {
  const el = document.querySelector('[data-goatcounter]');
  return el ? parseCode(el.getAttribute('data-goatcounter')) : null;
}

async function fillCounts(code) {
  if (!code) return; // placeholder CODE or none → leave chips hidden
  for (const el of document.querySelectorAll('[data-count]')) {
    try {
      const res = await fetch(gcCounterUrl(code, gcPath(location.pathname)));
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
