import { test } from 'node:test';
import assert from 'node:assert/strict';
import {
  getContributors,
  getContributorLeaderboard,
  getTrendingCandidates,
  TREND_MAX,
} from '../src/lib/content.js';

// codepoint compare — mirrors the implementation's tie-break/order exactly
const cmp = (a, b) => (a < b ? -1 : a > b ? 1 : 0);

test('TREND_MAX is 40', () => {
  assert.equal(TREND_MAX, 40);
});

test('each contributor carries counts derived from items', () => {
  const contributors = getContributors();
  assert.ok(contributors.length > 0, 'fixture must have >=1 contributor');
  for (const c of contributors) {
    assert.equal(typeof c.counts, 'object');
    assert.equal(c.counts.total, c.items.length, `${c.handle} total === items.length`);

    // byCategory values sum to total
    const sum = Object.values(c.counts.byCategory).reduce((a, n) => a + n, 0);
    assert.equal(sum, c.counts.total, `${c.handle} byCategory sums to total`);

    // every byCategory entry is >=1 and matches the item count for that category
    for (const [cat, n] of Object.entries(c.counts.byCategory)) {
      assert.ok(n >= 1, `${c.handle} byCategory[${cat}] >= 1`);
      assert.equal(n, c.items.filter(i => i.category === cat).length);
    }

    // no category that has items is missing from byCategory
    for (const i of c.items) {
      assert.ok(c.counts.byCategory[i.category] >= 1, `${c.handle} ${i.category} present`);
    }
  }
});

test('getContributorLeaderboard: total desc, tie-break handle asc, deterministic', () => {
  const board = getContributorLeaderboard();
  assert.equal(board.length, getContributors().length);

  for (let i = 1; i < board.length; i++) {
    const prev = board[i - 1], cur = board[i];
    if (prev.counts.total === cur.counts.total) {
      // equal totals -> handle strictly ascending (unique handles)
      assert.ok(cmp(prev.handle, cur.handle) < 0,
        `tie broken by handle asc: ${prev.handle} < ${cur.handle}`);
    } else {
      assert.ok(prev.counts.total > cur.counts.total, 'totals non-increasing');
    }
  }

  // deterministic run-to-run
  const again = getContributorLeaderboard();
  assert.deepEqual(board.map(c => c.handle), again.map(c => c.handle));
});

test('getContributorLeaderboard preserves full contributor shape incl. counts', () => {
  const [c] = getContributorLeaderboard();
  assert.ok(c, 'at least one entry');
  for (const k of ['handle', 'displayName', 'bio', 'links', 'tags',
                   'bundles', 'items', 'tombstones', 'counts']) {
    assert.ok(k in c, `leaderboard entry has ${k}`);
  }
});

test('getTrendingCandidates: category asc then name asc, capped, deterministic', () => {
  const cand = getTrendingCandidates();
  assert.ok(cand.length <= TREND_MAX, 'capped at TREND_MAX');

  for (let i = 1; i < cand.length; i++) {
    const a = cand[i - 1], b = cand[i];
    const byCat = cmp(a.category, b.category);
    const ordered = byCat < 0 || (byCat === 0 && cmp(a.name, b.name) <= 0);
    assert.ok(ordered, `${a.category}/${a.name} <= ${b.category}/${b.name}`);
  }

  // shape matches getItems() elements
  for (const it of cand) {
    for (const k of ['handle', 'category', 'name', 'sourceUrl', 'bundles', 'body', 'url']) {
      assert.ok(k in it, `candidate has ${k}`);
    }
  }

  // deterministic run-to-run
  const again = getTrendingCandidates();
  assert.deepEqual(cand.map(i => i.url), again.map(i => i.url));
});
