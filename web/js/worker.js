// Der Kern rechnet bis zu Sekunden, deshalb nie im Hauptthread.
import { createEngine } from './engine.js';

const base = new URL('../', import.meta.url);
const bytes = async (path) => {
  const r = await fetch(new URL(path, base));
  if (!r.ok) throw new Error(`${path}: HTTP ${r.status}`);
  return new Uint8Array(await r.arrayBuffer());
};

const engine = (async () => {
  const start = performance.now();
  try {
    const [wasm, graph, search, routes] = await Promise.all([
      bytes('wasm/longcut_wasm.wasm'), bytes('data/new-york/graph.bin'), bytes('data/new-york/search.bin'),
      fetch(new URL('data/new-york/routes.json', base)).then((r) => r.json()),
    ]);
    const e = await createEngine(wasm);
    e.addRegion(routes.region, graph, search);
    // Kennt der Kern das Auto, antwortet er auf diese Anfrage mit `too_close`, sonst mit `bad_request`.
    let car = false;
    try { e.call('route', { from: routes.from.at, to: routes.from.at, profile: 'car' }); car = true; } catch (err) { car = err.message !== 'bad_request'; }
    postMessage({ type: 'ready', ms: performance.now() - start, bytes: wasm.length + graph.length + search.length, car });
    return e;
  } catch (err) {
    postMessage({ type: 'fail', message: err.message });
    return null;
  }
})();

onmessage = async ({ data: { id, req } }) => {
  const e = await engine;
  if (!e) return;
  try {
    const res = e.call('route', req);
    const name = (at) => { try { return e.call('reverse', { at })?.name ?? ''; } catch { return ''; } };
    postMessage({
      type: 'routes', id, ms: res.ms, routes: res.routes, from: name(req.from), to: name(req.to),
      sun: e.call('sun', { at: req.from, time: req.time }),
    });
  } catch (err) {
    postMessage({ type: 'error', id, code: err.message });
  }
};
