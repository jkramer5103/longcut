// node --test tools/share-test.mjs: a shared trip has to guide exactly like the original one.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { createEngine } from '../web/js/engine.js';

const read = (p) => readFileSync(new URL(`../web/${p}`, import.meta.url));
const e = await createEngine(read('wasm/longcut_wasm.wasm'));
e.addRegion('new-york', read('data/new-york/graph.bin'), read('data/new-york/search.bin'));

const K = 111195;
const flat = (p, o) => [(p[1] - o[1]) * Math.cos((o[0] * Math.PI) / 180) * K, (p[0] - o[0]) * K];
function off(p, line) {
  let best = Infinity;
  for (let i = 1; i < line.length; i++) {
    const [a, b] = [flat(line[i - 1], p), flat(line[i], p)];
    const d = [b[0] - a[0], b[1] - a[1]];
    const sq = d[0] ** 2 + d[1] ** 2;
    const f = sq ? Math.min(1, Math.max(0, -(a[0] * d[0] + a[1] * d[1]) / sq)) : 0;
    best = Math.min(best, Math.hypot(a[0] + f * d[0], a[1] + f * d[1]));
  }
  return best;
}

/** Walks `line` at `speed` m/s, one fix per second, and lists what is said. */
function guide(route, profile, line, speed) {
  e.call('nav_start', { route, profile });
  const said = [];
  let t = 1_766_750_400_000, view;
  for (let i = 1; i < line.length; i++) {
    const [x, y] = flat(line[i], line[i - 1]);
    const n = Math.max(1, Math.round(Math.hypot(x, y) / speed));
    for (let k = 1; k <= n; k++) {
      const at = [0, 1].map((c) => line[i - 1][c] + ((line[i][c] - line[i - 1][c]) * k) / n);
      view = e.call('nav_fix', { at, acc: 5, t: (t += 1000), speed });
      assert.equal(view.off_route, false);
      for (const ev of view.events) {
        if (ev.e === 'turn') said.push([route.steps[ev.step].turn, route.steps[ev.step].name, ev.stage].join('|'));
        else if (ev.e === 'arrived') said.push('arrived');
      }
    }
  }
  return said;
}

const trips = [
  ['foot', [40.7527, -73.9772], [40.7794, -73.9632], 1.4],
  ['bike', [40.7061, -73.9969], [40.7484, -73.9857], 5],
  ['scooter', [40.7527, -73.9772], [40.7061, -73.9969], 5],
  ['car', [40.7061, -73.9969], [40.7794, -73.9632], 9],
];
for (const [profile, from, to, speed] of trips) {
  test(`${profile}: same way, same announcements`, () => {
    const { routes } = e.call('route', { from, to, profile, time: 1766750400 });
    for (const route of routes) {
      const { code } = e.call('share', { route, profile, title: 'Trip' });
      const back = e.call('open_share', { code });
      assert.equal(back.profile, profile);
      const far = Math.max(...route.line.map((p) => off(p, back.route.line)), ...back.route.line.map((p) => off(p, route.line)));
      assert.ok(far < 1.5, `${far} m off`);
      assert.ok(Math.abs(back.route.dur_s - route.dur_s) < 1);
      const [a, b] = [route, back.route].map((r) => guide(r, profile, route.line, speed));
      assert.ok(a.length > 3 && a.at(-1) === 'arrived');
      assert.deepEqual(b, a);
    }
  });
}
