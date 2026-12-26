import { execFileSync } from 'node:child_process';
import { readFileSync } from 'node:fs';
import { performance } from 'node:perf_hooks';
import { fileURLToPath } from 'node:url';
import path from 'node:path';

const root = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..');
const wrapper = path.join(root, 'build/umweg-core/bin/c');
const wasmPath = process.argv[2] ?? path.join(root, 'build/umweg-core/target-wasm/wasm32-unknown-unknown/release/longcut_wasm.wasm');
const fixture = JSON.parse(execFileSync(wrapper, [
  'run', '--quiet', '--manifest-path', path.join(root, 'wasm/Cargo.toml'), '--bin', 'fixture', '--',
], { encoding: 'utf8' }));
const bytes = readFileSync(wasmPath);
const { instance } = await WebAssembly.instantiate(bytes, { env: { now_ms: () => performance.now() } });
const wasm = instance.exports;

function send(data) {
  const ptr = wasm.alloc(data.length);
  new Uint8Array(wasm.memory.buffer, ptr, data.length).set(data);
  return [ptr, data.length];
}
function readResult(packed) {
  const ptr = Number(packed & 0xffff_ffffn);
  const len = Number(packed >> 32n);
  const out = new Uint8Array(wasm.memory.buffer, ptr, len).slice();
  wasm.free(ptr, len);
  return out;
}
function normalize(value) {
  if (value?.ok?.routes) value.ok.ms = 0;
  return value;
}

const regionId = new TextEncoder().encode('test');
const graph = Uint8Array.from(Buffer.from(fixture.graph, 'base64'));
const search = Uint8Array.from(Buffer.from(fixture.search, 'base64'));
const allocated = [send(regionId), send(graph), send(search)];
const result = wasm.add_region(...allocated.flat());
for (const [ptr, len] of allocated) {
  wasm.free(ptr, len);
}
if (result !== 0) throw new Error(`add_region failed: ${result}`);

const measurements = [];
for (let i = 0; i < fixture.requests.length; i++) {
  const req = new TextEncoder().encode(fixture.requests[i]);
  const [ptr, len] = send(req);
  const start = performance.now();
  const actual = normalize(JSON.parse(new TextDecoder().decode(readResult(wasm.call(ptr, len)))));
  const elapsed = performance.now() - start;
  wasm.free(ptr, len);
  const expected = normalize(JSON.parse(fixture.expected[i]));
  if (JSON.stringify(actual) !== JSON.stringify(expected)) {
    throw new Error(`${fixture.requests[i]}\nexpected ${JSON.stringify(expected)}\nactual   ${JSON.stringify(actual)}`);
  }
  measurements.push(elapsed.toFixed(3));
}
console.log(`comparison OK: regions, route, search; Wasm ${bytes.length} bytes; call ms ${measurements.join(', ')}`);
