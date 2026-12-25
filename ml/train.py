"""Vergleicht Konstante, Regel, lineares Modell und Gradient Boosting auf räumlich getrennten Blöcken
und schreibt das Endmodell. Aufruf: train.py [--final]"""
import json, sys
import lightgbm as lgb
import numpy as np
from scipy.stats import spearmanr
from sklearn.linear_model import RidgeCV
from sklearn.preprocessing import QuantileTransformer
from common import *

n, x, f, pos, votes = son()
y = np.array([v.mean() for v in votes])
k = np.array([len(v) for v in votes])
var = np.array([v.var(ddof=1) for v in votes])
city = x[:, X.index("built_600")] > 0.12
km = np.c_[pos[:, 0] * 111.2, pos[:, 1] * 111.2 * np.cos(np.radians(54.5))]
block = np.unique((km // 100).astype(int), axis=0, return_inverse=True)[1].ravel()
fold = np.random.default_rng(1).permutation(block.max() + 1)[block] % 5
AREAS = dict(Schottland=pos[:, 0] > 55.4, Wales=(pos[:, 1] < -3) & (pos[:, 0] < 53.5) & (pos[:, 0] > 51.35),
             Suedwest=(pos[:, 1] < -2.4) & (pos[:, 0] < 51.3), Suedost=(pos[:, 1] > -1) & (pos[:, 0] < 52.2))

# Vorzeichen, die überall gelten sollen; ohne sie lernt das Modell britische Eigenheiten.
UP = "water_150 water_600 beach_150 beach_600 sea_view sea_600 cliff_600 viewpoint_300 historic_150 historic_600 ped_150 tree_150 tree_600 relief drop".split()
DOWN = "ugly_150 ugly_600 noise_db power_300 built_600".split()
MONO = [(c in UP) - (c in DOWN) for c in X]


def boost(tx, ty, w, rounds=500, mono=True, **more):
    p = dict(objective="l2", learning_rate=0.05, num_leaves=31, min_data_in_leaf=200, feature_fraction=0.5, bagging_fraction=0.7,
             bagging_freq=1, lambda_l2=5, max_bin=127, num_threads=3, verbose=-1, seed=1, deterministic=True, force_row_wise=True)
    if mono:
        p |= dict(monotone_constraints=MONO, monotone_constraints_method="intermediate")
    return lgb.train(p | more, lgb.Dataset(tx, ty, weight=w, feature_name=X), rounds)


def linear(tx, ty, w):
    q = QuantileTransformer(n_quantiles=200, subsample=50_000, random_state=1).fit(tx)
    z = lambda a: np.c_[a, q.transform(a)] / scale
    scale = 1
    scale = z(tx).std(0) + 1e-6
    m = RidgeCV(np.logspace(0, 4, 5)).fit(z(tx), ty, sample_weight=w)
    return lambda a: m.predict(z(a))


def scores(p, m):
    e = p[m] - y[m]
    return f"{spearmanr(p[m], y[m])[0]:.3f} {1 - (e**2).sum() / ((y[m] - y[m].mean())**2).sum():6.3f} {abs(e).mean():.3f}"


def line(name, p, m):
    print(f"{name:34s} | {scores(p, m)} | Stadt {scores(p, m & city)}", flush=True)


# Gewicht nach Stimmenzahl: Streuung des Bildmittels = Restfehler + Bewerterstreuung / Stimmen.
noise = var.mean()
weight = 1 / (1.0 + noise / k)

if __name__ == "__main__" and "--final" not in sys.argv:
    err = var / k
    for tag, m in [("alle", y > 0), ("Stadt", city)]:
        rel = 1 - err[m].mean() / y[m].var()
        print(f"{tag}: {m.sum()} Fotos, Mittel {y[m].mean():.2f}, Streuung {y[m].std():.2f}, Bewerterstreuung {var[m].mean()**.5:.2f}, "
              f"Decke R² {rel:.3f}, Decke Korrelation {rel**.5:.3f}")
    print(f"{len(set(block))} Blöcke\n{'':34s} | Spearman R² MAE")
    out = {name: np.zeros(len(y)) for name in ["Konstante", "Regel (linear skaliert)", "Linear", "Boosting ohne Gewicht", "Boosting ohne Vorzeichen", "Boosting"]}
    for i in range(5):
        a, b = fold != i, fold == i
        w = weight[a]
        out["Konstante"][b] = y[a].mean()
        s, c = np.polyfit(rule(f[a]), y[a], 1)
        out["Regel (linear skaliert)"][b] = rule(f[b]) * s + c
        out["Linear"][b] = linear(x[a], y[a], w)(x[b])
        out["Boosting ohne Gewicht"][b] = boost(x[a], y[a], None).predict(x[b])
        out["Boosting ohne Vorzeichen"][b] = boost(x[a], y[a], w, mono=False).predict(x[b])
        out["Boosting"][b] = boost(x[a], y[a], w).predict(x[b])
    for name, p in out.items():
        line(name, p, y > 0)
    np.save(f"{WORK}/cv.npy", out["Boosting"])
    for area, b in AREAS.items():
        a = ~b
        s, c = np.polyfit(rule(f[a]), y[a], 1)
        for name, p in [("Regel", rule(f) * s + c), ("Linear", linear(x[a], y[a], weight[a])(x)), ("Boosting", boost(x[a], y[a], weight[a]).predict(x))]:
            line(f"ohne {area}: {name} ({b.sum()})", p, b)
