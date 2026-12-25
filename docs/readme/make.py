"""Draws the README art: hero, plate navigation, fingerpost STL and the route GeoJSON block.

    uv run --with fonttools python docs/readme/make.py

Text becomes paths (National Park, OFL), because an SVG shown through <img> cannot load fonts.
The route and its numbers come from web/data/new-york/routes.json.
"""
import json, math, re
from pathlib import Path
from fontTools.ttLib import TTFont
from fontTools.varLib.instancer import instantiateVariableFont
from fontTools.pens.svgPathPen import SVGPathPen
from fontTools.pens.transformPen import TransformPen

ROOT = Path(__file__).resolve().parents[2]
OUT = ROOT / 'docs/readme'
BLAZE, INK = '#FFCB1F', '#15181A'
THEMES = {
    'light': dict(ink=INK, ground='#EDF0EA', high='#E0E5DC', post='#59615B', water='#1B6CA8'),
    'dark': dict(ink='#F1F3EE', ground='#111412', high='#2A302B', post='#A3ACA4', water='#7DB9E8'),
}
FONTS = {w: instantiateVariableFont(TTFont(ROOT / 'brand/NationalPark.ttf'), {'wght': w}) for w in (600, 800)}


def text(s, size, x, y, fill, wght=800):
    """Path for `s` with its baseline at x, y; returns (svg, width)."""
    f = FONTS[wght]
    gs, cmap, k = f.getGlyphSet(), f.getBestCmap(), size / f['head'].unitsPerEm
    pen, start = SVGPathPen(gs, ntos=lambda v: f'{v:.1f}'.removesuffix('.0')), x
    for c in s:
        g = gs[cmap[ord(c)]]
        g.draw(TransformPen(pen, (k, 0, 0, -k, x, y)))
        x += g.width * k
    return f'<path d="{pen.getCommands()}" fill="{fill}"/>', x - start


def plate(x, y, w, h, fill, extra=''):
    """Sign with a pointed end: 6 px corners, point depth 0.28 x height."""
    d, r = 0.28 * h, 6
    return (f'<path d="M{x+r} {y}H{x+w-d}L{x+w} {y+h/2}L{x+w-d} {y+h}H{x+r}Q{x} {y+h} {x} {y+h-r}'
            f'V{y+r}Q{x} {y} {x+r} {y}Z" fill="{fill}"{extra}/>')


def simplify(pts, eps):
    """Douglas-Peucker."""
    if len(pts) < 3:
        return pts
    (ax, ay), (bx, by) = pts[0], pts[-1]
    dx, dy = bx - ax, by - ay
    n = math.hypot(dx, dy) or 1e-12
    far, i = max((abs(dy * (x - ax) - dx * (y - ay)) / n, i) for i, (x, y) in enumerate(pts[1:-1], 1))
    if far <= eps:
        return [pts[0], pts[-1]]
    return simplify(pts[:i + 1], eps)[:-1] + simplify(pts[i:], eps)


DATA = json.loads((ROOT / 'web/data/new-york/routes.json').read_text())
ROUTES = {r['kind']: r for r in DATA['sets']['foot']['12']}
MINUTES = {k: round(r['dur_s'] / 60) for k, r in ROUTES.items()}


def project(box):
    """Both routes turned so that start to end runs left to right, fitted into box."""
    a, b = DATA['from']['at'], DATA['to']['at']
    k = math.cos(math.radians(a[0]))
    ang = math.atan2(b[0] - a[0], (b[1] - a[1]) * k)
    c, s = math.cos(ang), math.sin(ang)
    def turn(p):
        x, y = (p[1] - a[1]) * k, p[0] - a[0]
        return x * c + y * s, x * s - y * c
    raw = {n: [turn(p) for p in ROUTES[n]['line']] for n in ('scenic', 'direct')}
    xs, ys = zip(*(p for l in raw.values() for p in l))
    x0, y0, w, h = box
    f = min(w / (max(xs) - min(xs)), h / (max(ys) - min(ys)))
    ox, oy = x0 + (w - f * (max(xs) - min(xs))) / 2, y0 + (h - f * (max(ys) - min(ys))) / 2
    return {n: simplify([(ox + f * (x - min(xs)), oy + f * (y - min(ys))) for x, y in l], 1.2) for n, l in raw.items()}


def d_of(pts):
    return 'M' + 'L'.join(f'{x:.1f} {y:.1f}' for x, y in pts)


