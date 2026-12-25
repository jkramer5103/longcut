// Der Wegweiser in 3D. Die Bretter schwingen um den Pfosten; bedient wird über die
// Radio-Felder darunter, die genau über den ruhenden Brettern liegen.
import * as THREE from '../vendor/three.module.js';
import { token } from './map.js';

const L = 4.4, H = 1.06, TIP = H * 0.28, IN = 0.12;
const REST = [-0.2, 0.13, -0.07];
const STOP = 1.15; // weiter schwingt kein Brett, sonst verlässt es das Bild
const HEIGHT = [1.3, 0.04, -1.22];
const reduced = matchMedia('(prefers-reduced-motion: reduce)');

function plateShape() {
  const s = new THREE.Shape(), r = 0.07, x0 = IN, x1 = L - TIP, y = H / 2;
  s.moveTo(x0 + r, -y);
  s.lineTo(x1 - r, -y); s.quadraticCurveTo(x1, -y, x1 + r * 0.6, -y + r * 0.8);
  s.lineTo(L - r * 0.6, -r * 0.8); s.quadraticCurveTo(L, 0, L - r * 0.6, r * 0.8);
  s.lineTo(x1 + r * 0.6, y - r * 0.8); s.quadraticCurveTo(x1, y, x1 - r, y);
  s.lineTo(x0 + r, y); s.quadraticCurveTo(x0, y, x0, y - r);
  s.lineTo(x0, -y + r); s.quadraticCurveTo(x0, -y, x0 + r, -y);
  return s;
}

const W = 1056, T = 256;
function paint(ctx, face, mirrored) {
  const on = face.on;
  const bg = on ? token('--blaze') : token('--sheet-high');
  const fg = on ? token('--on-blaze') : token('--ink');
  ctx.save();
  ctx.fillStyle = bg;
  ctx.fillRect(0, 0, W, T);
  if (mirrored) { ctx.translate(W, 0); ctx.scale(-1, 1); }
  ctx.fillStyle = fg;
  const x = 70;
  ctx.beginPath();
  if (face.kind === 'scenic') { ctx.moveTo(x + 24, 48); ctx.lineTo(x + 48, 80); ctx.lineTo(x + 24, 112); ctx.lineTo(x, 80); }
  else if (face.kind === 'balanced') { ctx.rect(x + 4, 50, 15, 60); ctx.rect(x + 29, 50, 15, 60); }
  else ctx.rect(x + 16, 50, 15, 60);
  ctx.fill();
  const font = (weight, size) => { ctx.font = `${weight} ${size}px "National Park", sans-serif`; };
  ctx.textBaseline = 'alphabetic';
  font(800, 122);
  ctx.textAlign = 'right';
  const tw = ctx.measureText(face.time).width;
  ctx.fillText(face.time, W - 104, 138);
  ctx.textAlign = 'left';
  // Lange Titel werden schmaler, statt die Zeit zu berühren.
  font(700, 72);
  ctx.fillText(face.title, x + 70, 106, W - 104 - tw - 32 - (x + 70));
  font(500, 54);
  ctx.fillText(face.detail, x, 204, W - 190);
  ctx.restore();
}

