#!/usr/bin/env python3
"""Vergleicht unsere direkte Route mit Valhalla auf denselben Zufallspaaren (Ergebnis: docs/ROUTING-VERGLEICH.md).

compare-valhalla.py <graph.bin> <route-Programm> <Valhalla-URL> [--n 200] [--seed 1] [--out fälle.json]
Das Programm entsteht mit: cargo build --release -p longcut-core --example route
"""
import argparse, collections, json, math, random, struct, subprocess, urllib.error, urllib.request

ap = argparse.ArgumentParser()
ap.add_argument("graph"); ap.add_argument("program"); ap.add_argument("url")
ap.add_argument("--n", type=int, default=200); ap.add_argument("--seed", type=int, default=1); ap.add_argument("--out")
arg = ap.parse_args()

# Aufbau wie core/src/format.rs
data = open(arg.graph, "rb").read()
sec = [struct.unpack_from("<QQ", data, 8 + 16 * i) for i in range(8)]
part = lambda i, f: memoryview(data)[sec[i][0]:sec[i][0] + sec[i][1]].cast(f)
nodes, geom = part(1, "i"), part(5, "i")
EDGE = struct.Struct("<IIIIIHHBBBBH")
SIZE = 44
FOOT, BIKE, PUSH = 1, 2, 8
FLAGS = {4: "Treppe", 32: "Gefahr Fuß", 64: "Gefahr Rad", 128: "Anlieger", 2048: "Fähre"}


def dist(a, b):
    k = math.cos(math.radians((a[0] + b[0]) / 2))
    return math.hypot(a[0] - b[0], (a[1] - b[1]) * k) * 111195


def node(i):
    return nodes[2 * i] * 1e-7, nodes[2 * i + 1] * 1e-7


def pairs():
    rng, n = random.Random(arg.seed), len(nodes) // 2
    while True:
        want, a = rng.uniform(500, 12000), node(rng.randrange(n))
        b = min((node(rng.randrange(n)) for _ in range(300)), key=lambda p: abs(dist(a, p) - want))
        if 500 <= dist(a, b) <= 12000:
            yield a, b


CELL = 0.002
grid = collections.defaultdict(list)


def index():
    """Unsere Kantenstücke im Raster: Punkte, Zugang hin, Kennzeichen."""
    base, count = sec[4][0], sec[4][1] // SIZE - 1
    for i in range(count):
        a, b, _, g0, _, _, _, _, _, acc, sac, fl = EDGE.unpack_from(data, base + i * SIZE)
        g1 = struct.unpack_from("<I", data, base + (i + 1) * SIZE + 12)[0]
        line = [node(a)] + [(geom[2 * j] * 1e-7, geom[2 * j + 1] * 1e-7) for j in range(g0, g1)] + [node(b)]
        for p, q in zip(line, line[1:]):
            for y in range(int(min(p[0], q[0]) / CELL), int(max(p[0], q[0]) / CELL) + 1):
                for x in range(math.floor(min(p[1], q[1]) / CELL), math.floor(max(p[1], q[1]) / CELL) + 1):
                    grid[y, x].append((p, q, acc, fl, sac))


def explain(line, bike):
    """Meter der fremden Route danach, was unser Graph an der Stelle erlaubt."""
    out = collections.Counter()
    for a, b in zip(line, line[1:]):
        total = dist(a, b)
        steps = max(1, round(total / 12))
        for s in range(steps):
            t = (s + 0.5) / steps
            p = (a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t)
            k = math.cos(math.radians(p[0]))
            near = []
            cy, cx = int(p[0] / CELL), math.floor(p[1] / CELL)
            for y in (cy - 1, cy, cy + 1):
                for x in (cx - 1, cx, cx + 1):
                    for u, v, acc, fl, sac in grid.get((y, x), ()):
                        dx, dy = (v[1] - u[1]) * k, v[0] - u[0]
                        px, py = (p[1] - u[1]) * k, p[0] - u[0]
                        ll = dx * dx + dy * dy
                        w = min(1, max(0, (px * dx + py * dy) / ll)) if ll else 0
                        off = math.hypot(px - w * dx, py - w * dy) * 111195
                        ex, ey = (b[1] - a[1]) * k, b[0] - a[0]
                        c = (dx * ex + dy * ey) / (math.sqrt(ll) * math.hypot(ex, ey) or 1)
                        if off < 4 and abs(c) > 0.8:
                            bits = acc & 15 if c > 0 else acc >> 4
                            good = bits & (BIKE if bike else FOOT)
                            near.append((0 if good else 1 if bike and bits & PUSH else 2, fl))
            if not near:
                what = "Weg fehlt oder gesperrt"
            else:
                g, fl = min(near)
                marks = [n for f, n in FLAGS.items() if fl & f and not (f == 32 and bike or f == 64 and not bike)]
                what = ["frei", "nur schieben", "für Profil gesperrt"][g] + ("/" + marks[0] if marks and g == 0 else "")
            out[what] += total / steps
    return {k: round(v) for k, v in out.most_common() if v >= 20}