def hero(t):
    lines = project((48, 208, 500, 176))
    b = [f'<rect width="1000" height="420" rx="20" fill="{t["ground"]}"/>']
    # Mark and name (mark geometry: brand/mark.py).
    b.append(f'<g transform="translate(14 8) scale(1.25)" fill="{t["ink"]}" stroke="{t["ink"]}" stroke-width="2.4" stroke-linejoin="round">'
             '<path d="M31 29H46V44A19 19 0 0 0 65 63H67L78 70.5L67 78H65A34 34 0 0 1 31 44Z"/><path d="M66 30L76 43L66 56L56 43Z"/></g>')
    b.append(text('Longcut', 100, 146, 104, t['ink'])[0])
    b.append(text('Take the long way.', 42, 50, 168, t['ink'])[0])
    # Track: thick where beautiful, thin where ordinary.
    sc, di = d_of(lines['scenic']), d_of(lines['direct'])
    b.append(f'<g fill="none" stroke-linecap="round" stroke-linejoin="round">'
             f'<path class="fade" d="{di}" stroke="{t["post"]}" stroke-width="3"/>'
             f'<path class="draw" pathLength="1" d="{sc}" stroke="{INK}" stroke-width="13"/>'
             f'<path class="draw" pathLength="1" d="{sc}" stroke="{BLAZE}" stroke-width="7"/></g>')
    (ax, ay), (zx, zy) = lines['scenic'][0], lines['scenic'][-1]
    b.append(f'<circle cx="{ax:.1f}" cy="{ay:.1f}" r="10" fill="{t["water"]}" stroke="#fff" stroke-width="3"/>')
    b.append(f'<g class="fade"><path d="M{zx:.1f} {zy:.1f}v-36" stroke="{t["ink"]}" stroke-width="5" stroke-linecap="round"/>'
             + plate(round(zx) - 9, round(zy) - 40, 34, 20, BLAZE, f' stroke="{INK}" stroke-width="2"') + '</g>')
    b.append(f'<circle class="walker" r="7" fill="{t["water"]}" stroke="#fff" stroke-width="2.5">'
             f'<animateMotion dur="14s" begin="2s" repeatCount="indefinite" path="{sc}"/></circle>')
    b.append(text(f'{DATA["from"]["name"]} to {DATA["to"]["name"]}, New York, on foot', 20, 50, 402, t['post'], 600)[0])
    # Post with the three plates.
    b.append(f'<rect x="594" y="46" width="16" height="374" rx="2" fill="{t["post"]}"/><path d="M592 50L602 36L612 50Z" fill="{t["post"]}"/>')
    blaze = {'scenic': '<path d="M0 -11L9 0L0 11L-9 0Z"/>',
             'balanced': '<path d="M-8 -10h6v20h-6zM2 -10h6v20h-6z"/>',
             'direct': '<path d="M-3 -10h6v20h-6z"/>'}
    for i, (kind, label) in enumerate((('scenic', 'Scenic'), ('balanced', 'Balanced'), ('direct', 'Direct'))):
        y, on = 68 + i * 100, kind == 'scenic'
        ink = INK if on else t['ink']
        time = f'{MINUTES[kind]} min'
        width = text(time, 44, 0, 0, ink)[1]
        km = f'{ROUTES[kind]["len_m"] / 1000:.1f} km'
        b.append(f'<g class="plate p{i}">'
                 + plate(580, y + 3, 400, 80, '#000', ' opacity=".18"')
                 + plate(580, y, 400, 80, BLAZE if on else t['high'])
                 + f'<g transform="translate(634 {y+28})" fill="{ink}">{blaze[kind]}</g>'
                 + text(label, 27, 656, y + 37, ink)[0]
                 + text(km, 22, 656, y + 64, ink, 600)[0]
                 + text(time, 44, 936 - width, y + 56, ink)[0] + '</g>')
    css = """
.draw{stroke-dasharray:1;animation:draw 1.8s cubic-bezier(.4,0,.2,1) .2s both}
.plate{transform-origin:602px 110px;animation:swing .9s ease-out both}
.p0{animation-delay:.2s}.p1{transform-origin:602px 210px;animation-delay:.45s}.p2{transform-origin:602px 310px;animation-delay:.7s}
.fade{animation:fade .6s ease 1.6s both}
.walker{animation:fade .4s ease 2s both}
@keyframes draw{from{stroke-dashoffset:1}to{stroke-dashoffset:0}}
@keyframes swing{0%{opacity:0;transform:translateY(-22px) rotate(-2.5deg)}45%{opacity:1;transform:rotate(2.5deg)}70%{transform:rotate(-1.2deg)}100%{transform:none}}
@keyframes fade{from{opacity:0}}
@media (prefers-reduced-motion:reduce){.draw,.plate,.fade{animation:fade .8s ease both}.walker{display:none}}"""
    label = (f'Longcut. Take the long way. {DATA["from"]["name"]} to {DATA["to"]["name"]} on foot: scenic {MINUTES["scenic"]} minutes, '
             f'balanced {MINUTES["balanced"]}, direct {MINUTES["direct"]}.')
    return (f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 1000 420" width="1000" height="420" role="img" aria-label="{label}">'
            f'<style>{css}</style>{"".join(b)}</svg>')


