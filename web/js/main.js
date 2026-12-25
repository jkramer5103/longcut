import { createMap, marker, bounds } from './map.js';
import { createPost } from './post.js';
import { morpher, side } from './turn.js';
import { at } from './time.js';
import { texts } from './texts.js';

const $ = (s) => document.querySelector(s);
const $$ = (s) => [...document.querySelectorAll(s)];
const KINDS = ['scenic', 'balanced', 'direct'];
const FEATURES = 12;

const store = {
  get: (k) => { try { return localStorage.getItem(k); } catch { return null; } },
  set: (k, v) => { try { localStorage.setItem(k, v); } catch { /* privates Fenster */ } },
};

let lang = store.get('lang') === 'de' ? 'de' : 'en';
let t = texts[lang];
let data = null;          // routes.json
let view = null;          // was gerade auf Schildern und Karte steht
let core = null;          // { ms, bytes, car } sobald der Rechenkern steht
let coreError = null;
let request = 0;
let busy = false;
let turnAt = 0;
const state = { kind: 'scenic', profile: 'foot', hour: 12, from: null, to: null };

// ---- Sprache ----

function setLang(next) {
  lang = next;
  t = texts[lang];
  store.set('lang', lang);
  document.documentElement.lang = lang;
  document.title = t.title;
  for (const [attr, key, read, write] of [
    ['data-de', 'en', (el) => el.textContent, (el, v) => { el.textContent = v; }],
    ['data-de-html', 'enHtml', (el) => el.innerHTML, (el, v) => { el.innerHTML = v; }],
    ['data-de-aria-label', 'enAria', (el) => el.getAttribute('aria-label'), (el, v) => el.setAttribute('aria-label', v)],
  ]) {
    for (const el of $$(`[${attr}]`)) {
      el.dataset[key] ??= read(el);
      write(el, lang === 'de' ? el.getAttribute(attr) : el.dataset[key]);
    }
  }
  $(`input[name=lang][value=${lang}]`).checked = true;
}

// ---- Zahlen und Sätze ----

const num = (v, digits = 0) => v.toLocaleString(lang, { minimumFractionDigits: digits, maximumFractionDigits: digits });
const dist = (m) => (m < 950 ? `${num(Math.round(m / 10) * 10)} m` : `${num(m / 1000, 1)} km`);
const mins = (s) => `${num(Math.max(1, Math.round(s / 60)))} min`;
// `mute`: Gründe, die für diese Stadt nachweislich nicht stimmen (siehe tools/site-routes.mjs).
const reason = (w) => (t.why[w.k] && !data.mute.includes(w.k) ? t.why[w.k](dist(w.m)) : null);

/** Fehlt eine Art, ist sie derselbe Weg wie die nächstschönere (der Kern streicht Doppelte). */
function pick(routes, kind) {
  for (let i = KINDS.indexOf(kind); i >= 0; i--) {
    const r = routes.find((x) => x.kind === KINDS[i]);
    if (r) return r;
  }
  return routes[0];
}

// ---- Daten holen ----

const taste = () => {
  const v = Array(FEATURES).fill(0);
  $$('#taste input:checked').forEach((c) => c.value.split(' ').forEach((i) => { v[i] = 1; }));
  return v;
};
const same = (a, b) => a[0] === b[0] && a[1] === b[1];
const isDefault = () => same(state.from, data.from.at) && same(state.to, data.to.at) && taste().every((v) => !v);
const nearestHour = () => data.hours.reduce((a, b) => (Math.abs(b - state.hour) < Math.abs(a - state.hour) ? b : a));

const worker = new Worker(new URL('./worker.js', import.meta.url), { type: 'module' });

/** Bekannte Orte heißen wie auf den Knöpfen, der Rest wie die nächste Adresse. */
const nameOf = (p, fallback) => [data.from, data.to, ...data.places].find((x) => same(x.at, p))?.name ?? (fallback || t.pin);

function update() {
  const preset = isDefault() && data.sets[state.profile];
  if (preset && (preset[state.hour] || !core)) {
    request++;
    busy = false;
    const hour = preset[state.hour] ? state.hour : nearestHour();
    show({ routes: preset[hour], sun: data.sun[hour], from: data.from.name, to: data.to.name, ms: null });
  } else if (core) {
    busy = true;
    status();
    worker.postMessage({ id: ++request, req: { from: state.from, to: state.to, profile: state.profile, taste: taste(), time: at(data.date, state.hour, data.tz) } });
  }
}

worker.onmessage = ({ data: msg }) => {
  if (msg.type === 'ready') {
    core = msg;
    $('#taste').disabled = false;
    $('#places').hidden = !main;
    $('#profile input[value=car]').closest('label').hidden = !core.car;
    $$('.mark').forEach((m) => { m.disabled = false; });
    status();
    if (!isDefault() || !data.sets[state.profile]?.[state.hour]) update();
  } else if (msg.type === 'fail') {
    coreError = msg.message;
    status();
  } else if (msg.id === request) {
    busy = false;
    if (msg.type === 'error') {
      status(t.errors[msg.code] ?? t.errors.internal);
    } else {
      show({ ...msg, from: nameOf(state.from, msg.from), to: nameOf(state.to, msg.to) });
    }
  }
};
worker.onerror = (ev) => { coreError = ev.message || 'worker'; status(); };

