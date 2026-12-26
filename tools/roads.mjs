// Fixed 1/32 degree OSM cells from BRouter's indexed RD5 files. No route endpoints,
// profile or routing algorithm on this side. Never accept a whole-file response.
import { crc32 } from 'node:zlib';

const base = 'https://brouter.de/brouter/segments4/';
const agent = 'Longcut/1.0 (personal web navigator; https://github.com/norobb/longcut)';
const cache = new Map();

function cached(key, load) {
  const prior = cache.get(key);
  if (prior?.until > Date.now()) return prior.value;
  if (cache.size >= 640) cache.delete(cache.keys().next().value);
  const value = load();
  cache.set(key, { value, until: Date.now() + 3600000 });
  value.catch(() => cache.delete(key));
  return value;
}

async function range(file, start, length, etag) {
  if (length <= 0 || length > 2 ** 21) throw Error('bad range');
  const end = start + length - 1;
  const r = await fetch(base + file, {
    headers: {
      'User-Agent': agent,
      'Accept-Encoding': 'identity',
      Range: `bytes=${start}-${end}`,
      ...(etag ? { 'If-Match': etag } : {}),
    },
    signal: AbortSignal.timeout(6000),
  });
  if (
    r.status !== 206 ||
    !r.headers.get('content-range')?.startsWith(`bytes ${start}-${end}/`) ||
    Number(r.headers.get('content-length')) !== length ||
    (etag && r.headers.get('etag') !== etag)
  ) {
    await r.body?.cancel();
    if (r.status === 404) return null;
    throw Error(`RD5 range unavailable (${r.status})`);
  }
  return { data: Buffer.from(await r.arrayBuffer()), etag: r.headers.get('etag') };
}

export function roadCell(x, y) {
  if (!Number.isInteger(x) || !Number.isInteger(y) || x < 0 || x >= 360 * 32 || y < 0 || y >= 180 * 32)
    throw Error('invalid cell');
  const lon = Math.floor(x / 160) * 5 - 180,
    lat = Math.floor(y / 160) * 5 - 90;
  const file = `${lon < 0 ? 'W' : 'E'}${Math.abs(lon)}_${lat < 0 ? 'S' : 'N'}${Math.abs(lat)}.rd5`;
  const degree = ((x >> 5) % 5) * 5 + ((y >> 5) % 5);
  const cell = (y % 32) * 32 + (x % 32);
  const key = file + '/' + degree;
  return cached(key + '/' + cell, async () => {
    try {
      const index = await cached(key, async () => {
        const head = await cached(file, () => range(file, 0, 200));
        if (!head) return null;
        if (head.data.readUInt16BE() !== 11) throw Error('unknown RD5 schema');
        const offset = (i) => (i < 0 ? 200 : head.data.readUIntBE(8 * i + 2, 6));
        const start = offset(degree - 1);
        if (start === offset(degree)) return null;
        const block = await range(file, start, 4096, head.etag);
        if (!block || block.data.readUInt32BE(4092) !== offset(degree) - start) throw Error('bad RD5 index');
        return { ...block, start };
      });
      if (!index) return Buffer.alloc(0);
      const offset = (i) => (i < 0 ? 4096 : index.data.readUInt32BE(i * 4));
      const start = offset(cell - 1),
        size = offset(cell) - start;
      if (!size) return Buffer.alloc(0);
      const { data } = await range(file, index.start + start, size, index.etag);
      const payload = data.subarray(0, -4);
      if ((~crc32(payload) ^ 2) >>> 0 !== data.readUInt32BE(size - 4)) throw Error('bad RD5 checksum');
      return payload;
    } catch (e) {
      cache.delete(key);
      cache.delete(file);
      throw e;
    }
  });
}
