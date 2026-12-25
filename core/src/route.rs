//! Von zwei Punkten zu fertigen Routen: einrasten, Teilgraph bilden, lösen.

use crate::api::{Err, Kind, LatLon, Profile, RoundReq, RouteReq, Routes, Warn};
use crate::cost::{Ctx, bearing, dist};
use crate::describe;
use crate::format::{Edge, Graph, Node, REV};
use crate::solve::{Arc, Item, NONE, Path, Sub};
use crate::sun;
use std::collections::{BinaryHeap, HashMap, HashSet};

/// Gewicht der reinen Zeit gegenüber der Unlust: klein = Umwege lohnen sich eher.
const LAMBDA_SCENIC: f64 = 0.08;
const LAMBDA_BALANCED: f64 = 0.4;
/// Mit fester Ankunftszeit darf die freie Zeit ausgeschöpft werden.
const LAMBDA_FREE: f64 = 0.03;
/// Obergrenze der Label-Suche; darüber wird die Restlücke gemeldet.
const LABELS: usize = 60_000;

pub struct Region {
    pub g: Graph,
    grid: Grid,
    /// Mehr besuchte Knoten gelten als zu weit (Handy); der Server setzt mehr.
    pub max_nodes: usize,
}

/// Kanten je Rasterzelle, zum Einrasten.
struct Grid {
    first: Vec<u32>,
    edges: Vec<u32>,
    lat0: i32,
    lon0: i32,
    w: i32,
    h: i32,
}
const CELL: i32 = 30_000; // 0,003° ≈ 330 m

impl Grid {
    fn new(g: &Graph) -> Grid {
        let (mut lo, mut hi) = ((i32::MAX, i32::MAX), (i32::MIN, i32::MIN));
        for n in g.nodes() {
            lo = (lo.0.min(n.lat), lo.1.min(n.lon));
            hi = (hi.0.max(n.lat), hi.1.max(n.lon));
        }
        if lo.0 > hi.0 {
            lo = (0, 0);
            hi = (0, 0);
        }
        let mut s = Grid { first: vec![], edges: vec![], lat0: lo.0, lon0: lo.1, w: (hi.1 - lo.1) / CELL + 1, h: (hi.0 - lo.0) / CELL + 1 };
        let mut items: Vec<(u32, u32)> = vec![];
        let nodes = g.nodes();
        for (i, e) in g.edges().iter().enumerate() {
            let mut p = nodes[e.a as usize];
            for q in g.geom(i as u32).iter().chain([&nodes[e.b as usize]]) {
                let ((y0, x0), (y1, x1)) = (s.cell(p), s.cell(*q));
                for y in y0.min(y1)..=y0.max(y1) {
                    for x in x0.min(x1)..=x0.max(x1) {
                        let c = ((y * s.w + x) as u32, i as u32);
                        if items.last() != Some(&c) {
                            items.push(c);
                        }
                    }
                }
                p = *q;
            }
        }
        items.sort_unstable();
        items.dedup();
        s.first = vec![0; (s.w * s.h) as usize + 1];
        for (c, _) in &items {
            s.first[*c as usize + 1] += 1;
        }
        for i in 1..s.first.len() {
            s.first[i] += s.first[i - 1];
        }
        s.edges = items.into_iter().map(|i| i.1).collect();
        s
    }
    fn cell(&self, p: Node) -> (i32, i32) {
        (((p.lat - self.lat0) / CELL).clamp(0, self.h - 1), ((p.lon - self.lon0) / CELL).clamp(0, self.w - 1))
    }
    fn at(&self, y: i32, x: i32) -> &[u32] {
        if y < 0 || x < 0 || y >= self.h || x >= self.w {
            return &[];
        }
        let c = (y * self.w + x) as usize;
        &self.edges[self.first[c] as usize..self.first[c + 1] as usize]
    }
}

#[derive(Clone, Copy, Debug)]
pub struct Snap {
    pub edge: u32,
    /// Anteil der Kantenlänge von a aus.
    pub frac: f32,
    pub at: LatLon,
    pub off_m: f64,
}

