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