export function createPost(root) {
  const canvas = root.querySelector('canvas');
  let renderer;
  if (!document.createElement('canvas').getContext('webgl2')) return null;
  try {
    renderer = new THREE.WebGLRenderer({ canvas, antialias: true, alpha: true });
  } catch {
    return null;
  }
  renderer.setPixelRatio(Math.min(devicePixelRatio, 2));
  root.classList.add('is-3d');

  const scene = new THREE.Scene();
  const camera = new THREE.PerspectiveCamera(26, 1, 0.1, 100);
  scene.add(new THREE.HemisphereLight(0xffffff, 0x777f70, 2.2));
  const sunLight = new THREE.DirectionalLight(0xffffff, 1.4);
  sunLight.position.set(-3, 4, 6);
  scene.add(sunLight);

  const wood = new THREE.MeshStandardMaterial({ roughness: 0.85 });
  const stone = new THREE.MeshStandardMaterial({ roughness: 1, flatShading: true });
  const mark = new THREE.MeshBasicMaterial();
  const add = (geo, mat, x, y, z) => { const m = new THREE.Mesh(geo, mat); m.position.set(x, y, z); scene.add(m); return m; };
  add(new THREE.CylinderGeometry(0.15, 0.18, 5.3, 24), wood, 0, -0.65, 0);
  add(new THREE.ConeGeometry(0.22, 0.3, 4), wood, 0, 2.13, 0).rotation.y = Math.PI / 4;
  add(new THREE.DodecahedronGeometry(0.42), stone, -0.3, -3.2, 0.1).scale.y = 0.55;
  add(new THREE.DodecahedronGeometry(0.3), stone, 0.34, -3.26, 0.25).scale.y = 0.6;
  add(new THREE.DodecahedronGeometry(0.2), stone, 0.05, -3.3, 0.5);
  add(new THREE.PlaneGeometry(0.15, 0.15), mark, 0, -2.3, 0.175).rotation.z = Math.PI / 4;

  const shape = plateShape();
  const body = new THREE.ExtrudeGeometry(shape, { depth: 0.14, bevelEnabled: false });
  body.translate(0, 0, -0.07);
  const front = new THREE.ShapeGeometry(shape);

  const plates = [0, 1, 2].map((i) => {
    const group = new THREE.Group();
    group.position.y = HEIGHT[i];
    const side = new THREE.MeshStandardMaterial({ roughness: 0.6 });
    const faces = [false, true].map((mirrored) => {
      const c = document.createElement('canvas');
      c.width = W; c.height = T;
      const tex = new THREE.CanvasTexture(c);
      tex.colorSpace = THREE.SRGBColorSpace;
      tex.anisotropy = 4;
      tex.repeat.set(1 / L, 1 / H);
      tex.offset.set(0, 0.5);
      const mat = new THREE.MeshBasicMaterial({ map: tex, side: mirrored ? THREE.BackSide : THREE.FrontSide });
      const mesh = new THREE.Mesh(front, mat);
      mesh.position.z = mirrored ? -0.072 : 0.072;
      group.add(mesh);
      return { ctx: c.getContext('2d'), tex, mirrored };
    });
    // Die Deckflächen des Körpers liegen hinter den bemalten Flächen.
    group.add(new THREE.Mesh(body, [side, side]));
    const collar = new THREE.Mesh(new THREE.CylinderGeometry(0.2, 0.2, H * 0.55, 24), wood);
    group.add(collar);
    scene.add(group);
    return { group, side, faces, a: REST[i], v: 0, roll: 0, rv: 0, drop: 0, wait: 0, held: false, data: null };
  });

  let frame = 0, last = 0;
  function render() {
    for (const [i, p] of plates.entries()) {
      p.group.rotation.set(0, p.a, p.roll);
      p.group.position.y = HEIGHT[i] + p.drop;
    }
    renderer.render(scene, camera);
  }
  function step(now) {
    frame = 0;
    const dt = Math.min((now - last) / 1000, 1 / 30);
    last = now;
    let busy = false;
    for (const [i, p] of plates.entries()) {
      if (p.wait > 0) { p.wait -= dt; busy = true; continue; }
      if (!p.held) {
        p.v += (-70 * (p.a - REST[i]) - 4.6 * p.v) * dt;
        p.a += p.v * dt;
      }
      p.rv += (-190 * p.roll - 7 * p.rv) * dt;
      p.roll += p.rv * dt;
      p.drop += -p.drop * Math.min(1, dt * 11);
      busy ||= p.held || Math.abs(p.v) + Math.abs(p.a - REST[i]) + Math.abs(p.rv) + Math.abs(p.roll) * 8 + Math.abs(p.drop) > 0.004;
    }
    render();
    if (busy) run();
  }
  function run() {
    if (!frame) frame = requestAnimationFrame((t) => step(t));
  }
  function wake() {
    if (reduced.matches) {
      plates.forEach((p, i) => Object.assign(p, { a: REST[i], v: 0, roll: 0, rv: 0, drop: 0, wait: 0 }));
      render();
      return;
    }
    if (!frame) { last = performance.now(); run(); }
  }

  const labels = [...root.querySelectorAll('.plate')];
  function place() {
    const { width, height } = root.getBoundingClientRect();
    if (!width || !height) return;
    renderer.setSize(width, height, false);
    camera.aspect = width / height;
    const tan = Math.tan(THREE.MathUtils.degToRad(camera.fov / 2));
    const cx = 2.05, cy = -0.55, dist = Math.max(6 / 2 / tan, 5.4 / 2 / tan / camera.aspect);
    camera.position.set(cx + 0.6, cy - 0.5, dist);
    camera.lookAt(cx, cy, 0);
    camera.updateProjectionMatrix();
    camera.updateMatrixWorld();
    plates.forEach((p, i) => {
      const xs = [], ys = [];
      for (const [x, y] of [[IN + 0.1, -H / 2], [L, -H / 2], [L, H / 2], [IN + 0.1, H / 2]]) {
        const v = new THREE.Vector3(x, y, 0.07).applyAxisAngle(new THREE.Vector3(0, 1, 0), REST[i]);
        v.y += HEIGHT[i];
        v.project(camera);
        xs.push((v.x + 1) / 2 * width);
        ys.push((1 - v.y) / 2 * height);
      }
      Object.assign(labels[i].style, {
        left: `${Math.min(...xs)}px`, top: `${Math.min(...ys)}px`,
        width: `${Math.max(...xs) - Math.min(...xs)}px`, height: `${Math.max(...ys) - Math.min(...ys)}px`,
      });
    });
    render();
  }

  // Anstupsen, ziehen, loslassen: das Brett schwingt zurück und rastet in seiner Richtung ein.
  labels.forEach((label, i) => {
    const p = plates[i];
    let start = null;
    label.addEventListener('pointerdown', (ev) => {
      start = { x: ev.clientX, a: p.a, t: ev.timeStamp, last: ev.clientX, moved: false };
      label.setPointerCapture(ev.pointerId);
    });
    label.addEventListener('pointermove', (ev) => {
      if (!start) {
        if (ev.pointerType === 'mouse' && !reduced.matches) { p.v += THREE.MathUtils.clamp(ev.movementX * 0.012, -0.5, 0.5); wake(); }
        return;
      }
      const dx = ev.clientX - start.x;
      if (!start.moved && Math.abs(dx) < 6) return;
      start.moved = true;
      if (reduced.matches) return;
      p.held = true;
      const a = THREE.MathUtils.clamp(start.a + dx * 0.012, -STOP, STOP);
      p.v = (a - p.a) / Math.max(8, ev.timeStamp - start.t) * 1000;
      p.a = a;
      start.t = ev.timeStamp;
      wake();
    });
    const release = () => {
      if (start?.moved) {
        const block = (ev) => ev.preventDefault();
        label.addEventListener('click', block, { once: true });
        setTimeout(() => label.removeEventListener('click', block), 50);
      }
      p.held = false;
      start = null;
      wake();
    };
    label.addEventListener('pointerup', release);
    label.addEventListener('pointercancel', release);
  });

  let faces = null;
  function draw() {
    if (!faces) return;
    wood.color.set(token('--post'));
    stone.color.set(token('--sheet-high'));
    mark.color.set(token('--blaze'));
    plates.forEach((p, i) => {
      const f = faces[i];
      p.side.color.set(f.on ? '#C39400' : token('--post'));
      for (const face of p.faces) { paint(face.ctx, f, face.mirrored); face.tex.needsUpdate = true; }
    });
    render();
  }

  new ResizeObserver(place).observe(root);
  matchMedia('(prefers-color-scheme: dark)').addEventListener('change', draw);
  place();

  let first = true;
  return {
    show(next) {
      const before = faces;
      faces = next;
      plates.forEach((p, i) => {
        if (first) Object.assign(p, { drop: 2.4 + i * 0.6, wait: i * 0.14, roll: 0.05 });
        else if (next[i].on && !before[i].on) { p.v += 2.6; p.rv += 0.5; }
      });
      first = false;
      draw();
      wake();
    },
  };
}
