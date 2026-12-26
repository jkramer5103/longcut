// Thin shell around the core compiled to wasm32 (ABI as in wasm/src/lib.rs).
const enc = new TextEncoder();
const dec = new TextDecoder();

export async function createEngine(wasmBytes) {
  const { instance } = await WebAssembly.instantiate(wasmBytes, { env: { now_ms: () => performance.now() } });
  const w = instance.exports;
  const put = (bytes) => {
    const ptr = w.alloc(bytes.length);
    new Uint8Array(w.memory.buffer, ptr, bytes.length).set(bytes);
    return [ptr, bytes.length];
  };
  return {
    setCells(data) {
      const [ptr, len] = put(data);
      try {
        if (w.set_cells(ptr, len) !== 0) throw new Error('bad_cells');
      } finally {
        w.free(ptr, len);
      }
    },
    addRegion(id, graph, search) {
      const slots = [put(enc.encode(id)), put(graph), put(search)];
      const rc = w.add_region(...slots.flat());
      slots.forEach(([p, n]) => w.free(p, n));
      if (rc !== 0) throw new Error(`region ${id} rejected, data and core do not match`);
    },
    // Throws with the core's error code (`no_route`, `outside_region`, …) as the message.
    call(m, p = {}) {
      const [ptr, len] = put(enc.encode(JSON.stringify({ m, p })));
      const packed = w.call(ptr, len);
      w.free(ptr, len);
      const out = Number(packed & 0xffff_ffffn), n = Number(packed >> 32n);
      const res = JSON.parse(dec.decode(new Uint8Array(w.memory.buffer, out, n).slice()));
      w.free(out, n);
      if ('err' in res) throw new Error(res.err);
      return res.ok;
    },
  };
}