// ---- Anzeige ----

let post = null, main = null, hourMap = null, hourLine = null, ends = null;

function show(next) {
  view = next;
  render();
}

function status(error) {
  const el = $('#status');
  if (error) el.textContent = error;
  else if (coreError) el.textContent = t.failed(coreError);
  else if (!core) el.textContent = t.loading;
  else if (busy) el.textContent = t.working;
  else el.textContent = `${t.ready(num(core.ms / 1000, core.ms < 100 ? 2 : 1), num(core.bytes / 1e6, 1))} ${view?.ms != null ? t.took(num(Math.max(1, view.ms))) : ''} ${main ? t.drag : ''}`;
}

function signs() {
  return KINDS.map((kind) => {
    const own = view.routes.find((r) => r.kind === kind);
    const r = own ?? pick(view.routes, kind);
    const why = r.why.map(reason).find(Boolean);
    return {
      kind, on: kind === state.kind, title: t[kind], time: mins(r.dur_s),
      detail: own ? (why ? `${dist(r.len_m)}, ${why}` : dist(r.len_m)) : t.same(t[r.kind]),
    };
  });
}

function facts(route) {
  const direct = pick(view.routes, 'direct');
  const extra = Math.round(route.dur_s / 60) - Math.round(direct.dur_s / 60);
  const why = route.why.slice(0, 3).map(reason).filter(Boolean);
  return [
    t.trip(view.from, view.to, mins(route.dur_s), dist(route.len_m)),
    route === direct ? t.shortest : extra > 0 ? t.longer(num(extra)) : t.noLonger,
    why.length ? `${why.join(', ')}.`.replace(/^./, (c) => c.toUpperCase()) : '',
    ...route.warn.map((w) => t.warn[w]),
  ].filter(Boolean).join(' ');
}

function render() {
  if (!view) return;
  const list = signs();
  const route = pick(view.routes, state.kind);
  $$('.plate').forEach((label, i) => {
    label.querySelector('strong').textContent = list[i].time;
    label.querySelector('small').textContent = list[i].detail;
    label.classList.toggle('on', list[i].on);
    label.querySelector('input').checked = list[i].on;
  });
  post?.show(list);
  $('#facts').textContent = facts(route);
  main?.show(view.routes, route.kind);
  turns(route);
  hours(route);
  status();
}

// ---- Abbiegen ----

const morph = morpher($('#turn-shape'));
const reduced = matchMedia('(prefers-reduced-motion: reduce)');
let steps = [], lastRoute = null;

function turns(route) {
  if (route !== lastRoute) {
    lastRoute = route;
    let before = 0;
    const all = [];
    for (const s of route.steps) {
      if (s.turn === 'depart' || s.turn === 'straight' || (s.turn !== 'arrive' && s.m - before < 25)) continue;
      all.push({ ...s, gap: s.m - before });
      before = s.m;
    }
    steps = all.length > 7 ? [...all.slice(0, 6), all.at(-1)] : all;
    turnAt = Math.min(turnAt, steps.length - 1);
    $('#turn').style.setProperty('--steps', steps.length);
  }
  turnShow(turnAt);
}

function turnShow(i) {
  turnAt = Math.max(0, Math.min(i, steps.length - 1));
  const s = steps[turnAt];
  if (!s) return;
  morph(side(s.turn));
  $('.turn-sign').classList.toggle('up', side(s.turn)[2] > 0);
  const what = t.turn[s.turn] ?? t.turn.straight;
  $('#turn-text strong').textContent = s.turn === 'arrive' ? what : s.name ? t.onto(what, s.name) : what;
  $('#turn-text span').textContent = s.turn === 'arrive' ? view.to : t.after(dist(s.gap));
  $('#turn-count').textContent = `${turnAt + 1} / ${steps.length}`;
}

const turnSpan = () => { const r = $('#turn').getBoundingClientRect(); return { top: r.top, travel: r.height - innerHeight }; };
addEventListener('scroll', () => {
  if (reduced.matches || !steps.length) return;
  const { top, travel } = turnSpan();
  if (travel <= 0) return;
  const i = Math.floor((-top / travel) * steps.length);
  const clamped = Math.max(0, Math.min(i, steps.length - 1));
  if (clamped !== turnAt) turnShow(clamped);
}, { passive: true });
$$('[data-step]').forEach((b) => b.addEventListener('click', () => {
  const next = Math.max(0, Math.min(turnAt + Number(b.dataset.step), steps.length - 1));
  turnShow(next);
  const { top, travel } = turnSpan();
  // Damit die Scrollposition zum Schild passt und nicht zurückspringt.
  if (!reduced.matches && travel > 0) scrollTo({ top: scrollY + top + (travel * (next + 0.5)) / steps.length, behavior: 'instant' });
}));

