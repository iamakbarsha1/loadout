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
