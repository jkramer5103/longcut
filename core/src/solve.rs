//! Most scenic way within a time budget on a small, dense subgraph.
//!
//! This is the resource-constrained shortest path problem (NP-hard). Approach:
//! 1. Search without budget. If the result fits, it is optimal.
//! 2. Lagrangian relaxation (LARAC): choose the price `mu` per second so that the budget just bites.
//!    Gives a valid way and a lower bound.
//! 3. Close the gap: label search with Pareto dominance and the bounds from 1 and 2.
//!    If it runs to the end, the result is provably optimal; else the remaining gap is reported.

use std::cmp::Ordering;
use std::collections::BinaryHeap;

#[derive(Clone, Copy, Debug)]
pub struct Arc {
    pub from: u32,
    pub to: u32,
    pub t: f32,
    pub safe: f32,
    pub pain: f32,
    /// Half-edge id of the caller.
    pub id: u32,
}

/// Directed subgraph, linked in both directions.
#[derive(Debug)]
pub struct Sub {
    pub arcs: Vec<Arc>,
    fwd: Csr,
    bwd: Csr,
    pub n: usize,
}

#[derive(Debug)]
struct Csr {
    first: Vec<u32>,
    arc: Vec<u32>,
}
impl Csr {
    fn new(n: usize, arcs: &[Arc], key: impl Fn(&Arc) -> u32) -> Csr {
        let mut first = vec![0u32; n + 1];
        for a in arcs {
            first[key(a) as usize + 1] += 1;
        }
        for i in 0..n {
            first[i + 1] += first[i];
        }
        let mut at = first.clone();
        let mut arc = vec![0; arcs.len()];
        for (i, a) in arcs.iter().enumerate() {
            let s = &mut at[key(a) as usize];
            arc[*s as usize] = i as u32;
            *s += 1;
        }
        Csr { first, arc }
    }
    fn of(&self, n: u32) -> &[u32] {
        &self.arc[self.first[n as usize] as usize..self.first[n as usize + 1] as usize]
    }
}

pub const NONE: u32 = u32::MAX;

#[derive(PartialEq)]
pub(crate) struct Item(pub f64, pub u32);
impl Eq for Item {}
impl Ord for Item {
    fn cmp(&self, o: &Self) -> Ordering {
        o.0.total_cmp(&self.0).then(o.1.cmp(&self.1))
    }
}
impl PartialOrd for Item {
    fn partial_cmp(&self, o: &Self) -> Option<Ordering> {
        Some(self.cmp(o))
    }
}

/// Result of a search: distance per node and the arc used to get there.
pub struct Tree {
    pub dist: Vec<f64>,
    pub via: Vec<u32>,
}

/// Way as arc numbers.
pub type Path = Vec<u32>;

pub struct Solved {
    pub path: Path,
    /// Proven relative gap to the optimum.
    pub gap: f64,
}

impl Sub {
    pub fn new(n: usize, arcs: Vec<Arc>) -> Sub {
        let fwd = Csr::new(n, &arcs, |a| a.from);
        let bwd = Csr::new(n, &arcs, |a| a.to);
        Sub { arcs, fwd, bwd, n }
    }

    /// The arc over half-edge `id` between two nodes.
    pub fn arc(&self, from: u32, to: u32, id: u32) -> Option<u32> {
        self.fwd.of(from).iter().copied().find(|&i| (self.arcs[i as usize].to, self.arcs[i as usize].id) == (to, id))
    }

    /// Dijkstra; `back` searches backwards (distance *to* `src`), `stop` ends on reaching it.
    pub fn tree(&self, src: u32, back: bool, stop: u32, w: impl Fn(&Arc) -> f64) -> Tree {
        let mut dist = vec![f64::INFINITY; self.n];
        let mut via = vec![NONE; self.n];
        let mut heap = BinaryHeap::new();
        dist[src as usize] = 0.0;
        heap.push(Item(0.0, src));
        let csr = if back { &self.bwd } else { &self.fwd };
        while let Some(Item(d, n)) = heap.pop() {
            if d > dist[n as usize] {
                continue;
            }
            if n == stop {
                break;
            }
            for &i in csr.of(n) {
                let a = &self.arcs[i as usize];
                let to = if back { a.from } else { a.to };
                let nd = d + w(a);
                if nd < dist[to as usize] {
                    dist[to as usize] = nd;
                    via[to as usize] = i;
                    heap.push(Item(nd, to));
                }
            }
        }
        Tree { dist, via }
    }

