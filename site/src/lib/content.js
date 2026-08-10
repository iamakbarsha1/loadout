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
