// The server serves fixed road cells and address search. All routing runs in the browser.
import { point, search } from './online.mjs';
import { roadCell } from './roads.mjs';
import { createServer } from 'node:http';
import { readFile, stat } from 'node:fs/promises';
import { homedir } from 'node:os';
import { extname, join, resolve, sep } from 'node:path';
import { fileURLToPath } from 'node:url';
import { gzipSync } from 'node:zlib';

const web = fileURLToPath(new URL('../web', import.meta.url));
await main();

async function main() {
  const store = process.env.LONGCUT_CACHE ?? join(homedir(), '.cache/longcut-web');
  const list = JSON.parse(await readFile(join(store, 'index.json'), 'utf8').catch(() => '[]'));
  if (!list.every((r) => /^[a-z0-9-]+$/.test(r.id) && /^[0-9-]+$/.test(r.osm_date))) throw new Error('unexpected region list');

  const regions = [];
  for (const { id, osm_date, bbox, country } of list) {
    if ((await stat(join(store, `${id}-${osm_date}`, 'cells')).catch(() => null))?.isDirectory()) {
      regions.push({ id, osm_date, bbox, country });
    }
  }
  const catalog = [{ id: 'world', online: true, bbox: [-90, -180, 90, 180], regions }];
  const local = new Set(regions.map((r) => `${r.id}-${r.osm_date}`));

  async function roads(res, source, x, y) {
    const headers = { 'content-type': 'application/octet-stream', 'cache-control': 'public, max-age=3600' };
    let bytes;
    if (source === 'rd5') {
      bytes = await roadCell(x, y);
    } else {
      if (!local.has(source)) return send(res, 404, 'unknown dataset');
      bytes = await readFile(join(store, source, 'cells', `${x}-${y}.gz`)).catch((err) => {
        if (err.code === 'ENOENT') return null;
        throw err;
      });
      if (bytes) headers['content-encoding'] = 'gzip';
    }
    res.writeHead(200, { ...headers, 'content-length': bytes?.length ?? 0 });
    res.end(bytes);
  }

  // ---- HTTP ----
  const types = {
    '.html': 'text/html; charset=utf-8',
    '.js': 'text/javascript; charset=utf-8',
    '.css': 'text/css; charset=utf-8',
    '.json': 'application/json',
    '.svg': 'image/svg+xml',
    '.wasm': 'application/wasm',
    '.ttf': 'font/ttf',
    '.webmanifest': 'application/manifest+json',
    '.txt': 'text/plain; charset=utf-8',
    '.webp': 'image/webp',
    '.png': 'image/png',
  };
  const files = new Map();
  async function file(req, res, path) {
    let name = resolve(web, `.${path}`);
    if (name !== web && !name.startsWith(web + sep)) return send(res, 404, 'not found');
    let s = await stat(name).catch(() => null);
    if (s?.isDirectory()) {
      if (!path.endsWith('/')) {
        res.writeHead(301, { location: `${path.replace(/^\/+/, '/')}/` });
        return res.end();
      }
      s = await stat((name = join(name, 'index.html'))).catch(() => null);
    }
    if (!s?.isFile()) return send(res, 404, 'not found');
    const etag = `"${s.size}-${Math.round(s.mtimeMs)}"`,
      type = types[extname(name)] ?? 'application/octet-stream';
    const head = { etag, 'cache-control': 'no-cache', 'content-type': type, 'accept-ranges': 'bytes' };
    if (req.headers['if-none-match'] === etag) {
      res.writeHead(304, head);
      return res.end();
    }
    let f = files.get(name);
    if (f?.etag !== etag) {
      const plain = await readFile(name);
      files.set(name, (f = { etag, plain, gz: /text|json|svg|wasm|ttf/.test(type) ? gzipSync(plain) : null }));
    }
    const m = /^bytes=(\d+)-(\d*)$/.exec(req.headers.range ?? '');
    if (m) {
      const from = Number(m[1]),
        to = Math.min(m[2] ? Number(m[2]) : s.size - 1, s.size - 1);
      if (from > to) {
        res.writeHead(416, { 'content-range': `bytes */${s.size}` });
        return res.end();
      }
      res.writeHead(206, { ...head, 'content-range': `bytes ${from}-${to}/${s.size}`, 'content-length': to - from + 1 });
      return res.end(f.plain.subarray(from, to + 1));
    }
    const gz = f.gz && /\bgzip\b/.test(req.headers['accept-encoding'] ?? '');
    res.writeHead(200, {
      ...head,
      vary: 'accept-encoding',
      'content-length': (gz ? f.gz : f.plain).length,
      ...(gz ? { 'content-encoding': 'gzip' } : {}),
    });
    res.end(gz ? f.gz : f.plain);
  }
  function send(res, status, body, type = 'text/plain; charset=utf-8') {
    res.writeHead(status, { 'content-type': type, 'cache-control': 'no-store' });
    res.end(body);
  }

  createServer(async (req, res) => {
    try {
      const path = decodeURIComponent(new URL(req.url, 'http://x').pathname);
      if (path === '/search' && req.method === 'POST') {
        if (!req.headers['content-type']?.startsWith('application/json')) return send(res, 415, 'expected JSON');
        let body = '';
        req.setEncoding('utf8');
        for await (const part of req) if ((body += part).length > 10_000) return send(res, 413, 'too large');
        let data;
        try {
          data = JSON.parse(body);
        } catch {
          return send(res, 400, 'invalid JSON');
        }
        if (typeof data?.q !== 'string' || data.q.length < 2 || data.q.length > 200 || (data.near && !point(data.near))) {
          return send(res, 400, 'invalid query');
        }
        return send(res, 200, JSON.stringify(await search(data)), 'application/json');
      }
      if (req.method !== 'GET' && req.method !== 'HEAD') return send(res, 405, 'method not allowed');
      if (path === '/') {
        res.writeHead(302, { location: '/go/' });
        return res.end();
      }
      if (path === '/regions/index.json') {
        return send(res, 200, JSON.stringify(catalog), 'application/json');
      }
      if (path.startsWith('/regions/')) return send(res, 404, 'not found');
      const cell = /^\/roads\/([a-z0-9-]+)\/(\d{1,5})\/(\d{1,5})$/.exec(path);
      if (cell) return await roads(res, cell[1], Number(cell[2]), Number(cell[3]));
      await file(req, res, path);
    } catch (err) {
      console.error(req.method, req.url, err.message);
      if (!res.headersSent) send(res, 502, 'failed');
      else res.destroy();
    }
  }).listen(Number(process.env.PORT ?? 8090), process.env.HOST ?? '127.0.0.1', function () {
    console.log(`http://${this.address().address}:${this.address().port}/go/`);
  });
}