def decode(s):
    out, i, lat, lon = [], 0, 0, 0
    while i < len(s):
        d = []
        for _ in range(2):
            r = shift = 0
            while True:
                c = ord(s[i]) - 63
                i += 1
                r |= (c & 31) << shift
                shift += 5
                if c < 32:
                    break
            d.append(~(r >> 1) if r & 1 else r >> 1)
        lat += d[0]; lon += d[1]
        out.append((lat * 1e-6, lon * 1e-6))
    return out


def valhalla(a, b, costing):
    # Tempo wie in core/src/cost.rs, sonst Voreinstellungen.
    opt = {"pedestrian": {"walking_speed": 4.86}, "bicycle": {"bicycle_type": "Hybrid", "cycling_speed": 18}}[costing]
    body = {"locations": [{"lat": p[0], "lon": p[1]} for p in (a, b)], "costing": costing, "costing_options": {costing: opt}, "directions_type": "none"}
    try:
        with urllib.request.urlopen(urllib.request.Request(arg.url + "/route", json.dumps(body).encode()), timeout=60) as r:
            t = json.load(r)["trip"]
    except urllib.error.HTTPError as e:
        return {"err": json.load(e).get("error")}
    return {"m": t["summary"]["length"] * 1000, "s": t["summary"]["time"], "line": decode(t["legs"][0]["shape"])}


gen = pairs()
todo = [next(gen) for _ in range(arg.n)]
index()
cases = []
for profile, costing in (("foot", "pedestrian"), ("bike", "bicycle")):
    # Sommermittag: keine Nachtaufschläge
    reqs = "".join(json.dumps({"from": a, "to": b, "profile": profile, "time": 1781517600, "only": "direct"}) + "\n" for a, b in todo)
    ours = [json.loads(l) for l in subprocess.run([arg.program, arg.graph], input=reqs, capture_output=True, text=True, check=True).stdout.splitlines()]
    rm, rs, ms, note = [], [], [], collections.Counter()
    for (a, b), o in zip(todo, ours):
        v = valhalla(a, b, costing)
        c = {"profile": profile, "from": a, "to": b, "air": round(dist(a, b))}
        if "err" in o or "err" in v:
            note[f"wir: {o.get('err', 'ok')} / Valhalla: {v.get('err', 'ok')}"] += 1
            if "err" in o:
                cases.append(c | {"err": o["err"], "theirs": v.get("m"), "why": explain(v["line"], profile == "bike") if "line" in v else None})
            continue
        r = o["ok"]["routes"][0]
        ms.append(o["ok"]["ms"])
        rm.append(r["len_m"] / v["m"]); rs.append(r["dur_s"] / v["s"])
        if abs(rm[-1] - 1) > 0.15:
            cases.append(c | {"ratio": round(rm[-1], 3), "time_ratio": round(rs[-1], 3), "ours": round(r["len_m"]), "theirs": round(v["m"]), "warn": r["warn"],
                              "why": explain(v["line"], profile == "bike"), "push": round(sum(s["len_m"] for s in r["segs"] if s["push"]))})
    q = lambda v: "  ".join(f"{sorted(v)[min(len(v) - 1, int(p * len(v)))]:.3f}" for p in (0.05, 0.25, 0.5, 0.75, 0.95))
    print(f"{profile}: {len(rm)} von {arg.n} Paaren verglichen, Ausfälle {dict(note)}")
    print(f"  Quantile 5/25/50/75/95 %   Länge {q(rm)}   Dauer {q(rs)}")
    print(f"  Länge innerhalb 5 %: {sum(abs(x - 1) <= 0.05 for x in rm) / len(rm):.0%}, 15 %: {sum(abs(x - 1) <= 0.15 for x in rm) / len(rm):.0%}; Rechenzeit Median/Max {sorted(ms)[len(ms) // 2]:.0f}/{max(ms):.0f} ms")
print(f"{len(cases)} Fälle über 15 % oder ohne Route")
for c in sorted(cases, key=lambda c: -abs(c.get("ratio", 9) - 1)):
    print(json.dumps(c, ensure_ascii=False))
if arg.out:
    json.dump(cases, open(arg.out, "w"), ensure_ascii=False)
