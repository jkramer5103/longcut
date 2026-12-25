// „Geh beide Wege“: ein Regler über die Zeit, darunter das Profil, daneben Karte und Abbiegeschild.
import { morpher, side } from './turn.js';

const $ = (s) => document.querySelector(s);
const reduced = matchMedia('(prefers-reduced-motion: reduce)');
const PLAY_MS = 40000;

/** Meter vom Start bis zu jedem Punkt der Linie. */
export function measure(line) {
  const sum = [0];
  for (let i = 1; i < line.length; i++) {
    const [a, b] = [line[i - 1], line[i]];
    const x = (b[1] - a[1]) * Math.cos((a[0] * Math.PI) / 180);
    sum.push(sum[i - 1] + Math.hypot(b[0] - a[0], x) * 111195);
  }
  return sum;
}

/** Ort, Richtung und Schönheit nach dem Anteil `f` (0..1) der Strecke. */
export function along(route, sum, f) {
  const d = Math.max(0, Math.min(f, 1)) * sum.at(-1);
  let i = 1;
  while (i < sum.length - 1 && sum[i] < d) i++;
  const [a, b] = [route.line[i - 1], route.line[i]];
  const k = sum[i] > sum[i - 1] ? (d - sum[i - 1]) / (sum[i] - sum[i - 1]) : 0;
  const bearing = (Math.atan2((b[1] - a[1]) * Math.cos((a[0] * Math.PI) / 180), b[0] - a[0]) * 180) / Math.PI;
  const seg = route.segs.findLast((s) => s.i < i) ?? route.segs[0];
  return { at: [a[0] + (b[0] - a[0]) * k, a[1] + (b[1] - a[1]) * k], bearing, beauty: seg?.beauty ?? 0 };
}

/** Abbiegungen, die eine Ansage wert sind. */
export function turnsOf(steps) {
  let before = 0;
  return steps.filter((s) => {
    if (s.turn !== 'arrive' && (s.turn === 'depart' || s.turn === 'straight' || s.m - before < 25)) return false;
    before = s.m;
    return true;
  });
}