    /// Way from the root to `n` (searched forward) or from `n` to the root (backward).
    pub fn path(&self, t: &Tree, n: u32, back: bool) -> Option<Path> {
        if !t.dist[n as usize].is_finite() {
            return None;
        }
        let (mut p, mut at) = (vec![], n);
        while t.via[at as usize] != NONE {
            let i = t.via[at as usize];
            p.push(i);
            at = if back { self.arcs[i as usize].to } else { self.arcs[i as usize].from };
        }
        if !back {
            p.reverse();
        }
        Some(p)
    }

    pub fn sum(&self, p: &[u32], mut w: impl FnMut(&Arc) -> f64) -> f64 {
        p.iter().map(|&i| w(&self.arcs[i as usize])).sum()
    }

    /// Minimizes `Σ (pain + lambda·t)` subject to `Σ t ≤ budget`. `labels` limits step 3.
    pub fn constrained(&self, s: u32, e: u32, lambda: f64, budget: f64, labels: usize) -> Option<Solved> {
        let budget = budget + 1e-6;
        let cost = |a: &Arc| a.pain as f64 + lambda * a.t as f64;
        let time = |a: &Arc| a.t as f64;
        // Backwards, so the distances are also bounds for step 3.
        let best = self.tree(e, true, NONE, cost);
        let free = self.path(&best, s, true)?;
        if self.sum(&free, time) <= budget {
            return Some(Solved { path: free, gap: 0.0 });
        }
        let quick = self.tree(e, true, NONE, time);
        let mut ok = self.path(&quick, s, true)?;
        if self.sum(&ok, time) > budget {
            return None;
        }
        let mut over = free;
        let (mut mu, mut low, mut dual) = (0.0, best.dist[s as usize], None);
        for _ in 0..12 {
            let (co, to) = (self.sum(&over, cost), self.sum(&over, time));
            let (ck, tk) = (self.sum(&ok, cost), self.sum(&ok, time));
            if to - tk < 1e-9 {
                break;
            }
            mu = (ck - co) / (to - tk);
            let tree = self.tree(e, true, NONE, |a| cost(a) + mu * time(a));
            let p = self.path(&tree, s, true)?;
            let value = tree.dist[s as usize];
            low = f64::max(low, value - mu * budget);
            dual = Some(tree);
            if value >= ck + mu * tk - 1e-7 * ck.abs() {
                break; // both sides equally good: mu is optimal
            }
            if self.sum(&p, time) <= budget { ok = p } else { over = p }
        }
        let mut up = self.sum(&ok, cost);
        let Some(dual) = dual else { return Some(Solved { path: ok, gap: 0.0 }) };

        // Step 3: labels ordered by lower bound, dominated and hopeless ones dropped.
        struct Label {
            c: f64,
            t: f64,
            node: u32,
            arc: u32,
            prev: u32,
        }
        let bound = |n: u32, c: f64, t: f64| {
            let n = n as usize;
            f64::max(c + best.dist[n], c + mu * t + dual.dist[n] - mu * budget)
        };
        let mut all = vec![Label { c: 0.0, t: 0.0, node: s, arc: NONE, prev: NONE }];
        let mut front: Vec<Vec<(f64, f64)>> = vec![vec![]; self.n];
        let mut heap = BinaryHeap::from([Item(bound(s, 0.0, 0.0), 0)]);
        let (mut done, mut cut) = (None, false);
        while let Some(Item(b, li)) = heap.pop() {
            low = f64::max(low, b.min(up));
            if b >= up - 1e-9 {
                low = up;
                break;
            }
            if all.len() > labels {
                cut = true;
                break;
            }
            let (c, t, node) = { let l = &all[li as usize]; (l.c, l.t, l.node) };
            if node == e {
                (up, low, done) = (c, c, Some(li));
                break;
            }
            // A better label may have arrived since this one was queued.
            if front[node as usize].iter().any(|&(c2, t2)| c2 <= c && t2 <= t && (c2, t2) != (c, t)) {
                continue;
            }
            for &i in self.fwd.of(node) {
                let a = &self.arcs[i as usize];
                let (c, t) = (c + cost(a), t + time(a));
                let to = a.to as usize;
                if t + quick.dist[to] > budget {
                    continue;
                }
                let b = bound(a.to, c, t);
                if b >= up || front[to].iter().any(|&(c2, t2)| c2 <= c && t2 <= t) {
                    continue;
                }
                front[to].retain(|&(c2, t2)| !(c <= c2 && t <= t2));
                front[to].push((c, t));
                all.push(Label { c, t, node: a.to, arc: i, prev: li });
                heap.push(Item(b, all.len() as u32 - 1));
            }
        }
        if !cut && done.is_none() {
            low = up; // everything searched, nothing better
        }
        if let Some(mut li) = done {
            ok.clear();
            while all[li as usize].arc != NONE {
                ok.push(all[li as usize].arc);
                li = all[li as usize].prev;
            }
            ok.reverse();
        }
        Some(Solved { path: ok, gap: ((up - low) / up.max(1e-9)).max(0.0) })
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use proptest::prelude::*;

    fn graph() -> impl Strategy<Value = Sub> {
        (3usize..8).prop_flat_map(|n| {
            prop::collection::vec((0..n as u32, 0..n as u32, 1u32..60, 0u32..60), n..n * 4).prop_map(move |v| {
                let arcs = v
                    .into_iter()
                    .filter(|a| a.0 != a.1)
                    .enumerate()
                    .map(|(i, (from, to, t, p))| Arc { from, to, t: t as f32, safe: t as f32, pain: p as f32, id: i as u32 })
                    .collect();
                Sub::new(n, arcs)
            })
        })
    }

    /// Exhaustive search over all simple ways.
    fn brute(g: &Sub, at: u32, e: u32, lambda: f64, left: f64, seen: &mut Vec<u32>) -> f64 {
        if at == e {
            return 0.0;
        }
        seen.push(at);
        let mut best = f64::INFINITY;
        for a in g.arcs.iter().filter(|a| a.from == at) {
            if a.t as f64 <= left && !seen.contains(&a.to) {
                let rest = brute(g, a.to, e, lambda, left - a.t as f64, seen);
                best = best.min(a.pain as f64 + lambda * a.t as f64 + rest);
            }
        }
        seen.pop();
        best
    }

    proptest! {
        #![proptest_config(ProptestConfig::with_cases(4000))]
        #[test]
        fn equals_full_search(g in graph(), budget in 1f64..250.0, lambda in 0f64..2.0) {
            let e = g.n as u32 - 1;
            let want = brute(&g, 0, e, lambda, budget, &mut vec![]);
            match g.constrained(0, e, lambda, budget, 1_000_000) {
                None => prop_assert!(want.is_infinite(), "way missed: {want}"),
                Some(r) => {
                    let got = g.sum(&r.path, |a| a.pain as f64 + lambda * a.t as f64);
                    prop_assert!(g.sum(&r.path, |a| a.t as f64) <= budget + 1e-3, "budget exceeded");
                    prop_assert!((got - want).abs() < 1e-3, "{got} instead of {want}");
                    prop_assert!(r.gap < 1e-6);
                    let mut at = 0;
                    for &i in &r.path { prop_assert_eq!(g.arcs[i as usize].from, at); at = g.arcs[i as usize].to; }
                    prop_assert_eq!(at, e);
                }
            }
        }

        /// With a tight label limit the way may be worse, but never worse than reported.
        #[test]
        fn gap_is_honest(g in graph(), budget in 1f64..250.0, labels in 1usize..6) {
            let e = g.n as u32 - 1;
            let want = brute(&g, 0, e, 0.1, budget, &mut vec![]);
            if let Some(r) = g.constrained(0, e, 0.1, budget, labels) {
                let got = g.sum(&r.path, |a| a.pain as f64 + 0.1 * a.t as f64);
                prop_assert!(g.sum(&r.path, |a| a.t as f64) <= budget + 1e-3);
                prop_assert!(got * (1.0 - r.gap) <= want + 1e-3, "{got} gap {} but optimum {want}", r.gap);
            }
        }
    }
}
