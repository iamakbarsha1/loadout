import { readFileSync, readdirSync, existsSync } from 'node:fs';
import { join } from 'node:path';
import matter from 'gray-matter';
import MarkdownIt from 'markdown-it';

// Vite bundles this module at build time, so import.meta.url can't locate the
// contributors/ dir. Anchor on cwd instead: npm build/test both run from site/,
// so contributors/ is one level up. Fall back to cwd/contributors for safety.
const CONTRIB = [
  join(process.cwd(), '..', 'contributors'),
  join(process.cwd(), 'contributors'),
].find(existsSync) ?? join(process.cwd(), '..', 'contributors');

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
  });
}

export const getItems = () => getContributors().flatMap(c => c.items);
export const getBundles = () => getContributors().flatMap(c => c.bundles);
export const getTombstones = () => getContributors().flatMap(c => c.tombstones);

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

export function buildSearchIndex() {
  return getItems().map(i => ({
    name: i.name, category: i.category, handle: i.handle,
    tags: i.bundles, url: i.url,
    blurb: i.body.replace(/[#*`_>\-]/g, '').replace(/\s+/g, ' ').trim().slice(0, 140),
  }));
}
