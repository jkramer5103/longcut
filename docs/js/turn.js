// Das Abbiegeschild aus der App: die Spitze wandert dorthin, wo es langgeht.
const W = 360, H = 180, D = H * 0.28, R = 12;

/** Wie `PlateShape` in Plate.kt: je Seite 0..1, wie weit die Spitze herausragt. */
export function platePath(left, right, top) {
  const x0 = Math.max(left, 0) * D, x1 = W - Math.max(right, 0) * D, y0 = Math.max(top, 0) * D, mid = (y0 + H) / 2;
  const p = [[x0, y0], [(x0 + x1) / 2, y0 - Math.max(top, 0) * D], [x1, y0], [right > 0.01 ? W : x1, mid], [x1, H], [x0, H], [left > 0.01 ? 0 : x0, mid]];
  const toward = (c, o) => {
    const d = Math.hypot(o[0] - c[0], o[1] - c[1]);
    const t = d ? Math.min(R, d / 2) / d : 0;
    return [c[0] + (o[0] - c[0]) * t, c[1] + (o[1] - c[1]) * t].map((v) => v.toFixed(1));
  };
  return p.map((c, i) => `${i ? 'L' : 'M'}${toward(c, p.at(i - 1))}Q${c.map((v) => v.toFixed(1))} ${toward(c, p[(i + 1) % p.length])}`).join('') + 'Z';
}

export const side = (turn) =>
  turn === 'arrive' ? [0, 0, 0]
  : turn.endsWith('left') || turn === 'u_turn' ? [1, 0, 0]
  : turn.endsWith('right') || turn === 'roundabout' ? [0, 1, 0]
  : [0, 0, 1];

/** Federt die Form nach `to`, Werte aus der Designsprache. */
export function morpher(path) {
  const reduced = matchMedia('(prefers-reduced-motion: reduce)');
  let now = [0, 1, 0], goal = now, speed = [0, 0, 0], frame = 0, last = 0;
  const step = (t) => {
    const dt = Math.min((t - last) / 1000, 1 / 30);
    last = t;
    speed = speed.map((v, i) => v + (-380 * (now[i] - goal[i]) - 24 * v) * dt);
    now = now.map((v, i) => v + speed[i] * dt);
    path.setAttribute('d', platePath(...now));
    frame = now.some((v, i) => Math.abs(v - goal[i]) > 0.002 || Math.abs(speed[i]) > 0.02) ? requestAnimationFrame(step) : 0;
  };
  path.setAttribute('d', platePath(...now));
  return (to) => {
    goal = to;
    if (reduced.matches) { now = to; path.setAttribute('d', platePath(...now)); }
    else if (!frame) { last = performance.now(); frame = requestAnimationFrame(step); }
  };
}
