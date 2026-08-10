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