export function createWalk(say) {
  const slider = $('#walk-in'), play = $('#walk-play'), follow = $('#walk-follow'), chart = $('#profile-chart');
  const morph = morpher($('#turn-shape'));
  let route, other, turns = [], sums, map = null, dots = null, f = 0, frame = 0, heading = 0;

  const stepPath = (r, sum, span, area) => {
    const x = (i) => ((sum[i] / sum.at(-1)) * r.dur_s * 1000) / span;
    let d = '';
    r.segs.forEach((s, n) => {
      const end = r.segs[n + 1]?.i ?? r.line.length - 1;
      const y = 196 - s.beauty * 1.9;
      d += `${n ? 'L' : area ? `M0 200L` : 'M'}${x(s.i).toFixed(1)} ${y}L${x(end).toFixed(1)} ${y}`;
    });
    return area ? `${d}L${x(r.line.length - 1).toFixed(1)} 200Z` : d;
  };

  function draw(moved) {
    if (!route) return;
    const { t, dist, num, mins } = say;
    const span = Math.max(route.dur_s, other.dur_s);
    const time = f * span;
    const here = along(route, sums[0], time / route.dur_s);
    const there = along(other, sums[1], time / other.dur_s);
    slider.value = Math.round(f * 1000);
    const clock = t.walked(num(Math.round(time / 60)), mins(span));
    slider.setAttribute('aria-valuetext', clock);
    $('#walk-clock').textContent = clock;
    const state = (r, p) => (time >= r.dur_s ? t.arrived : num(Math.round(p.beauty)));
    $('#walk-here').textContent = `${t[route.kind]}: ${state(route, here)}`;
    $('#walk-there').textContent = other === route ? '' : `${t[other.kind]}: ${state(other, there)}`;
    $('#cursor').setAttribute('x1', f * 1000);
    $('#cursor').setAttribute('x2', f * 1000);

    const done = Math.min(time / route.dur_s, 1) * route.len_m;
    const next = turns.find((s) => s.m > done + 1) ?? turns.at(-1);
    if (next) {
      const form = side(next.turn);
      morph(form);
      $('.turn-sign').classList.toggle('up', form[2] > 0);
      const what = t.turn[next.turn] ?? t.turn.straight;
      const there_ = done >= route.len_m - 1;
      $('#turn-text strong').textContent = next.turn === 'arrive' ? (there_ ? what : say.to) : next.name ? t.onto(what, next.name) : what;
      $('#turn-text span').textContent = there_ ? say.to : t.in(dist(Math.max(0, next.m - done)));
    }

    if (!map) return;
    dots.here.setLngLat([here.at[1], here.at[0]]);
    dots.there.setLngLat([there.at[1], there.at[0]]);
    dots.there.getElement().hidden = other === route;
    if (moved && follow.checked) {
      // Kürzester Drehsinn, gedämpft, damit die Karte nicht bei jedem Knick springt.
      heading += (((here.bearing - heading + 540) % 360) - 180) * (reduced.matches ? 1 : 0.12);
      map.map.jumpTo({ center: [here.at[1], here.at[0]], bearing: heading, pitch: 55, zoom: 16.4 });
    }
  }

  function overview() {
    if (!map || !route) return;
    heading = 0;
    const b = say.bounds([...route.line, ...other.line]);
    map.map.fitBounds(b, { padding: 40, bearing: 0, pitch: 0, duration: 0 });
  }

  function stop() {
    cancelAnimationFrame(frame);
    frame = 0;
    play.textContent = say.t.play;
  }

  play.addEventListener('click', () => {
    if (frame) return stop();
    if (f >= 1) f = 0;
    let last = performance.now();
    const tick = (now) => {
      f = Math.min(1, f + (now - last) / PLAY_MS);
      last = now;
      draw(true);
      if (f < 1) frame = requestAnimationFrame(tick);
      else stop();
    };
    play.textContent = say.t.pause;
    frame = requestAnimationFrame(tick);
  });
  const set = (v) => { stop(); f = Math.max(0, Math.min(v, 1)); draw(true); };
  slider.addEventListener('input', () => set(slider.value / 1000));
  const scrub = (ev) => {
    const r = chart.getBoundingClientRect();
    set((ev.clientX - r.left) / r.width);
  };
  chart.addEventListener('pointerdown', (ev) => { chart.setPointerCapture(ev.pointerId); scrub(ev); });
  chart.addEventListener('pointermove', (ev) => { if (chart.hasPointerCapture(ev.pointerId)) scrub(ev); });
  follow.addEventListener('change', () => (follow.checked ? draw(true) : overview()));
  for (const b of document.querySelectorAll('[data-step]')) {
    b.addEventListener('click', () => {
      if (!route) return;
      const done = Math.min((f * Math.max(route.dur_s, other.dur_s)) / route.dur_s, 1) * route.len_m;
      // Kurz vor die Abzweigung, damit das Schild sie noch ankündigt.
      const marks = turns.map((s) => Math.max(0, s.m - 20));
      const to = b.dataset.step > 0 ? marks.find((m) => m > done + 1) ?? route.len_m : marks.findLast((m) => m < done - 1) ?? 0;
      set(((to / route.len_m) * route.dur_s) / Math.max(route.dur_s, other.dur_s));
    });
  }
  // Ohne Bewegung kein Abspielen, der Regler reicht.
  const calm = () => { play.hidden = reduced.matches; if (reduced.matches) { stop(); follow.checked = false; overview(); } };
  reduced.addEventListener('change', calm);

  return {
    show(nextRoute, nextOther, to) {
      say.to = to;
      play.textContent = frame ? say.t.pause : say.t.play;
      const fresh = nextRoute.line !== route?.line || nextOther.line !== other?.line;
      route = nextRoute;
      other = nextOther;
      if (fresh) {
        stop();
        f = 0;
        turns = turnsOf(route.steps);
        sums = [measure(route.line), measure(other.line)];
      }
      const span = Math.max(route.dur_s, other.dur_s);
      $('#area').setAttribute('d', stepPath(route, sums[0], span, true));
      $('#other').setAttribute('d', other === route ? '' : stepPath(other, sums[1], span, false));
      $('#walk-key').textContent = other === route ? say.t.keyOne(say.t[route.kind]) : say.t.key(say.t[route.kind], say.t[other.kind]);
      map?.show([...(other === route ? [] : [other]), route], route.kind);
      draw(false);
      if (fresh) overview();
    },
    attach(next, marker) {
      map = next;
      dots = { there: marker('walker other'), here: marker('walker') };
      calm();
      if (!route) return;
      map.show([...(other === route ? [] : [other]), route], route.kind);
      draw(false);
      overview();
    },
  };
}
