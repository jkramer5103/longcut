// node --test tools/site-test.mjs
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { at } from '../web/js/time.js';
import { platePath, side } from '../web/js/turn.js';

const utc = (date, h, tz) => new Date(at(date, h, tz) * 1000).toISOString().slice(11, 16);

test('Uhrzeit am Ort, auch über die Zeitumstellung', () => {
  assert.equal(utc('2026-12-25', 12, 'America/New_York'), '17:00');
  assert.equal(utc('2026-07-01', 12, 'America/New_York'), '16:00');
  assert.equal(utc('2026-12-25', 8, 'Europe/Madrid'), '07:00');
});

test('die Spitze zeigt in die Abbiegerichtung', () => {
  assert.deepEqual(side('slight_left'), [1, 0, 0]);
  assert.deepEqual(side('sharp_right'), [0, 1, 0]);
  assert.deepEqual(side('steps_up'), [0, 0, 1]);
  assert.deepEqual(side('arrive'), [0, 0, 0]);
  assert.match(platePath(0, 1, 0), /360\.0|359\./);
  assert.doesNotMatch(platePath(0.3, 0.7, 0.2), /NaN/);
});
