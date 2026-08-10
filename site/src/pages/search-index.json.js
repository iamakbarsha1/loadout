import { buildSearchIndex } from '../lib/content.js';

export function GET() {
  return new Response(JSON.stringify(buildSearchIndex()), {
    headers: { 'content-type': 'application/json' },
  });
}