pub fn deg(n: Node) -> LatLon {
    [n.lat as f64 * 1e-7, n.lon as f64 * 1e-7]
}

/// Nächster Punkt auf der Strecke a–b: (Anteil, Abstand in m).
pub fn project(p: LatLon, a: LatLon, b: LatLon) -> (f64, f64) {
    let k = p[0].to_radians().cos();
    let (bx, by) = ((b[1] - a[1]) * k, b[0] - a[0]);
    let (px, py) = ((p[1] - a[1]) * k, p[0] - a[0]);
    let l = bx * bx + by * by;
    let t = if l > 0.0 { ((px * bx + py * by) / l).clamp(0.0, 1.0) } else { 0.0 };
    (t, (px - t * bx).hypot(py - t * by) * 111_195.0)
}

/// Ein Stück der fertigen Route: Kante, Richtung, Anfang und Ende als Anteil von a aus.
#[derive(Clone, Copy, Debug)]
pub struct Piece {
    pub edge: u32,
    pub rev: bool,
    pub from: f32,
    pub to: f32,
}

/// Teilgraph rund um Start und Ziel; die letzten beiden Knoten sind Start und Ziel selbst.
struct Local {
    sub: Sub,
    s: u32,
    e: u32,
    from: Snap,
    to: Snap,
    /// Wegegraph-Knoten je Teilgraph-Knoten.
    nodes: Vec<u32>,
}

impl Region {
    pub fn new(g: Graph, max_nodes: usize) -> Region {
        Region { grid: Grid::new(&g), g, max_nodes }
    }

    pub fn contains(&self, p: LatLon) -> bool {
        let [s, w, n, e] = self.g.meta.bbox;
        p[0] >= s && p[0] <= n && p[1] >= w && p[1] <= e
    }

    pub fn snap(&self, p: LatLon, ctx: &Ctx, max_m: f64) -> Option<Snap> {
        let me = Node { lat: (p[0] * 1e7) as i32, lon: (p[1] * 1e7) as i32 };
        let (cy, cx) = self.grid.cell(me);
        let mut best: Option<Snap> = None;
        let cell_m = CELL as f64 * 1e-7 * 111_195.0 * p[0].to_radians().cos();
        for ring in 0..=(max_m / cell_m) as i32 + 1 {
            // Alles in weiter außen liegenden Ringen ist mindestens so weit weg.
            if best.is_some_and(|b| b.off_m < (ring - 1) as f64 * cell_m) {
                break;
            }
            for y in cy - ring..=cy + ring {
                let step = if (y - cy).abs() == ring { 1 } else { (2 * ring).max(1) };
                for x in (cx - ring..=cx + ring).step_by(step as usize) {
                    for &i in self.grid.at(y, x) {
                        let e = &self.g.edges()[i as usize];
                        if !ctx.allowed(e, false) && !ctx.allowed(e, true) {
                            continue;
                        }
                        self.snap_edge(p, i, &mut best);
                    }
                }
            }
        }
        best.filter(|b| b.off_m <= max_m)
    }

    fn snap_edge(&self, p: LatLon, i: u32, best: &mut Option<Snap>) {
        let line = self.g.line(i, false);
        let (mut m, mut hit) = (0.0, None);
        for w in line.windows(2) {
            let (a, b) = (deg(w[0]), deg(w[1]));
            let (t, off) = project(p, a, b);
            let len = dist(a, b);
            if best.is_none_or(|b| off < b.off_m) {
                let at = [a[0] + t * (b[0] - a[0]), a[1] + t * (b[1] - a[1])];
                *best = Some(Snap { edge: i, frac: 0.0, at, off_m: off });
                hit = Some(m + t * len);
            }
            m += len;
        }
        if let (Some(h), Some(b)) = (hit, best) {
            b.frac = if m > 0.0 { (h / m) as f32 } else { 0.0 };
        }
    }

