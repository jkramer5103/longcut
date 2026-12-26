// Map in fingerpost style, derived from app/.../map/MapStyle.kt.
// MapLibre and PMTiles are classic scripts in vendor/.
const maplibre = window.maplibregl;
const protocol = new window.pmtiles.Protocol();
// Tiles fetched ahead stay in memory, so a dead spot does not blank the map.
const kept = new Map();
maplibre.addProtocol('pmtiles', async (params, abort) => {
  const hit = kept.get(params.url);
  return hit ? { data: hit.slice(0) } : protocol.tile(params, abort);
});

const url = (p) => new URL(p, document.baseURI).href;
export const token = (name) => getComputedStyle(document.documentElement).getPropertyValue(name).trim();

function mix(a, b, t) {
  const rgb = (h) => [1, 3, 5].map((i) => parseInt(h.slice(i, i + 2), 16));
  const x = rgb(a), y = rgb(b);
  return '#' + x.map((v, i) => Math.round(v + (y[i] - v) * t).toString(16).padStart(2, '0')).join('');
}

/** `tiles`: a PMTiles URL, 'world' for viewport tiles, or null for a bare route. */
function style(lang, extrude, tiles = 'data/new-york/map.pmtiles') {
  const dark = matchMedia('(prefers-color-scheme: dark)').matches;
  const [land, ink, water, moss, post, blaze] = ['--ground', '--ink', '--water', '--moss', '--post', '--blaze'].map(token);
  const on = (t) => mix(land, ink, t);
  const park = mix(land, mix(moss, '#6DB33F', 0.35), dark ? 0.2 : 0.28);
  const road = dark ? on(0.16) : '#FFFFFF';
  const edge = on(dark ? 0.04 : 0.17);
  const path = mix(land, ink, 0.55);
  const zoom = (...s) => ['interpolate', ['exponential', 1.5], ['zoom'], ...s];
  const kind = (...k) => ['in', ['get', 'kind'], ['literal', k]];
  const line = (id, src, filter, color, width, minzoom = 0, paint = {}) => ({
    id, type: 'line', source: 'map', 'source-layer': src, filter, minzoom,
    layout: { 'line-cap': 'round', 'line-join': 'round' },
    paint: { 'line-color': color, 'line-width': width, ...paint },
  });
  const fill = (id, src, filter, color, extra = {}) => ({ id, type: 'fill', source: 'map', 'source-layer': src, filter, paint: { 'fill-color': color }, ...extra });
  const name = ['coalesce', ['get', `name:${lang}`], ['get', 'name']];
  // The first name only picks the weight, the second is the family of style.css.
  const face = (weight) => [`National Park ${weight}`, 'National Park'];
  const label = (id, src, filter, size, color, minzoom, weight = 'Regular', layout = {}) => ({
    id, type: 'symbol', source: 'map', 'source-layer': src, filter, minzoom,
    layout: { 'text-field': name, 'text-font': face(weight), 'text-size': size, 'text-max-width': 8, 'text-padding': 8, ...layout },
    paint: { 'text-color': color, 'text-halo-color': land, 'text-halo-width': 1.4 },
  });
  const route = (id, role, color, width) => ({
    id, type: 'line', source: 'routes', filter: ['==', ['get', 'role'], role],
    layout: { 'line-cap': 'round', 'line-join': 'round' }, paint: { 'line-color': color, 'line-width': width },
  });
  // The yellow core grows with the beauty, as in the app.
  const [low, mid] = tiles === 'world' ? [3, 4] : [0, 2.5];
  const beauty = (plus) => ['interpolate', ['linear'], ['zoom'],
    ...[[11, 0.6], [15, 1], [18, 1.8]].flatMap(([z, k]) => [z, ['*', k, ['+', plus, ['interpolate', ['linear'], ['get', 'b'], 20, low, 45, mid, 80, 7]]]])];
  const small = ['all', kind('minor_road', 'other'), ['!', ['in', ['coalesce', ['get', 'kind_detail'], ''], ['literal', ['service', 'alley', 'driveway', 'parking_aisle']]]]];

  const spec = {
    version: 8,
    // No `glyphs` entry: MapLibre then draws the characters itself, from the page's fonts.
    sources: {
      map: { type: 'vector', url: 'pmtiles://' + url(tiles ?? ''), attribution: '© <a href="https://www.openstreetmap.org/copyright">OpenStreetMap</a>, Protomaps' },
      routes: { type: 'geojson', data: { type: 'FeatureCollection', features: [] } },
    },
    layers: [
      { id: 'bg', type: 'background', paint: { 'background-color': land } },
      fill('green', 'landuse', kind('park', 'garden', 'grass', 'meadow', 'cemetery', 'recreation_ground', 'golf_course', 'nature_reserve', 'national_park', 'forest', 'wood', 'scrub', 'village_green', 'allotments'), park),
      fill('sand', 'landuse', kind('beach', 'sand', 'pedestrian'), mix(land, '#E2B94A', dark ? 0.16 : 0.3)),
      fill('sea', 'water', ['==', ['geometry-type'], 'Polygon'], mix(land, water, dark ? 0.28 : 0.32)),
      line('river', 'water', ['==', ['geometry-type'], 'LineString'], mix(land, water, 0.4), zoom(10, 0.6, 16, 4), 10),
      extrude
        ? { id: 'building', type: 'fill-extrusion', source: 'map', 'source-layer': 'buildings', minzoom: 14.5, filter: ['==', ['geometry-type'], 'Polygon'], paint: { 'fill-extrusion-color': on(dark ? 0.13 : 0.11), 'fill-extrusion-height': ['coalesce', ['get', 'height'], 6], 'fill-extrusion-opacity': 0.8 } }
        : fill('building', 'buildings', ['==', ['geometry-type'], 'Polygon'], on(dark ? 0.07 : 0.08), { minzoom: 13.5 }),
      line('ferry', 'roads', kind('ferry'), mix(land, water, 0.7), 1.4, 9, { 'line-dasharray': [3, 3] }),
      line('rail', 'roads', kind('rail'), on(0.22), zoom(11, 0.5, 18, 2), 11),
      line('minor-edge', 'roads', small, edge, zoom(12, 0.6, 14, 3, 18, 15), 13),
      line('minor', 'roads', small, road, zoom(12, 0.4, 14, 2, 18, 13), 12),
      line('major-edge', 'roads', kind('major_road', 'medium_road', 'highway'), edge, zoom(9, 0.8, 14, 5, 18, 21), 11),
      line('major', 'roads', kind('major_road', 'medium_road', 'highway'), road, zoom(8, 0.5, 14, 4, 18, 19), 8),
      line('path', 'roads', kind('path'), path, zoom(13, 0.5, 16, 1.6, 18, 3.5), 13, { 'line-dasharray': [2.5, 1.8], 'line-opacity': 0.6 }),
      route('r-other-edge', 'other', land, zoom(11, 5, 15, 8)),
      route('r-other', 'other', post, zoom(11, 2, 15, 4)),
      route('r-edge', 'main', dark ? '#000000' : ink, beauty(4.5)),
      route('r-main', 'main', blaze, beauty(0.5)),
      // Which way round: below the labels, so that names stay readable.
      {
        id: 'r-dir', type: 'symbol', source: 'routes', filter: ['==', ['get', 'role'], 'dir'],
        layout: { 'symbol-placement': 'line', 'symbol-spacing': 80, 'text-max-angle': 360, 'text-field': '›', 'text-font': face('Bold'), 'text-size': 24, 'text-keep-upright': false, 'text-allow-overlap': true, 'text-ignore-placement': true },
        paint: { 'text-color': token('--on-blaze'), 'text-halo-color': blaze, 'text-halo-width': 2 },
      },
      label('l-water', 'water', ['==', ['geometry-type'], 'Point'], 13, mix(water, ink, dark ? 0 : 0.15), 9),
      label('l-park', 'pois', kind('park', 'garden', 'beach', 'nature_reserve'), 13, mix(moss, ink, dark ? 0 : 0.1), 13.5, 'Bold'),
      label('l-street', 'roads', kind('minor_road', 'major_road', 'medium_road', 'path'), 12, post, 15, 'Regular', { 'symbol-placement': 'line' }),
      label('l-quarter', 'places', kind('neighbourhood', 'macrohood'), 13, post, 12),
      label('l-town', 'places', kind('locality'), 16, ink, 8, 'Bold'),
    ],
  };
  if (tiles === 'world') {
    // OpenFreeMap publishes TileJSON pointing at versioned OpenMapTiles vector tiles.
    // MapLibre requests only the zoom and area in view and reads attribution from TileJSON.
    spec.sources.map = { type: 'vector', url: 'https://tiles.openfreemap.org/planet' };
    const classes = (...values) => ['in', ['get', 'class'], ['literal', values]];
    const minor = classes('minor', 'service', 'raceway');
    const major = classes('motorway', 'trunk', 'primary', 'secondary', 'tertiary');
    spec.layers = [
      spec.layers[0],
      fill('forest', 'landcover', classes('wood', 'grass', 'scrub'), park),
      fill('green', 'landuse', classes('park', 'cemetery', 'recreation_ground', 'garden', 'grass'), park),
      fill('park', 'park', ['==', ['geometry-type'], 'Polygon'], park, { minzoom: 10 }),
      fill('sand', 'landuse', classes('pedestrian', 'beach'), mix(land, '#E2B94A', 0.18)),
      fill('sea', 'water', ['==', ['geometry-type'], 'Polygon'], mix(land, water, 0.42)),
      line('river', 'waterway', classes('river', 'canal', 'stream'), mix(land, water, 0.48), zoom(8, 0.6, 16, 5), 7),
      line('border', 'boundary', ['<=', ['get', 'admin_level'], 4], on(0.35), 1, 0, { 'line-dasharray': [3, 3] }),
      fill('building', 'building', ['==', ['geometry-type'], 'Polygon'], on(0.10), { minzoom: 13.5 }),
      line('rail', 'transportation', classes('rail'), on(0.25), 1.5, 11),
      line('minor-edge', 'transportation', minor, edge, zoom(12, 0.9, 14, 4, 18, 19), 12),
      line('minor', 'transportation', minor, road, zoom(12, 0.5, 14, 2.5, 18, 17), 12),
      line('major-edge', 'transportation', major, edge, zoom(8, 1, 14, 6, 18, 24), 7),
      line('major', 'transportation', major, road, zoom(8, 0.5, 14, 4, 18, 22), 6),
      line('path', 'transportation', classes('path', 'track'), path, zoom(13, 0.5, 16, 1.6), 13, { 'line-dasharray': [2, 2], 'line-opacity': 0.65 }),
      ...spec.layers.filter((l) => l.source === 'routes'),
      label('l-water', 'water_name', ['==', ['geometry-type'], 'Point'], 13, mix(water, ink, 0.3), 5),
      label('l-park', 'park', ['==', ['geometry-type'], 'Point'], 13, mix(moss, ink, 0.3), 13, 'Bold'),
      label('l-street', 'transportation_name', classes('minor', 'primary', 'secondary', 'tertiary', 'path'), 12, ink, 13, 'Regular', { 'symbol-placement': 'line' }),
      label('l-quarter', 'place', classes('neighbourhood', 'suburb', 'village'), 13, post, 11),
      label('l-town', 'place', classes('city', 'town'), 15, ink, 4, 'Bold'),
      label('l-country', 'place', classes('country'), 17, ink, 0, 'Bold'),
    ];
  }
  if (!tiles) {
    delete spec.sources.map;
    spec.layers = spec.layers.filter((l) => l.source !== 'map');
  }
  return spec;
}