// ---- Tageszeit ----

const clockText = () => `${String(state.hour).padStart(2, '0')}:00`;

function hours(route) {
  $('#clock').textContent = clockText();
  $('#hour-in').setAttribute('aria-valuetext', clockText());
  const alt = view.sun.alt;
  const dot = $('#sun-dot');
  dot.setAttribute('cx', 30 + (state.hour / 23) * 340);
  dot.setAttribute('cy', Math.max(24, Math.min(96, 90 - alt * 1.6)));
  dot.classList.toggle('down', alt < 0);
  const noon = isDefault() ? pick(data.sets[state.profile]?.[12] ?? view.routes, state.kind) : null;
  const moved = noon && JSON.stringify(noon.line) !== JSON.stringify(route.line);
  $('#sun').textContent = [
    alt < 0 ? t.night : t.sun(num(alt)),
    noon && state.hour !== 12 ? (moved ? t.moved(mins(route.dur_s)) : t.unmoved) : '',
  ].filter(Boolean).join(' ');
  hourMap?.show(moved ? [{ ...noon, kind: 'noon' }, route] : [route], route.kind);
  if (hourMap && route.line !== hourLine) {
    hourLine = route.line;
    hourMap.map.fitBounds(bounds(route.line), { padding: 48, duration: reduced.matches ? 0 : 600 });
  }
}

$('#hour-in').addEventListener('input', (ev) => {
  state.hour = Number(ev.target.value);
  $('#clock').textContent = clockText();
  update();
});

// ---- Start ----

$$('input[name=kind]').forEach((r) => r.addEventListener('change', () => { state.kind = r.value; turnAt = 0; render(); }));
$$('input[name=profile]').forEach((r) => r.addEventListener('change', () => { state.profile = r.value; update(); }));
$('#taste').addEventListener('change', update);
$$('input[name=lang]').forEach((r) => r.addEventListener('change', () => {
  setLang(r.value);
  if (isDefault() && view) { lastRoute = null; }
  main?.restyle(lang);
  hourMap?.restyle(lang);
  lastRoute = null;
  render();
}));
setLang(lang);
post = createPost($('#post'));
status();

async function start() {
  data = await (await fetch(new URL('../data/new-york/routes.json', import.meta.url))).json();
  state.from = data.from.at;
  state.to = data.to.at;
  update();

  const all = Object.values(data.sets.foot[12]).flatMap((r) => r.line);
  const locale = { 'CooperativeGesturesHandler.WindowsHelpText': t.zoomWin, 'CooperativeGesturesHandler.MacHelpText': t.zoomMac, 'CooperativeGesturesHandler.MobileHelpText': t.zoomTouch };
  const options = { view: bounds(all), box: data.bbox, lang };
  try {
    main = createMap($('#map'), { ...options, locale, onSelect: (kind) => $(`input[name=kind][value=${kind}]`)?.click() });
  } catch {
    $('#map').textContent = t.noMap;
    $('#map-hour').textContent = t.noMap;
    return;
  }

  const move = (end) => (p) => {
    state[end] = p;
    ends[end].set(p);
    update();
  };
  ends = { from: marker(main.map, 'from', state.from, (p) => move('from')(p)), to: marker(main.map, 'to', state.to, (p) => move('to')(p)) };
  ends.from.el.setAttribute('aria-label', t.startMark);
  ends.to.el.setAttribute('aria-label', t.endMark);
  if (!core) $$('.mark').forEach((m) => { m.disabled = true; });
  main.map.on('click', (ev) => { if (core && !ev.defaultPrevented) move('to')([ev.lngLat.lat, ev.lngLat.lng]); });

  const places = $('#places');
  for (const place of [data.to, ...data.places]) {
    const b = document.createElement('button');
    b.type = 'button';
    b.className = 'btn';
    b.textContent = place.name;
    b.addEventListener('click', () => {
      state.from = data.from.at;
      ends.from.set(state.from);
      move('to')(place.at);
      main.map.fitBounds(bounds([state.from, state.to]), { padding: 80, maxZoom: 15 });
    });
    places.append(b);
  }
  main.show(view.routes, pick(view.routes, state.kind).kind);
  // Der Kern kann vor der Karte fertig gewesen sein.
  places.hidden = !core;
  status();

  // Die zweite Karte erst, wenn sie bald zu sehen ist.
  const near = new IntersectionObserver(([entry]) => {
    if (!entry.isIntersecting) return;
    near.disconnect();
    hourMap = createMap($('#map-hour'), { ...options, lang, interactive: false });
    render();
  }, { rootMargin: '600px' });
  near.observe($('#map-hour'));

  for (const line of data.attribution.slice(1)) {
    const li = document.createElement('li');
    li.lang = 'en';
    li.textContent = line;
    $('#attribution').append(li);
  }
}

start().catch((err) => { coreError = err.message; status(); });
