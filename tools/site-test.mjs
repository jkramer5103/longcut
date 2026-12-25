// node --test tools/site-test.mjs
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { at } from '../web/js/time.js';
import { platePath, side } from '../web/js/turn.js';
// walk.js liest beim Laden nur die Bewegungseinstellung.
globalThis.matchMedia = () => ({ matches: false, addEventListener() {} });
const { measure, along, turnsOf } = await import('../web/js/walk.js');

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

test('Ort und Schönheit entlang der Strecke', () => {
  const route = { line: [[0, 0], [0.001, 0], [0.003, 0]], segs: [{ i: 0, beauty: 10 }, { i: 1, beauty: 90 }] };
  const sum = measure(route.line);
  assert.equal(Math.round(sum.at(-1)), 334);
  assert.deepEqual(along(route, sum, 0).beauty, 10);
  assert.equal(along(route, sum, 0.5).beauty, 90);
  assert.equal(along(route, sum, 0.5).at[0].toFixed(4), '0.0015');
  assert.deepEqual(along(route, sum, 2).at, [0.003, 0]);
});

test('nur Abzweigungen, die eine Ansage wert sind', () => {
  const steps = [['depart', 0], ['left', 40], ['straight', 80], ['right', 50], ['arrive', 60]].map(([turn, m]) => ({ turn, m }));
  assert.deepEqual(turnsOf(steps).map((s) => s.turn), ['left', 'arrive']);
});

test('die Seite nennt genau die Regionen aus regions.json', () => {
  const read = (p) => readFileSync(new URL(p, import.meta.url), 'utf8');
  const names = Object.values(JSON.parse(read('../packer/regions.json'))).map((r) => r.name.en);
  const shown = read('../web/index.html').match(/id="regions">([^<]*)</)[1].replaceAll('&amp;', '&').split(', ');
  assert.deepEqual(shown.sort(), names.sort());
  assert.match(read('../web/index.html'), new RegExp(`>${names.length} regions<`));
});