/** Loads tiles (`z/x/y`) of a PMTiles file into memory, a few at a time. */
export async function keep(tiles, keys) {
  const todo = keys.map((k) => `pmtiles://${url(tiles)}/${k}`).filter((u) => !kept.has(u));
  const next = async () => {
    for (let u = todo.shift(); u; u = todo.shift()) {
      try {
        const { data } = await protocol.tile({ url: u }, new AbortController());
        if (data) kept.set(u, data.slice().buffer);
      } catch { /* offline: the map asks again itself */ }
    }
  };
  await Promise.all(Array.from({ length: 4 }, next));
}

const line = (coords, props) => ({ type: 'Feature', properties: props, geometry: { type: 'LineString', coordinates: coords.map(([a, b]) => [b, a]) } });

export function routeData(routes, selected) {
  const features = [];
  for (const r of routes) {
    if (r.kind !== selected) features.push(line(r.line, { role: 'other', kind: r.kind }));
  }
  const main = routes.find((r) => r.kind === selected);
  main?.segs.forEach((s, n) => {
    const part = main.line.slice(s.i, (main.segs[n + 1]?.i ?? main.line.length - 1) + 1);
    if (part.length > 1) features.push(line(part, { role: 'main', b: s.beauty, kind: main.kind }));
  });
  // One feature for the whole way: the arrows need room, the sections are often short.
  if (main) features.push(line(main.line, { role: 'dir' }));
  return { type: 'FeatureCollection', features };
}