    /// Dauer von (oder mit `back` zu) den Startpunkten je Knoten. `limit` darf sich beim Suchen verkleinern.
    fn reach(&self, ctx: &Ctx, seeds: &[(u32, f32)], back: bool, mut limit: impl FnMut(u32, f32) -> bool) -> Option<Vec<f32>> {
        let mut d = vec![f32::INFINITY; self.g.nodes().len()];
        let mut heap = BinaryHeap::new();
        for &(n, t) in seeds {
            if t < d[n as usize] {
                d[n as usize] = t;
                heap.push(Item(t as f64, n));
            }
        }
        let mut count = 0;
        while let Some(Item(t, n)) = heap.pop() {
            let t = t as f32;
            if t > d[n as usize] {
                continue;
            }
            if !limit(n, t) {
                d[n as usize] = f32::INFINITY;
                continue;
            }
            count += 1;
            if count > self.max_nodes {
                return None;
            }
            for h in self.g.out(n) {
                let rev = (h.edge & REV != 0) != back;
                let e = &self.g.edges()[(h.edge & !REV) as usize];
                let Some(c) = ctx.time(e, rev) else { continue };
                if t + c < d[h.to as usize] {
                    d[h.to as usize] = t + c;
                    heap.push(Item((t + c) as f64, h.to));
                }
            }
        }
        Some(d)
    }

    /// Kosten einer Halbkante mit Richtung für den Schatten.
    fn arc(&self, ctx: &Ctx, half: u32, from: u32, to: u32, part: f32) -> Option<Arc> {
        let (i, rev) = (half & !REV, half & REV != 0);
        let e: &Edge = &self.g.edges()[i as usize];
        let dir = if ctx.heat > 0.0 { bearing(self.g.nodes()[e.a as usize], self.g.nodes()[e.b as usize]) } else { 0.0 };
        let c = ctx.cost(e, rev, dir)?;
        Some(Arc { from, to, t: c.t * part, safe: c.safe * part, pain: c.pain * part, id: half })
    }

    /// Bögen vom Einrastpunkt zu den Kantenenden (bzw. umgekehrt): (Knoten, Halbkante, Anteil).
    fn ends(&self, s: Snap, leaving: bool) -> [(u32, u32, f32); 2] {
        let e = &self.g.edges()[s.edge as usize];
        if leaving {
            [(e.b, s.edge, 1.0 - s.frac), (e.a, s.edge | REV, s.frac)]
        } else {
            [(e.a, s.edge, s.frac), (e.b, s.edge | REV, 1.0 - s.frac)]
        }
    }

    fn seeds(&self, ctx: &Ctx, s: Snap, leaving: bool) -> Vec<(u32, f32)> {
        self.ends(s, leaving)
            .into_iter()
            .filter_map(|(n, h, part)| ctx.time(&self.g.edges()[s.edge as usize], h & REV != 0).map(|t| (n, t * part)))
            .collect()
    }

    /// Alle Wege, die Start und Ziel innerhalb des Budgets verbinden können.
    fn local(&self, ctx: &Ctx, from: Snap, to: Snap, budget: impl Fn(f64) -> f64, heading: Option<f64>) -> Result<Local, Err> {
        let ends = self.seeds(ctx, to, false);
        let same = (from.edge == to.edge).then(|| {
            let half = if from.frac <= to.frac { from.edge } else { from.edge | REV };
            ctx.time(&self.g.edges()[from.edge as usize], half & REV != 0).map(|t| (half, t * (from.frac - to.frac).abs()))
        });
        let mut quickest = same.flatten().map_or(f32::INFINITY, |s| s.1);
        let mut cap = if quickest.is_finite() { budget(quickest as f64) as f32 } else { f32::INFINITY };
        let tf = self
            .reach(ctx, &self.seeds(ctx, from, true), false, |n, t| {
                for &(e, rest) in &ends {
                    if e == n && t + rest < quickest {
                        quickest = t + rest;
                        cap = budget(quickest as f64) as f32;
                    }
                }
                t <= cap
            })
            .ok_or(Err::TooFar)?;
        if !quickest.is_finite() {
            return Err(Err::NoRoute);
        }
        let tb = self.reach(ctx, &ends, true, |n, t| t + tf[n as usize] <= cap).ok_or(Err::TooFar)?;
        self.build(ctx, from, to, &tf, &tb, cap, heading)
    }

