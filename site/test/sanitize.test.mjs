import { test } from 'node:test';
import assert from 'node:assert/strict';
import { renderMarkdown, safeLinkUrl } from '../src/lib/content.js';

test('raw script tags are escaped, not rendered', () => {
  const html = renderMarkdown('hi <script>alert(1)</script> bye');
  assert.ok(!html.includes('<script>'), 'must not emit a live <script> tag');
  assert.ok(html.includes('&lt;script&gt;'), 'script must be escaped to text');
});

test('javascript: link is not turned into a live href', () => {
  const html = renderMarkdown('[x](javascript:alert(1))');
  // markdown-it leaves it as inert text; the security property is: no anchor
  // whose href points at javascript:.
  assert.ok(!/href\s*=\s*["']?\s*javascript:/i.test(html), 'javascript: href must be blocked');
  assert.ok(!/<a\b/i.test(html), 'blocked link must not become an anchor at all');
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