def nav(label):
    w = math.ceil(text(label, 22, 0, 0, INK)[1]) + 42
    return (f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 {w+6} 46" width="{w+6}" height="46" role="img" aria-label="{label}">'
            + plate(0, 4, w, 40, '#000', ' opacity=".22"') + plate(0, 2, w, 40, BLAZE) + text(label, 22, 15, 30, INK)[0] + '</svg>')


def stl():
    """Fingerpost as ASCII STL: a post and three pointed plates, the upper one with the scenic diamond."""
    tris = []
    def prism(poly, y0, y1):  # poly: counter-clockwise in x/z, convex; extruded along y
        lo, hi = [(x, y0, z) for x, z in poly], [(x, y1, z) for x, z in poly]
        for i in range(1, len(poly) - 1):
            tris.append((lo[0], lo[i], lo[i + 1]))
            tris.append((hi[0], hi[i + 1], hi[i]))
        for i in range(len(poly)):
            j = (i + 1) % len(poly)
            tris.append((lo[i], hi[i], hi[j]))
            tris.append((lo[i], hi[j], lo[j]))
    prism([(-3, 0), (3, 0), (3, 96), (0, 102), (-3, 96)], -3, 3)
    for z, side, y0, y1 in ((74, 1, -5, -3), (56, -1, 3, 5), (38, 1, -5, -3)):
        p = [(-8, 0), (38, 0), (44, 7), (38, 14), (-8, 14)]
        if side < 0:
            p = [(-x, h) for x, h in reversed(p)]
        prism([(x, z + h) for x, h in p], y0, y1)
    prism([(14, 76), (19, 81), (14, 86), (9, 81)], -7, -5)
    prism([(-16, -4), (16, -4), (16, 0), (-16, 0)], -12, 12)
    def facet(a, b, c):
        u, v = [b[i] - a[i] for i in range(3)], [c[i] - a[i] for i in range(3)]
        n = (u[1] * v[2] - u[2] * v[1], u[2] * v[0] - u[0] * v[2], u[0] * v[1] - u[1] * v[0])
        m = math.hypot(*n)
        vs = ''.join(f'   vertex {p[0]} {p[1]} {p[2]}\n' for p in (a, b, c))
        return f' facet normal {n[0]/m:.3g} {n[1]/m:.3g} {n[2]/m:.3g}\n  outer loop\n{vs}  endloop\n endfacet\n'
    return 'solid fingerpost\n' + ''.join(facet(*t) for t in tris) + 'endsolid fingerpost\n'


def geojson():
    def line(kind, color, width):
        r = ROUTES[kind]
        k = math.cos(math.radians(40.76))
        pts = simplify([(lon * k, lat) for lat, lon in r['line']], 6e-5)  # about 7 m
        return {'type': 'Feature', 'properties': {'route': kind, 'minutes': MINUTES[kind], 'metres': r['len_m'], 'scenery of 100': r['beauty'],
                                                  'stroke': color, 'stroke-width': width, 'stroke-opacity': 1},
                'geometry': {'type': 'LineString', 'coordinates': [[round(x / k, 5), round(y, 5)] for x, y in pts]}}
    def point(end, symbol):
        lat, lon = DATA[end]['at']
        return {'type': 'Feature', 'properties': {'name': DATA[end]['name'], 'marker-color': '#1B6CA8', 'marker-symbol': symbol},
                'geometry': {'type': 'Point', 'coordinates': [lon, lat]}}
    fc = {'type': 'FeatureCollection', 'features': [line('direct', '#59615B', 3), line('scenic', '#E0A800', 6), point('from', 'a'), point('to', 'b')]}
    return json.dumps(fc, separators=(',', ':'))


def block(readme, lang, body):
    """Replaces the fenced block that follows <!-- lang --> in the README."""
    out, n = re.subn(rf'(<!-- {lang} -->\n```{lang}\n).*?(\n```\n)', lambda m: m[1] + body.rstrip('\n') + m[2], readme, flags=re.S)
    assert n == 1, f'README needs exactly one <!-- {lang} --> block'
    return out


if __name__ == '__main__':
    for name, theme in THEMES.items():
        (OUT / f'hero-{name}.svg').write_text(hero(theme))
    for label in ('Showcase', 'Features', 'Regions', 'Install', 'How it works', 'Privacy', 'Build'):
        (OUT / f'nav-{label.split()[0].lower()}.svg').write_text(nav(label))
    readme = ROOT / 'README.md'
    if readme.exists():
        readme.write_text(block(block(readme.read_text(), 'geojson', geojson()), 'stl', stl()))
    print('times', MINUTES)
