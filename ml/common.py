"""Gemeinsames für Training und Prüfung. Zwischenstände liegen außerhalb des Repos."""
import glob, os, re
import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
DATA = os.path.expanduser("~/build/umweg/data")
WORK = os.path.expanduser("~/build/umweg/ml/work")
FEAT = "sea water green forest historic view quiet tree_shade canyon lively remote ugly".split()
_src = open(f"{HERE}/../packer/src/features.rs").read()
X = re.findall(r'"(\w+)"', _src[_src.index("X_NAMES"):_src.index("pub const X:")])


def load(*files):
    """Ausgabe von `packer/src/bin/features.rs`: Nummer, Modelleingang, Merkmale 0..1, Bodenhöhe."""
    a = np.concatenate([np.fromfile(f, "<f4").reshape(-1, len(X) + len(FEAT) + 2) for f in files])
    n, first = np.unique(a[:, 0], return_index=True)
    a = a[first]
    return n.astype(int), a[:, 1:1 + len(X)], a[:, 1 + len(X):-1] / 255, a[:, -1]


def son():
    """ScenicOrNot: Merkmale und Stimmen in gleicher Reihenfolge."""
    n, x, f, _ = load(*glob.glob(f"{WORK}/son-*.f32"))
    rows = {int(r[0]): r for r in (l.split("\t") for l in open(f"{DATA}/son/votes.tsv").read().splitlines()[1:])}
    r = [rows[i] for i in n]
    votes = [np.array(q[5].split(","), float) for q in r]
    return n, x, f, np.array([[float(q[1]), float(q[2])] for q in r]), votes


# Vorab festgelegt, nicht angepasst: was man an einem Weg allgemein schön findet.
RULE = dict(sea=0.35, water=0.25, green=0.2, forest=0.1, historic=0.3, view=0.2, quiet=0.25, ugly=-0.35)
RULE_BASE = 0.1


def rule(f):
    return RULE_BASE + sum(w * f[:, FEAT.index(k)] for k, w in RULE.items())