    fn build(&self, ctx: &Ctx, from: Snap, to: Snap, tf: &[f32], tb: &[f32], cap: f32, heading: Option<f64>) -> Result<Local, Err> {
        let mut index = vec![NONE; self.g.nodes().len()];
        let mut nodes = vec![];
        for n in 0..index.len() {
            if tf[n] + tb[n] <= cap {
                index[n] = nodes.len() as u32;
                nodes.push(n as u32);
            }
        }
        let (s, e) = (nodes.len() as u32, nodes.len() as u32 + 1);
        let mut arcs = vec![];
        for (i, &n) in nodes.iter().enumerate() {
            for h in self.g.out(n) {
                let to = index[h.to as usize];
                if to == NONE || h.to == n {
                    continue;
                }
                if let Some(a) = self.arc(ctx, h.edge, i as u32, to, 1.0)
                    && tf[n as usize] + a.t + tb[h.to as usize] <= cap
                {
                    arcs.push(a);
                }
            }
        }
        for (n, h, part) in self.ends(from, true) {
            if index[n as usize] != NONE
                && let Some(mut a) = self.arc(ctx, h, s, index[n as usize], part)
            {
                if let Some(head) = heading {
                    let ed = &self.g.edges()[(h & !REV) as usize];
                    let (p, q) = (self.g.nodes()[ed.a as usize], self.g.nodes()[ed.b as usize]);
                    let dir = if h & REV == 0 { bearing(p, q) } else { bearing(q, p) } as f64;
                    if ((dir - head + 540.0).rem_euclid(360.0) - 180.0).abs() > 110.0 {
                        // Umdrehen kostet etwa eine halbe Minute Überwindung.
                        a.safe += 30.0;
                        a.pain += 30.0;
                    }
                }
                arcs.push(a);
            }
        }
        for (n, h, part) in self.ends(to, false) {
            if index[n as usize] != NONE {
                arcs.extend(self.arc(ctx, h, index[n as usize], e, part));
            }
        }
        if from.edge == to.edge {
            let half = if from.frac <= to.frac { from.edge } else { from.edge | REV };
            arcs.extend(self.arc(ctx, half, s, e, (from.frac - to.frac).abs()));
        }
        Ok(Local { sub: Sub::new(nodes.len() + 2, arcs), s, e, from, to, nodes })
    }

    fn pieces(&self, l: &Local, p: &[u32]) -> Vec<Piece> {
        p.iter()
            .map(|&i| {
                let a = &l.sub.arcs[i as usize];
                let (edge, rev) = (a.id & !REV, a.id & REV != 0);
                let (start, end) = if rev { (1.0, 0.0) } else { (0.0, 1.0) };
                Piece {
                    edge,
                    rev,
                    from: if a.from == l.s { l.from.frac } else { start },
                    to: if a.to == l.e { l.to.frac } else { end },
                }
            })
            .collect()
    }

