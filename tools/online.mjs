// Address geocoding only. The client supplies an optional coarse search area.
import { metres } from '../web/go/logic.js';

const photon = process.env.PHOTON_URL || 'https://photon.komoot.io';

const agent = 'Longcut/1.0 (personal web navigator; https://github.com/norobb/longcut)';
const requests = new Map();

// Coalesce simultaneous requests and briefly reuse repeated searches.
function query(url) {
  const prior = requests.get(url);
  if (prior?.until > Date.now()) return prior.result;
  const result = (async () => {
    const res = await fetch(url, { headers: { 'User-Agent': agent }, signal: AbortSignal.timeout(4500) });
    if (!res.ok) throw new Error('unavailable');
    return res.json();
  })();
  if (requests.size >= 100) requests.delete(requests.keys().next().value);
  requests.set(url, { result, until: Date.now() + 60_000 });
  const expiry = setTimeout(() => {
    if (requests.get(url)?.result === result) requests.delete(url);
  }, 60_000);
  expiry.unref();
  result.catch(() => requests.delete(url));
  return result;
}

export const point = (p) =>
  Array.isArray(p) && p.length === 2 && p.every(Number.isFinite) && Math.abs(p[0]) <= 90 && Math.abs(p[1]) <= 180;

export function places(features, q, near) {
  const hits = [],
    seen = new Set();
  for (const { properties: p, geometry } of features) {
    const [lon, lat] = geometry.coordinates;
    const at = [lat, lon];
    if (!point(at)) continue;
    const address = [p.street, p.housenumber].filter(Boolean).join(' ');
    const numbered = p.housenumber && q.includes(p.housenumber);
    const name = (numbered && address) || p.name || address || p.city;
    if (!name) continue;
    const area = [...new Set([p.postcode, p.city || p.district || p.county, p.state, p.country])]
      .filter((v) => v && v !== name)
      .join(', ');
    const street = address !== name ? address : '';
    const key = [name, street, area].join('|');
    if (seen.has(key)) continue;
    seen.add(key);
    hits.push({ name, area, street, at, country: p.countrycode, dist_m: near ? metres(near, at) : null });
  }
  return hits.slice(0, 6);
}

export async function search({ q, near, lang }) {
  const coords = q.match(/^(-?\d+(?:\.\d+)?)\s*,\s*(-?\d+(?:\.\d+)?)$/);
  if (coords && point(coords.slice(1).map(Number))) return [{ name: q, at: coords.slice(1).map(Number) }];
  const params = new URLSearchParams({ q, lang: lang === 'de' ? 'de' : 'en', limit: 12 });
  if (near) {
    params.set('lat', near[0].toFixed(3));
    params.set('lon', near[1].toFixed(3));
  }
  const { features } = await query(`${photon}/api/?${params}`);
  return places(features, q, near);
}