export function bounds(points) {
  const b = new maplibre.LngLatBounds();
  points.forEach(([lat, lon]) => b.extend([lon, lat]));
  return b;
}

/** Map that is there at once and reloads its style when the color scheme or language changes. */
export function createMap(el, { view, box, lang, interactive = true, locale, onSelect, extrude = false, tiles, cooperative = interactive }) {
  const [s, w, n, e] = box ?? [];
  const map = new maplibre.Map({
    container: el, style: style(lang, extrude, tiles), bounds: view, fitBoundsOptions: { padding: 64 },
    maxBounds: box && [[w - 0.03, s - 0.02], [e + 0.03, n + 0.02]], interactive, cooperativeGestures: cooperative,
    attributionControl: { compact: true }, locale, dragRotate: false, pitchWithRotate: false, touchPitch: false,
  });
  // The credit shows for a moment, then folds into its button.
  setTimeout(() => el.querySelector('.maplibregl-compact-show')?.classList.remove('maplibregl-compact-show'), 5000);
  let data = null, currentLang = lang;
  const put = () => data && map.getSource('routes')?.setData(data);
  map.on('style.load', put);
  const restyle = (l = currentLang) => { currentLang = l; map.setStyle(style(l, extrude, tiles), { diff: false }); };
  const setTiles = (next) => { if (next !== tiles) { tiles = next; restyle(); } };
  matchMedia('(prefers-color-scheme: dark)').addEventListener('change', () => restyle());
  if (interactive) {
    map.addControl(new maplibre.NavigationControl({ showCompass: false }), 'top-right');
    map.touchZoomRotate.disableRotation();
  }
  if (onSelect) {
    map.on('click', 'r-other', (ev) => { ev.preventDefault(); onSelect(ev.features[0].properties.kind); });
  }
  return { map, show(routes, selected) { data = routeData(routes, selected); put(); }, restyle, setTiles };
}