    pub fn route(&self, r: &RouteReq) -> Result<Routes, Err> {
        if !self.contains(r.from) || !self.contains(r.to) {
            return Err(Err::OutsideRegion);
        }
        let air = dist(r.from, r.to);
        // Tageslicht zur Mitte der Strecke, nicht nur beim Losgehen.
        let speed = if r.profile == Profile::Foot { 1.1 } else { 3.5 };
        let ctx = Ctx::new(r.profile, r.taste, r.time + (air / speed * 0.6) as i64, r.from);
        let from = self.snap(r.from, &ctx, 1500.0).ok_or(Err::NoWayStart)?;
        let to = self.snap(r.to, &ctx, 1500.0).ok_or(Err::NoWayEnd)?;
        if dist(from.at, to.at) < 10.0 {
            return Err(Err::TooClose);
        }
        let limit = |t: f64| (t * 1.6 + 900.0).min(t + 2700.0);
        // Für jede Art derselbe Ausschnitt: sonst liefert „nur Direct“ eine andere Route als die Auswahl.
        let widest = |t: f64| match r.max_s {
            Some(m) => m.min(4.0 * t + 1800.0).max(t),
            None => limit(t),
        };
        let l = self.local(&ctx, from, to, widest, r.heading)?;
        let direct = {
            let t = l.sub.tree(l.s, false, l.e, |a| a.safe as f64);
            l.sub.path(&t, l.e, false).ok_or(Err::NoRoute)?
        };
        let time = |p: &Path| l.sub.sum(p, |a| a.t as f64);
        let base = time(&direct);
        let late = r.max_s.is_some_and(|m| base > m);
        let free = r.max_s.filter(|_| !late).map(|m| m.min(4.0 * base + 1800.0));
        let wanted = match r.only {
            Some(k) => vec![k],
            None => vec![Kind::Scenic, Kind::Balanced, Kind::Direct],
        };
        let mut out = Routes { region: self.g.meta.id.clone(), ..Routes::default() };
        let mut taken: Vec<Path> = vec![];
        for kind in wanted {
            let path = match kind {
                Kind::Direct | Kind::Round => direct.clone(),
                Kind::Scenic | Kind::Balanced => {
                    let (lambda, budget) = match (kind, free) {
                        (Kind::Scenic, Some(f)) => (LAMBDA_FREE, f),
                        (Kind::Scenic, None) => (LAMBDA_SCENIC, limit(base)),
                        (_, f) => (LAMBDA_BALANCED, (base * 1.25 + 180.0).min(f.unwrap_or(f64::INFINITY))),
                    };
                    let s = l.sub.constrained(l.s, l.e, lambda, budget.max(base), LABELS).ok_or(Err::NoRoute)?;
                    out.gap = f64::max(out.gap, s.gap);
                    if kind == Kind::Scenic { self.detour(&l, s.path, lambda, budget.max(base)) } else { s.path }
                }
            };
            // Fast gleiche Wege nur einmal anbieten.
            if taken.iter().any(|t| overlap(&l.sub, t, &path) > 0.9 && (time(t) - time(&path)).abs() < 0.05 * base) {
                continue;
            }
            let mut route = describe::route(self, &ctx, kind, &self.pieces(&l, &path));
            if late {
                route.warn.push(Warn::Late);
            }
            if from.off_m > 50.0 || to.off_m > 50.0 {
                route.warn.push(Warn::FarSnap);
            }
            out.routes.push(route);
            taken.push(path);
        }
        Ok(out)
    }

    /// Die kleinste Summe geht nie freiwillig ans Meer, wenn Start und Ziel abseits liegen: Jede zusätzliche
    /// Minute kostet. Darum gegen Wege über schöne Zwischenorte antreten lassen, gemessen je Minute.
    fn detour(&self, l: &Local, plain: Path, lambda: f64, budget: f64) -> Path {
        const CANDIDATES: usize = 10;
        const CELL_M: f64 = 350.0;
        let w = |a: &Arc| a.pain as f64 + lambda * a.t as f64;
        let time = |p: &[u32]| l.sub.sum(p, |a| a.t as f64);
        let (there, home) = (l.sub.tree(l.s, false, NONE, w), l.sub.tree(l.e, true, NONE, w));
        let (go, back) = (self.along(l, &there, false), self.along(l, &home, true));
        let base = time(&plain);
        let rate = |pain: f64, t: f64| pain / t + 0.06 * (t / base - 1.0);
        let mut cells: HashMap<(i32, i32), (f64, u32)> = HashMap::new();
        for (i, &n) in l.nodes.iter().enumerate() {
            let t = go[i] + back[i];
            if !t.is_finite() || t > budget {
                continue;
            }
            let r = rate(there.dist[i] + home.dist[i], t);
            let p = deg(self.g.nodes()[n as usize]);
            let step = CELL_M / 111_195.0;
            let cell = ((p[0] / step) as i32, (p[1] * l.from.at[0].to_radians().cos() / step) as i32);
            let best = cells.entry(cell).or_insert((f64::INFINITY, NONE));
            if (r, i as u32) < *best {
                *best = (r, i as u32);
            }
        }
        let mut turn: Vec<(f64, u32)> = cells.into_values().collect();
        turn.sort_by(|a, b| a.0.total_cmp(&b.0).then(a.1.cmp(&b.1)));
        let pain = |p: &[u32]| l.sub.sum(p, w);
        // Der Umweg muss deutlich schöner sein, sonst bleibt es beim einfachen Weg.
        let mut best = (0.85 * rate(pain(&plain), base), plain);
        for (_, n) in turn.into_iter().take(CANDIDATES) {
            let Some(out) = l.sub.path(&there, n, false) else { continue };
            let used: HashSet<u32> = out.iter().map(|&i| l.sub.arcs[i as usize].id & !REV).collect();
            let again = |a: &Arc| used.contains(&(a.id & !REV));
            let rest = l.sub.tree(n, false, l.e, |a| w(a) * if again(a) { 5.0 } else { 1.0 });
            let Some(rest) = l.sub.path(&rest, l.e, false) else { continue };
            let twice = l.sub.sum(&rest, |a| if again(a) { a.t as f64 } else { 0.0 });
            let path: Path = out.into_iter().chain(rest).collect();
            let t = time(&path);
            let r = rate(pain(&path), t) + 1.5 * twice / t;
            if t <= budget && r < best.0 {
                best = (r, path);
            }
        }
        best.1
    }

