"""Unabhängige Prüfung: Liegen ausgeschilderte Wander-/Radrouten auf höher bewerteten Wegen als
Nachbarwege gleicher Klasse im selben 1-km-Quadrat? 0,5 = Zufall."""
import pickle, sys
from collections import defaultdict
import numpy as np
from common import *


def strata(region):
    ways = pickle.load(open(f"{WORK}/{region}.pkl", "rb"))[0]
    n, x, f, _ = load(f"{WORK}/{region}.f32")
    groups = defaultdict(lambda: ([], []))
    for row, i in enumerate(n):
        w = ways[i]
        c = w[7]
        length = sum(np.hypot(a[0] - b[0], (a[1] - b[1]) * 0.7) for a, b in zip(c, c[1:])) * 111195
        if length < 40 or w[5] in ("private", "no"):
            continue
        kind = "sidewalk" if w[4] in ("sidewalk", "crossing") else w[1]
        lat, lon = c[len(c) // 2]
        cell = int(lat * 111.2), int(lon * 111.2 * np.cos(np.radians(lat)))
        groups[cell, kind][bool(w[8])].append(row)
    return n, x, f, {k: v for k, v in groups.items() if v[0] and v[1]}


def auc(score, groups):
    """Paarweise Trefferquote, Quadrate gleich gewichtet nach Wurzel der Paarzahl; dazu 95-%-Bereich über Quadrate."""
    cells = defaultdict(lambda: [0.0, 0.0])
    for (cell, _), (no, yes) in groups.items():
        a, b = score[yes][:, None], score[no][None]
        w = (len(no) * len(yes)) ** 0.5
        cells[cell][0] += ((a > b) + 0.5 * (a == b)).mean() * w
        cells[cell][1] += w
    v = np.array(list(cells.values()))
    pick = np.random.default_rng(1).integers(0, len(v), (1000, len(v)))
    boot = v[pick].sum(1)
    lo, hi = np.percentile(boot[:, 0] / boot[:, 1], [2.5, 97.5])
    return v[:, 0].sum() / v[:, 1].sum(), lo, hi
