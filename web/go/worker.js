// The core in a worker: route and search take up to seconds. Regions are downloaded here as well.
import { planner } from './cells.js';
import { createEngine } from '../js/engine.js';

const base = new URL('../', import.meta.url);
const engine = fetch(new URL('wasm/longcut_wasm.wasm', base))
  .then((r) => (r.ok ? r.arrayBuffer() : Promise.reject(new Error(`HTTP ${r.status}`))))
  .then(createEngine);
const loaded = new Set();
let roads;

/** graph + search of a region, kept in the Cache API under its data date; older dates are dropped. */
async function load(e, { id, osm_date, size }, progress) {
  if (loaded.has(id)) return;
  const cache = await self.caches?.open('longcut-region').catch(() => null);
  const dir = new URL(`regions/${id}/`, base).href;
  let done = 0;
  const file = async (name) => {
    const key = `${dir}${name}?d=${osm_date}`;
    const stored = await cache?.match(key);
    const res = stored ?? await fetch(key);
    if (!res.ok) throw new Error(`HTTP ${res.status}`);
    const parts = [];
    for (const reader = res.body.getReader(); ;) {
      const { done: end, value } = await reader.read();
      if (end) break;
      parts.push(value);
      progress(Math.min(1, (done += value.length) / size));
    }
    const blob = new Blob(parts);
    // A full disk only costs the instant next visit.
    if (!stored) await cache?.put(key, new Response(blob)).catch(() => {});
    // Some servers send .gz with Content-Encoding, then it arrives unpacked.
    const [a, b] = new Uint8Array(await blob.slice(0, 2).arrayBuffer());
    const plain = a === 0x1f && b === 0x8b ? new Response(blob.stream().pipeThrough(new DecompressionStream('gzip'))) : new Response(blob);
    return new Uint8Array(await plain.arrayBuffer());
  };
  const drop = async (all) => {
    for (const k of (await cache?.keys()) ?? []) {
      if (k.url.startsWith(dir) && (all || !k.url.endsWith(`?d=${osm_date}`))) await cache.delete(k);
    }
  };
  try {
    const [graph, search] = await Promise.all([file('graph.bin.gz'), file('search.bin.gz')]);
    e.addRegion(id, graph, search);
  } catch (err) {
    // A damaged or outdated copy must not stick.
    await drop(true);
    throw err;
  }
  loaded.add(id);
  await drop(false);
}

onmessage = async ({ data: { id, m, p, regions } }) => {
  try {
    const e = await engine.catch(() => { throw new Error('no_core'); });
    let ok;
    if (regions) {
      roads ??= planner(e);
      if (m === 'warm') await roads.warm(p.at, regions);
      else ok = await roads.plan(m, p, regions);
    } else if (m === 'load') {
      await load(e, p, (progress) => postMessage({ id, progress }));
    } else ok = e.call(m, p);
    postMessage({ id, ok });
  } catch (err) {
    postMessage({ id, err: err.message });
  }
};