    /// Rundwege: schöner Weg zu einem Umkehrpunkt, zurück möglichst auf anderen Wegen.
    pub fn round(&self, r: &RoundReq) -> Result<Routes, Err> {
        if !self.contains(r.from) {
            return Err(Err::OutsideRegion);
        }
        if !(300.0..=6.0 * 3600.0).contains(&r.dur_s) {
            return Err(Err::BadRequest);
        }
        let ctx = Ctx::new(r.profile, r.taste, r.time + (r.dur_s * 0.6) as i64, r.from);
        let at = self.snap(r.from, &ctx, 1500.0).ok_or(Err::NoWayStart)?;
        let cap = r.dur_s as f32;
        let tf = self.reach(&ctx, &self.seeds(&ctx, at, true), false, |_, t| t <= cap * 0.6).ok_or(Err::TooFar)?;
        let tb = self.reach(&ctx, &self.seeds(&ctx, at, false), true, |n, t| t + tf[n as usize] <= cap).ok_or(Err::TooFar)?;
        let l = self.build(&ctx, at, at, &tf, &tb, cap, None)?;
        let w = |a: &Arc| a.pain as f64 + LAMBDA_SCENIC * a.t as f64;
        let there = l.sub.tree(l.s, false, NONE, w);
        let sunset = sun::next_sunset(r.time, r.from[0], r.from[1]).map(|s| (s - r.time) as f64);

        // Je Himmelsrichtung und Entfernung den angenehmsten Umkehrpunkt.
        const DIRS: usize = 12;
        const RINGS: usize = 3;
        let mut turn = [(f64::INFINITY, NONE); DIRS * RINGS];
        let time = self.along(&l, &there, false);
        for (i, &n) in l.nodes.iter().enumerate() {
            let (t, c) = (time[i], there.dist[i]);
            let ring = (t / r.dur_s - 0.26) / 0.08;
            if !c.is_finite() || !(0.0..RINGS as f64).contains(&ring) {
                continue;
            }
            let dir = (bearing_deg(at.at, deg(self.g.nodes()[n as usize])) / 360.0 * DIRS as f64) as usize % DIRS;
            let slot = dir * RINGS + ring as usize;
            let mut score = c / t;
            // Zum Sonnenuntergang an einem Ort mit Aussicht sein.
            if let Some(s) = sunset
                && (t - (s - 300.0)).abs() < 600.0
            {
                let best = self.g.out(n).iter().map(|h| {
                    let f = &self.g.edges()[(h.edge & !REV) as usize].f;
                    f[crate::format::feat::VIEW].max(f[crate::format::feat::SEA])
                });
                score -= 0.3 * best.max().unwrap_or(0) as f64 / 255.0;
            }
            if score < turn[slot].0 {
                turn[slot] = (score, i as u32);
            }
        }
        let mut found: Vec<(f64, Path)> = vec![];
        for (k, &(_, n)) in turn.iter().enumerate().filter(|t| t.1.1 != NONE) {
            let out = l.sub.path(&there, n, false).unwrap_or_default();
            let used: HashSet<u32> = out.iter().map(|&i| l.sub.arcs[i as usize].id & !REV).collect();
            let back = l.sub.tree(n, false, l.e, |a| w(a) * if used.contains(&(a.id & !REV)) { 4.0 } else { 1.0 });
            let Some(home) = l.sub.path(&back, l.e, false) else { continue };
            let again = l.sub.sum(&home, |a| if used.contains(&(a.id & !REV)) { a.t as f64 } else { 0.0 });
            let path: Path = out.into_iter().chain(home).collect();
            let t = l.sub.sum(&path, |a| a.t as f64);
            let miss = (t - r.dur_s).abs() / r.dur_s;
            if miss > 0.2 {
                continue;
            }
            let pain = l.sub.sum(&path, |a| a.pain as f64) / t;
            let luck = (hash(r.seed, k as u32) % 1000) as f64 / 1000.0 * if r.seed == 0 { 0.0 } else { 0.15 };
            found.push((pain + 1.5 * again / t + (miss - 0.08).max(0.0) * 1.5 + luck, path));
        }
        found.sort_by(|a, b| a.0.total_cmp(&b.0));
        let mut out = Routes { region: self.g.meta.id.clone(), ..Routes::default() };
        let mut taken: Vec<Path> = vec![];
        for (_, p) in found {
            if taken.len() < 3 && taken.iter().all(|t| overlap(&l.sub, t, &p) < 0.5) {
                out.routes.push(describe::route(self, &ctx, Kind::Round, &self.pieces(&l, &p)));
                taken.push(p);
            }
        }
        if out.routes.is_empty() { Err(Err::NoRoute) } else { Ok(out) }
    }