/** Moving dot without controls. */
export function dot(map, cls, at) {
  const el = document.createElement('div');
  el.className = cls;
  return new maplibre.Marker({ element: el }).setLngLat([at[1], at[0]]).addTo(map);
}

/** Draggable marker; can be moved with the arrow keys (WCAG 2.5.7). */
export function marker(map, kind, at, onMove, onDrag) {
  const el = document.createElement('button');
  el.type = 'button';
  el.className = `mark mark-${kind}`;
  if (kind === 'to') {
    el.innerHTML = '<svg viewBox="14 0 50 54" width="42" height="46" aria-hidden="true"><rect x="29.5" y="4" width="5" height="50" rx="1.5"/><path class="p" d="M16 10H48L57 21L48 32H16Z"/><path d="M31 14l7 7-7 7-7-7z"/></svg>';
  }
  const m = new maplibre.Marker({ element: el, draggable: true, anchor: kind === 'to' ? 'bottom-left' : 'center', offset: kind === 'to' ? [-21, 0] : [0, 0] })
    .setLngLat([at[1], at[0]]).addTo(map);
  const report = () => { const p = m.getLngLat(); onMove([p.lat, p.lng]); };
  m.on('dragend', report);
  m.on('drag', () => { const p = m.getLngLat(); onDrag([p.lat, p.lng]); });
  let wait;
  el.addEventListener('keydown', (ev) => {
    const d = { ArrowUp: [0, 1], ArrowDown: [0, -1], ArrowLeft: [-1, 0], ArrowRight: [1, 0] }[ev.key];
    if (!d) return;
    ev.preventDefault(); ev.stopPropagation();
    const p = m.getLngLat(), step = (ev.shiftKey ? 250 : 50) / 111195;
    m.setLngLat([p.lng + d[0] * step / Math.cos(p.lat * Math.PI / 180), p.lat + d[1] * step]);
    clearTimeout(wait);
    wait = setTimeout(report, 350);
  });
  el.addEventListener('click', (ev) => ev.stopPropagation());
  return { el, set: (p) => m.setLngLat([p[1], p[0]]), remove: () => m.remove() };
}