    /// Dauer entlang des Baums zu jedem Knoten; `back` für rückwärts gesuchte Bäume.
    fn along(&self, l: &Local, t: &crate::solve::Tree, back: bool) -> Vec<f64> {
        let mut order: Vec<u32> = (0..l.sub.n as u32).filter(|&n| t.dist[n as usize].is_finite()).collect();
        order.sort_unstable_by(|a, b| t.dist[*a as usize].total_cmp(&t.dist[*b as usize]));
        let mut out = vec![f64::INFINITY; l.sub.n];
        for n in order {
            let via = t.via[n as usize];
            out[n as usize] = if via == NONE {
                0.0
            } else {
                let a = &l.sub.arcs[via as usize];
                out[if back { a.to } else { a.from } as usize] + a.t as f64
            };
        }
        out
    }
}

/// Anteil der Zeit von `b`, der auch in `a` vorkommt.
fn overlap(g: &Sub, a: &[u32], b: &[u32]) -> f64 {
    let ids: HashSet<u32> = a.iter().map(|&i| g.arcs[i as usize].id & !REV).collect();
    let all = g.sum(b, |x| x.t as f64);
    g.sum(b, |x| if ids.contains(&(x.id & !REV)) { x.t as f64 } else { 0.0 }) / all.max(1e-9)
}

pub fn bearing_deg(a: LatLon, b: LatLon) -> f64 {
    let k = a[0].to_radians().cos();
    ((b[1] - a[1]) * k).atan2(b[0] - a[0]).to_degrees().rem_euclid(360.0)
}

fn hash(a: u32, b: u32) -> u32 {
    let mut x = (a.wrapping_mul(0x9E37_79B9)) ^ b.wrapping_mul(0x85EB_CA6B);
    x ^= x >> 15;
    x = x.wrapping_mul(0x2C1B_3C6D);
    x ^ (x >> 13)
}
