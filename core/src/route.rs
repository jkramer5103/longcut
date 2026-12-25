//! Von zwei Punkten zu fertigen Routen: einrasten, Teilgraph bilden, lösen.

use crate::api::{Camera, CameraKind, CameraReq, Err, Kind, LatLon, Live, Profile, RoundReq, Route, RouteReq, Routes, Warn};
use crate::cost::{Ctx, bearing, dist};
use crate::describe;
use crate::format::{Class, Edge, Graph, Node, REV, access, camera};
use crate::solve::{Arc, Item, NONE, Path, Sub};
use crate::sun;
use std::collections::{BinaryHeap, HashMap, HashSet};
use std::sync::OnceLock;

/// Gewicht der reinen Zeit gegenüber der Unlust: klein = Umwege lohnen sich eher.
const LAMBDA_SCENIC: f64 = 0.08;
const LAMBDA_BALANCED: f64 = 0.4;
/// Mit fester Ankunftszeit darf die freie Zeit ausgeschöpft werden.
const LAMBDA_FREE: f64 = 0.03;
/// Obergrenze der Label-Suche; darüber wird die Restlücke gemeldet.
const LABELS: usize = 60_000;
const MAX_VIA: usize = 10;
/// Weiter abseits gilt ein Zwischenziel als nicht erreichbar.
const VIA_M: f64 = 500.0;

pub struct Region {
    pub g: Graph,
    grid: Grid,
    /// Mehr besuchte Knoten gelten als zu weit (Handy); der Server setzt mehr.
    pub max_nodes: usize,
    /// Knoten im größten Netz freier Autostraßen, erst beim ersten Autoweg berechnet.
    main: OnceLock<Vec<bool>>,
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
    /// Dauer in Sekunden samt Abbiegen und Stau.
    pub t: f32,
}

/// Was für eine Anfrage beim Weiterfahren gilt.
///
/// Zu Fuß, mit Rad und Roller sind die Suchzustände die Knoten. Im Auto hängt das Weiterfahren davon ab,
/// woher man kommt (Abbiegeverbote, Abbiegezeit): Zustand ist die Halbkante, an deren Ende man steht.
struct Query<'a> {
    ctx: &'a Ctx,
    /// Kanten mit `CAR_DEST`, die von Start oder Ziel aus ohne freie Straße erreichbar sind.
    local: HashSet<u32>,
    /// Zeitverlust je Halbkante aus der Verkehrslage, `INFINITY` = gesperrt. Nur fürs Auto belegt.
    live: HashMap<u32, f32>,
}

impl Query<'_> {
    fn car(&self) -> bool {
        self.ctx.profile == Profile::Car
    }
}

/// Zustand „am Ende dieser Halbkante“.
fn state(half: u32) -> u32 {
    (half & !REV) * 2 + u32::from(half & REV != 0)
}
fn half(state: u32) -> u32 {
    (state / 2) | if state % 2 == 1 { REV } else { 0 }
}

/// Letzte Verbindung zum Ziel.
struct Goal {
    state: u32,
    half: u32,
    part: f32,
    turn: f32,
    /// Sekunden vom Zustand bis zum Ziel.
    rest: f32,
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

/// Abschnitt von einem Halt zum nächsten samt kürzestem Weg.
struct Leg {
    l: Local,
    direct: Path,
    /// Dauer des kürzesten Wegs in Sekunden.
    base: f64,
}

/// Spielraum ohne vorgegebene Ankunftszeit.
fn limit(profile: Profile, t: f64) -> f64 {
    match profile {
        Profile::Car => (t * 1.4 + 300.0).min(t + 2700.0),
        _ => (t * 1.6 + 900.0).min(t + 2700.0),
    }
}

impl Region {
    pub fn new(g: Graph, max_nodes: usize) -> Region {
        Region { grid: Grid::new(&g), g, max_nodes, main: OnceLock::new() }
    }

    pub fn contains(&self, p: LatLon) -> bool {
        let [s, w, n, e] = self.g.meta.bbox;
        p[0] >= s && p[0] <= n && p[1] >= w && p[1] <= e
    }

    /// Nächster nutzbarer Weg. `moving` ist die Fahrtrichtung beim Neuberechnen: nur dann
    /// kann man im Auto auf der Autobahn stehen, und nur auf der Fahrbahn in diese Richtung.
    pub fn snap(&self, p: LatLon, ctx: &Ctx, max_m: f64, moving: Option<f64>) -> Option<Snap> {
        let car = ctx.profile == Profile::Car;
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
                        let ways = [ctx.allowed(e, false), ctx.allowed(e, true)];
                        if ways == [false; 2] || car && moving.is_none() && e.class == Class::Motorway as u8 {
                            continue;
                        }
                        self.snap_edge(p, i, moving.filter(|_| car).map(|h| (h, ways)), &mut best);
                    }
                }
            }
        }
        best.filter(|b| b.off_m <= max_m)
    }

    fn snap_edge(&self, p: LatLon, i: u32, moving: Option<(f64, [bool; 2])>, best: &mut Option<Snap>) {
        let line = self.g.line(i, false);
        let (mut m, mut hit) = (0.0, None);
        for w in line.windows(2) {
            let (a, b) = (deg(w[0]), deg(w[1]));
            let (t, off) = project(p, a, b);
            let len = dist(a, b);
            let fits = moving.is_none_or(|(head, ways)| {
                let dir = bearing_deg(a, b);
                ways[0] && angle(dir, head).abs() < 90.0 || ways[1] && angle(dir + 180.0, head).abs() < 90.0
            });
            if fits && best.is_none_or(|b| off < b.off_m) {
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

    fn head(&self, h: u32) -> u32 {
        let e = &self.g.edges()[(h & !REV) as usize];
        if h & REV != 0 { e.a } else { e.b }
    }
    fn tail(&self, h: u32) -> u32 {
        self.head(h ^ REV)
    }

    fn open(&self, q: &Query, h: u32) -> bool {
        let e = &self.g.edges()[(h & !REV) as usize];
        let rev = h & REV != 0;
        q.ctx.allowed(e, rev) && (!q.car() || e.access(rev) & access::CAR != 0 || q.local.contains(&(h & !REV))) && q.live.get(&h).is_none_or(|d| d.is_finite())
    }

    /// Sekunden für diese Halbkante, falls befahrbar.
    fn time(&self, q: &Query, h: u32) -> Option<f32> {
        if !self.open(q, h) {
            return None;
        }
        q.ctx.time(&self.g.edges()[(h & !REV) as usize], h & REV != 0).map(|t| t + q.live.get(&h).copied().unwrap_or(0.0))
    }

    /// Fahrtrichtung am Anfang (`end` = am Ende) der Halbkante.
    pub(crate) fn heading(&self, h: u32, end: bool) -> Option<f32> {
        let (i, rev) = (h & !REV, h & REV != 0);
        let e = &self.g.edges()[i as usize];
        let (a, b) = (self.g.nodes()[e.a as usize], self.g.nodes()[e.b as usize]);
        let geom = self.g.geom(i);
        // In Speicherrichtung betrachten, am Schluss drehen.
        let (p, q) = if end != rev { (geom.last().copied().unwrap_or(a), b) } else { (a, geom.first().copied().unwrap_or(b)) };
        (p != q).then(|| (bearing(p, q) + if rev { 180.0 } else { 0.0 }) % 360.0)
    }

    /// Abbiegezeit im Auto von `from` nach `to`, `None` = verboten.
    fn turn(&self, q: &Query, from: u32, to: u32) -> Option<f32> {
        if self.g.banned(from, to) {
            return None;
        }
        let via = self.head(from);
        let choice = self.g.out(via).iter().any(|x| x.edge != to && x.edge != from ^ REV && self.open(q, x.edge));
        // Wenden nur, wo es nicht weitergeht.
        if to == from ^ REV {
            return (!choice).then_some(30.0);
        }
        if !choice {
            return Some(0.0);
        }
        let (Some(a), Some(b)) = (self.heading(from, true), self.heading(to, false)) else { return Some(0.0) };
        // shortcut: Rechtsverkehr; im Linksverkehr sind die Werte für links und rechts zu tauschen.
        Some(match angle(a as f64, b as f64) {
            x if x.abs() < 30.0 => 0.0,
            x if x.abs() >= 150.0 => 12.0,
            x if x > 0.0 => 4.0,
            _ => 8.0,
        })
    }

    /// Nachbarzustände. Vorwärts: (Zustand, gefahrene Halbkante, Abbiegezeit, Fahrzeit). Mit `back` die
    /// Vorgänger; die Zeiten sind dann die des Schritts von dort hierher.
    fn next(&self, q: &Query, at: u32, back: bool, mut f: impl FnMut(u32, u32, f32, f32)) {
        if !q.car() {
            for x in self.g.out(at) {
                let h = if back { x.edge ^ REV } else { x.edge };
                if let Some(t) = self.time(q, h) {
                    f(x.to, h, 0.0, t);
                }
            }
            return;
        }
        let here = half(at);
        if !back {
            for x in self.g.out(self.head(here)) {
                if let Some(t) = self.time(q, x.edge)
                    && let Some(turn) = self.turn(q, here, x.edge)
                {
                    f(state(x.edge), x.edge, turn, t);
                }
            }
        } else if let Some(t) = self.time(q, here) {
            for x in self.g.out(self.tail(here)) {
                let before = x.edge ^ REV;
                if self.open(q, before)
                    && let Some(turn) = self.turn(q, before, here)
                {
                    f(state(before), here, turn, t);
                }
            }
        }
    }

    fn states(&self, q: &Query) -> usize {
        if q.car() { self.g.edges().len() * 2 } else { self.g.nodes().len() }
    }
    /// Wegegraph-Knoten, an dem ein Zustand steht.
    fn node(&self, q: &Query, at: u32) -> u32 {
        if q.car() { self.head(half(at)) } else { at }
    }

    fn car_bits(&self, i: u32) -> u16 {
        let e = &self.g.edges()[i as usize];
        (e.access(false) | e.access(true)) & access::CARS
    }

    /// Von `seed` aus ohne Anliegerwege erreichbar, mit `back`: die von dort zu `seed` kommen.
    fn flood(&self, seed: u32, back: bool) -> Vec<bool> {
        let mut seen = vec![false; self.g.nodes().len()];
        seen[seed as usize] = true;
        let mut todo = vec![seed];
        while let Some(n) = todo.pop() {
            for x in self.g.out(n) {
                let h = if back { x.edge ^ REV } else { x.edge };
                if self.g.edges()[(h & !REV) as usize].access(h & REV != 0) & access::CAR != 0 && !seen[x.to as usize] {
                    seen[x.to as usize] = true;
                    todo.push(x.to);
                }
            }
        }
        seen
    }

    /// Knoten, zwischen denen man frei hin und zurück kommt: das größte solche Netz.
    fn main_net(&self) -> &[bool] {
        self.main.get_or_init(|| {
            let mut best = (0, vec![false; self.g.nodes().len()]);
            // Ein Startknoten aus dem großen Netz genügt; über die Datei verteilt ist fast jeder einer.
            let edges = self.g.edges();
            let free = |e: &&Edge| (e.access(false) | e.access(true)) & access::CAR != 0;
            let all = edges.iter().filter(free).count();
            let mut used = vec![false; best.1.len()];
            edges.iter().filter(free).for_each(|e| (used[e.a as usize], used[e.b as usize]) = (true, true));
            let half = used.iter().filter(|u| **u).count() / 2;
            for e in edges.iter().filter(free).step_by((all / 16).max(1)) {
                let (to, from) = (self.flood(e.a, false), self.flood(e.a, true));
                let net: Vec<bool> = to.iter().zip(&from).map(|(a, b)| *a && *b).collect();
                let size = net.iter().filter(|n| **n).count();
                if size > best.0 {
                    best = (size, net);
                }
                if best.0 > half {
                    break;
                }
            }
            best.1
        })
    }

    /// Anliegerwege, die zu Start oder Ziel gehören: die dort beginnenden und die, die ein abgetrenntes
    /// freies Straßenstück mit dem übrigen Netz verbinden.
    fn local_ways(&self, seeds: &[u32]) -> HashSet<u32> {
        let main = self.main_net();
        let mut seen: HashSet<u32> = seeds.iter().copied().collect();
        let mut todo: Vec<u32> = seen.iter().copied().collect();
        while let Some(i) = todo.pop() {
            let e = &self.g.edges()[i as usize];
            // Im Hauptnetz endet der Anliegerbereich.
            if self.car_bits(i) & access::CAR != 0 && main[e.a as usize] && main[e.b as usize] {
                continue;
            }
            for x in self.g.out(e.a).iter().chain(self.g.out(e.b)) {
                let j = x.edge & !REV;
                if self.car_bits(j) != 0 && seen.insert(j) {
                    todo.push(j);
                }
            }
        }
        seen.retain(|&i| self.car_bits(i) & access::CAR_DEST != 0);
        seen
    }

    /// Dauer von (oder mit `back` zu) den Startpunkten je Zustand. `limit` darf sich beim Suchen verkleinern.
    fn reach(&self, q: &Query, seeds: &[(u32, f32)], back: bool, mut limit: impl FnMut(u32, f32) -> bool) -> Option<Vec<f32>> {
        let mut d = vec![f32::INFINITY; self.states(q)];
        let mut heap = BinaryHeap::new();
        for &(n, t) in seeds {
            if t < d[n as usize] {
                d[n as usize] = t;
                heap.push(Item(t as f64, n));
            }
        }
        // Im Auto gibt es etwa doppelt so viele Zustände wie Knoten.
        let (mut count, most) = (0, self.max_nodes * if q.car() { 2 } else { 1 });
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
            if count > most {
                return None;
            }
            self.next(q, n, back, |to, _, turn, time| {
                let new = t + turn + time;
                if new < d[to as usize] {
                    d[to as usize] = new;
                    heap.push(Item(new as f64, to));
                }
            });
        }
        Some(d)
    }

    /// Kosten einer Halbkante mit Richtung für den Schatten.
    fn arc(&self, q: &Query, half: u32, from: u32, to: u32, part: f32, turn: f32) -> Option<Arc> {
        let (i, rev) = (half & !REV, half & REV != 0);
        let e: &Edge = &self.g.edges()[i as usize];
        let ctx = q.ctx;
        let dir = if ctx.heat > 0.0 { bearing(self.g.nodes()[e.a as usize], self.g.nodes()[e.b as usize]) } else { 0.0 };
        let c = ctx.cost(e, rev, dir)?;
        // Stau und Abbiegen sind verlorene Zeit, schön ist daran nichts.
        let jam = q.live.get(&half).copied().unwrap_or(0.0);
        let add = |v: f32| (v + jam) * part + turn;
        Some(Arc { from, to, t: add(c.t), safe: add(c.safe), pain: add(c.pain), id: half })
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

    /// Erste Zustände nach dem Losfahren: (Zustand, Sekunden, Halbkante, Anteil).
    fn starts(&self, q: &Query, s: Snap) -> Vec<(u32, f32, u32, f32)> {
        self.ends(s, true).into_iter().filter_map(|(n, h, part)| self.time(q, h).map(|t| (if q.car() { state(h) } else { n }, t * part, h, part))).collect()
    }

    fn goals(&self, q: &Query, s: Snap) -> Vec<Goal> {
        let mut out = vec![];
        for (n, h, part) in self.ends(s, false) {
            let Some(t) = self.time(q, h) else { continue };
            if !q.car() {
                out.push(Goal { state: n, half: h, part, turn: 0.0, rest: t * part });
                continue;
            }
            for x in self.g.out(n) {
                let before = x.edge ^ REV;
                if self.open(q, before)
                    && let Some(turn) = self.turn(q, before, h)
                {
                    out.push(Goal { state: state(before), half: h, part, turn, rest: turn + t * part });
                }
            }
        }
        out
    }

    fn query<'a>(&self, ctx: &'a Ctx, ends: &[u32], live: &[Live]) -> Query<'a> {
        let car = ctx.profile == Profile::Car;
        let local = if car { self.local_ways(ends) } else { HashSet::new() };
        let mut live = if car { self.traffic(live) } else { HashMap::new() };
        // Wer schon auf der gesperrten Strecke steht oder dort wohnt, darf hin und weg.
        live.retain(|h, d| d.is_finite() || !ends.contains(&(h & !REV)));
        Query { ctx, local, live }
    }

    /// Befahrbare Halbkante nahe `p` (≤ 25 m), die in Richtung `head` führt (±45°).
    fn matching(&self, p: LatLon, head: f64) -> Option<u32> {
        let (dy, dx) = (25.0 / 111_195.0, 25.0 / (111_195.0 * p[0].to_radians().cos().max(0.05)));
        let cell = |y: f64, x: f64| self.grid.cell(Node { lat: (y * 1e7) as i32, lon: (x * 1e7) as i32 });
        let ((y0, x0), (y1, x1)) = (cell(p[0] - dy, p[1] - dx), cell(p[0] + dy, p[1] + dx));
        let mut best = (25.0, None);
        for y in y0..=y1 {
            for x in x0..=x1 {
                for &i in self.grid.at(y, x) {
                    let e = &self.g.edges()[i as usize];
                    let drive = [e.access(false), e.access(true)].map(|a| a & access::CARS != 0);
                    if drive == [false; 2] {
                        continue;
                    }
                    let mut a = deg(self.g.nodes()[e.a as usize]);
                    for &n in self.g.geom(i).iter().chain([&self.g.nodes()[e.b as usize]]) {
                        let b = deg(n);
                        let (_, off) = project(p, a, b);
                        if off <= best.0 {
                            let dir = bearing_deg(a, b);
                            if drive[0] && angle(dir, head).abs() <= 45.0 {
                                best = (off, Some(i));
                            } else if drive[1] && angle(dir + 180.0, head).abs() <= 45.0 {
                                best = (off, Some(i | REV));
                            }
                        }
                        a = b;
                    }
                }
            }
        }
        best.1
    }

    /// Verkehrslinien auf Halbkanten abbilden: alle 10 m eine Probe.
    fn traffic(&self, live: &[Live]) -> HashMap<u32, f32> {
        const EVERY: f64 = 10.0;
        // shortcut: nach 500 km Linie ist Schluss; der Rest zählt nicht.
        let mut samples = 50_000u32;
        let mut out: HashMap<u32, f32> = HashMap::new();
        for l in live {
            let delay = l.delay_s.clamp(0.0, 4.0 * 3600.0);
            if !l.closed && (delay.is_nan() || delay <= 0.0) {
                continue;
            }
            let mut hit: HashMap<u32, f64> = HashMap::new();
            for w in l.line.windows(2) {
                let (a, b) = (w[0], w[1]);
                // Weit außerhalb (oder Unsinn) gar nicht erst abtasten.
                if !self.contains(a) && !self.contains(b) {
                    continue;
                }
                let len = dist(a, b);
                let n = ((len / EVERY).ceil() as u32).clamp(1, samples.max(1)).min(samples);
                samples -= n;
                for k in 0..n {
                    let t = (k as f64 + 0.5) / n as f64;
                    if let Some(h) = self.matching([a[0] + t * (b[0] - a[0]), a[1] + t * (b[1] - a[1])], bearing_deg(a, b)) {
                        *hit.entry(h).or_default() += len / n as f64;
                    }
                }
            }
            // Ein paar Meter an einer Kreuzung sind noch nicht „diese Straße“.
            hit.retain(|h, m| *m >= (self.g.edges()[(h & !REV) as usize].len_dm as f64 / 20.0).min(20.0));
            let all: f64 = hit.values().sum();
            for (h, m) in hit {
                let d = out.entry(h).or_default();
                *d += if l.closed { f32::INFINITY } else { (delay * m / all) as f32 };
            }
        }
        out
    }

    /// Blitzer im Ausschnitt bzw. die, an denen die Route in überwachter Richtung vorbeiführt.
    pub fn cameras(&self, r: &CameraReq) -> Vec<Camera> {
        let line = r.route.as_ref().map(|l| l.line.as_slice());
        let [s, w, n, e] = match line {
            Some(l) => l.iter().fold([f64::MAX, f64::MAX, f64::MIN, f64::MIN], |b, p| [b[0].min(p[0] - 0.0005), b[1].min(p[1] - 0.001), b[2].max(p[0] + 0.0005), b[3].max(p[1] + 0.001)]),
            None => r.bbox.unwrap_or_default(),
        };
        let at = line.map(describe::running).unwrap_or_default();
        let all = self.g.cameras();
        let start = all.partition_point(|c| (c.lat as f64) < s * 1e7);
        let mut out = vec![];
        for c in all[start..].iter().take_while(|c| c.lat as f64 <= n * 1e7) {
            let here = [c.lat as f64 * 1e-7, c.lon as f64 * 1e-7];
            if here[1] < w || here[1] > e {
                continue;
            }
            let kind = match c.kind {
                camera::RED_LIGHT => CameraKind::RedLight,
                camera::SECTION => CameraKind::Section,
                _ => CameraKind::Fixed,
            };
            let dir = (c.dir != camera::ANY_DIR).then_some(c.dir);
            let found = |m| Camera { at: here, kmh: c.speed, kind, dir, m };
            let Some(line) = line else {
                out.push(found(None));
                continue;
            };
            // Je Vorbeifahrt einmal, an der nächsten Stelle: (Abstand, Meter ab Start).
            let mut pass: Option<(f64, f64)> = None;
            for i in 1..line.len() {
                let (t, off) = project(here, line[i - 1], line[i]);
                if off > 30.0 || dir.is_some_and(|d| angle(bearing_deg(line[i - 1], line[i]), d as f64).abs() > 60.0) {
                    continue;
                }
                let m = at[i - 1] + t * (at[i] - at[i - 1]);
                match pass {
                    Some((best, near)) if m - near < 100.0 => {
                        if off < best {
                            pass = Some((off, m));
                        }
                    }
                    _ => {
                        out.extend(pass.map(|p| found(Some(p.1))));
                        pass = Some((off, m));
                    }
                }
            }
            out.extend(pass.map(|p| found(Some(p.1))));
        }
        out.sort_by(|a, b| a.m.unwrap_or(0.0).total_cmp(&b.m.unwrap_or(0.0)));
        out
    }

    /// Alle Wege, die Start und Ziel innerhalb des Budgets verbinden können.
    fn local(&self, q: &Query, from: Snap, to: Snap, budget: impl Fn(f64) -> f64, heading: Option<f64>) -> Result<Local, Err> {
        let goals = self.goals(q, to);
        let same = (from.edge == to.edge).then(|| {
            let h = if from.frac <= to.frac { from.edge } else { from.edge | REV };
            self.time(q, h).map(|t| t * (from.frac - to.frac).abs())
        });
        let mut quickest = same.flatten().unwrap_or(f32::INFINITY);
        let mut cap = if quickest.is_finite() { budget(quickest as f64) as f32 } else { f32::INFINITY };
        let mut rest: HashMap<u32, f32> = HashMap::new();
        for g in &goals {
            let r = rest.entry(g.state).or_insert(g.rest);
            *r = r.min(g.rest);
        }
        let seeds: Vec<(u32, f32)> = self.starts(q, from).iter().map(|s| (s.0, s.1)).collect();
        let tf = self
            .reach(q, &seeds, false, |n, t| {
                if let Some(r) = rest.get(&n)
                    && t + r < quickest
                {
                    quickest = t + r;
                    cap = budget(quickest as f64) as f32;
                }
                t <= cap
            })
            .ok_or(Err::TooFar)?;
        if !quickest.is_finite() {
            return Err(Err::NoRoute);
        }
        let back: Vec<(u32, f32)> = goals.iter().map(|g| (g.state, g.rest)).collect();
        let tb = self.reach(q, &back, true, |n, t| t + tf[n as usize] <= cap).ok_or(Err::TooFar)?;
        self.build(q, from, to, &tf, &tb, cap, heading)
    }

    #[allow(clippy::too_many_arguments)]
    fn build(&self, q: &Query, from: Snap, to: Snap, tf: &[f32], tb: &[f32], cap: f32, heading: Option<f64>) -> Result<Local, Err> {
        let mut index = vec![NONE; self.states(q)];
        let mut states = vec![];
        for n in 0..index.len() {
            if tf[n] + tb[n] <= cap {
                index[n] = states.len() as u32;
                states.push(n as u32);
            }
        }
        let (s, e) = (states.len() as u32, states.len() as u32 + 1);
        let mut arcs = vec![];
        for (i, &n) in states.iter().enumerate() {
            self.next(q, n, false, |m, h, turn, _| {
                let j = index[m as usize];
                if j != NONE
                    && m != n
                    && let Some(a) = self.arc(q, h, i as u32, j, 1.0, turn)
                    && tf[n as usize] + a.t + tb[m as usize] <= cap
                {
                    arcs.push(a);
                }
            });
        }
        for (n, _, h, part) in self.starts(q, from) {
            if index[n as usize] != NONE
                && let Some(mut a) = self.arc(q, h, s, index[n as usize], part, 0.0)
            {
                if let Some(head) = heading
                    && let Some(dir) = self.heading(h, false)
                    && angle(head, dir as f64).abs() > 110.0
                {
                    // Umdrehen kostet etwa eine halbe Minute Überwindung.
                    a.safe += 30.0;
                    a.pain += 30.0;
                }
                arcs.push(a);
            }
        }
        for g in self.goals(q, to) {
            if index[g.state as usize] != NONE {
                arcs.extend(self.arc(q, g.half, index[g.state as usize], e, g.part, g.turn));
            }
        }
        let direct = if from.frac <= to.frac { from.edge } else { from.edge | REV };
        if from.edge == to.edge && self.open(q, direct) {
            arcs.extend(self.arc(q, direct, s, e, (from.frac - to.frac).abs(), 0.0));
        }
        let nodes = states.iter().map(|&n| self.node(q, n)).collect();
        Ok(Local { sub: Sub::new(states.len() + 2, arcs), s, e, from, to, nodes })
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
                    t: a.t,
                }
            })
            .collect()
    }

    fn leg(&self, ctx: &Ctx, r: &RouteReq, from: Snap, to: Snap, heading: Option<f64>) -> Result<Leg, Err> {
        // Für jede Art derselbe Ausschnitt: sonst liefert „nur Direct“ eine andere Route als die Auswahl.
        let widest = |t: f64| match r.max_s {
            Some(m) => m.min(4.0 * t + 1800.0).max(t),
            None => limit(r.profile, t),
        };
        let q = self.query(ctx, &[from.edge, to.edge], &r.live);
        let l = self.local(&q, from, to, widest, heading)?;
        let t = l.sub.tree(l.s, false, l.e, |a| a.safe as f64);
        let direct = l.sub.path(&t, l.e, false).ok_or(Err::NoRoute)?;
        let base = l.sub.sum(&direct, |a| a.t as f64);
        Ok(Leg { l, direct, base })
    }

    pub fn route(&self, r: &RouteReq) -> Result<Routes, Err> {
        if !self.contains(r.from) || !self.contains(r.to) {
            return Err(Err::OutsideRegion);
        }
        if r.via.len() > MAX_VIA {
            return Err(Err::BadRequest);
        }
        let mut last = r.from;
        let air: f64 = r.via.iter().chain([&r.to]).map(|&p| dist(std::mem::replace(&mut last, p), p)).sum();
        // Tageslicht zur Mitte der Strecke, nicht nur beim Losgehen.
        let speed = match r.profile {
            Profile::Foot => 1.1,
            Profile::Bike | Profile::Scooter => 3.5,
            Profile::Car => 12.0,
        };
        let ctx = Ctx::new(r.profile, r.taste, r.time + (air / speed * 0.6) as i64, r.from);
        let from = self.snap(r.from, &ctx, 1500.0, r.heading).ok_or(Err::NoWayStart)?;
        let to = self.snap(r.to, &ctx, 1500.0, None).ok_or(Err::NoWayEnd)?;
        let mut out = Routes { region: self.g.meta.id.clone(), ..Routes::default() };
        // Halte der Reihe nach, erster und letzter sind Start und Ziel; dazu die Nummern der Zwischenziele dort.
        let mut stops = vec![(from, vec![])];
        for (i, &p) in r.via.iter().enumerate() {
            match self.snap(p, &ctx, VIA_M, None) {
                Some(s) => stops.push((s, vec![i as u32])),
                None => out.skipped_via.push(i as u32),
            }
        }
        stops.push((to, vec![]));
        let mut legs: Vec<Leg> = vec![];
        while legs.len() + 1 < stops.len() {
            let i = legs.len();
            let (a, b) = (stops[i].0, stops[i + 1].0);
            let (via_a, via_b) = (i > 0, i + 2 < stops.len());
            // Halte am selben Fleck werden einer: erreicht oder ausgelassen wird dann gemeinsam.
            if dist(a.at, b.at) < 10.0 {
                if via_b {
                    let same = stops.remove(i + 1).1;
                    stops[i].1.extend(same);
                } else if via_a {
                    let same = stops.remove(i).1;
                    stops[i].1.extend(same);
                    legs.pop();
                } else {
                    // Mit Zwischenzielen heißt das: Keines davon war zu erreichen.
                    return Err(if r.via.is_empty() { Err::TooClose } else { Err::NoRoute });
                }
                continue;
            }
            match self.leg(&ctx, r, a, b, r.heading.filter(|_| i == 0)) {
                Ok(leg) => legs.push(leg),
                Err(Err::NoRoute) if via_b => out.skipped_via.extend(stops.remove(i + 1).1),
                // Hin ging es, aber von dort nicht weiter.
                Err(Err::NoRoute) if via_a => {
                    out.skipped_via.extend(stops.remove(i).1);
                    legs.pop();
                }
                Err(e) => return Err(e),
            }
        }
        out.skipped_via.sort_unstable();
        let time = |p: &[Piece]| p.iter().map(|p| p.t as f64).sum::<f64>();
        let base: f64 = legs.iter().map(|g| g.base).sum();
        let late = r.max_s.is_some_and(|m| base > m);
        let free = r.max_s.filter(|_| !late).map(|m| m.min(4.0 * base + 1800.0));
        let wanted = match r.only {
            Some(k) => vec![k],
            None => vec![Kind::Scenic, Kind::Balanced, Kind::Direct],
        };
        let mut taken: Vec<Vec<Piece>> = vec![];
        // Was jede Minute über dem kürzesten Weg an Schönheit bringen muss. Am Steuer mehr, mit vorgegebener Zeit weniger.
        let extra = match (r.profile, free) {
            (Profile::Car, _) => 0.3,
            (_, Some(_)) => 0.06,
            _ => 0.1,
        };
        let mut gap = 0.0;
        let mut find = |kind: Kind| -> Result<Vec<Piece>, Err> {
            // Das Budget gilt für die ganze Fahrt.
            let plan = match (kind, free) {
                (Kind::Direct | Kind::Round, _) => None,
                (Kind::Scenic, Some(f)) => Some((LAMBDA_FREE, f)),
                (Kind::Scenic, None) => Some((LAMBDA_SCENIC, limit(r.profile, base))),
                (Kind::Balanced, f) => Some((LAMBDA_BALANCED, (base * 1.25 + 180.0).min(f.unwrap_or(f64::INFINITY)))),
            };
            let (mut spent, mut rest) = (0.0, base);
            let mut all: Vec<Piece> = vec![];
            for g in &legs {
                let path = match plan {
                    None => g.direct.clone(),
                    Some((lambda, total)) => {
                        // Was frühere Abschnitte nicht brauchen, bleibt den späteren.
                        let budget = ((total - spent) * (g.base / rest)).max(g.base);
                        let s = g.l.sub.constrained(g.l.s, g.l.e, lambda, budget, LABELS).ok_or(Err::NoRoute)?;
                        gap = f64::max(gap, s.gap);
                        if kind == Kind::Scenic { self.detour(&g.l, s.path, lambda, budget, extra) } else { s.path }
                    }
                };
                let pieces = self.pieces(&g.l, &path);
                spent += time(&pieces);
                rest -= g.base;
                join(&mut all, pieces);
            }
            Ok(all)
        };
        for kind in wanted {
            let mut path = find(kind)?;
            let mut route = describe::route(self, &ctx, kind, &path);
            // „Am schönsten“ darf nie weniger schön sein als „ausgewogen“.
            if kind == Kind::Scenic {
                let mid = find(Kind::Balanced)?;
                let other = describe::route(self, &ctx, kind, &mid);
                if other.beauty >= route.beauty {
                    (path, route) = (mid, other);
                }
            }
            // Fast gleiche Wege nur einmal anbieten.
            if taken.iter().any(|t| overlap(t, &path) > 0.9 && (time(t) - time(&path)).abs() < 0.05 * base) {
                continue;
            }
            if late {
                route.warn.push(Warn::Late);
            }
            if from.off_m > 50.0 || to.off_m > 50.0 {
                route.warn.push(Warn::FarSnap);
            }
            out.routes.push(route);
            taken.push(path);
        }
        out.gap = gap;
        if out.routes.len() > 1 {
            let all = out.routes.clone();
            out.routes.retain(|a| a.kind == Kind::Scenic || !all.iter().any(|b| b.kind != a.kind && beats(b, a)));
        }
        Ok(out)
    }

    /// Die kleinste Summe geht nie freiwillig ans Meer, wenn Start und Ziel abseits liegen: Jede zusätzliche
    /// Minute kostet. Darum gegen Wege über schöne Zwischenorte antreten lassen, gemessen je Minute.
    fn detour(&self, l: &Local, plain: Path, lambda: f64, budget: f64, extra: f64) -> Path {
        const CANDIDATES: usize = 10;
        const CELL_M: f64 = 350.0;
        let w = |a: &Arc| a.pain as f64 + lambda * a.t as f64;
        let time = |p: &[u32]| l.sub.sum(p, |a| a.t as f64);
        let (there, home) = (l.sub.tree(l.s, false, NONE, w), l.sub.tree(l.e, true, NONE, w));
        let (go, back) = (self.along(l, &there, false), self.along(l, &home, true));
        let base = time(&plain);
        let rate = |pain: f64, t: f64| pain / t + extra * (t / base - 1.0);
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
        let mut best = (0.85 * rate(pain(&plain), base) + 1.5 * self.doubled(l, &plain) / base, plain);
        for (_, n) in turn.into_iter().take(CANDIDATES) {
            let Some(out) = l.sub.path(&there, n, false) else { continue };
            let used: HashSet<u32> = out.iter().map(|&i| l.sub.arcs[i as usize].id & !REV).collect();
            let again = |a: &Arc| used.contains(&(a.id & !REV));
            let rest = l.sub.tree(n, false, l.e, |a| w(a) * if again(a) { 5.0 } else { 1.0 });
            let Some(rest) = l.sub.path(&rest, l.e, false) else { continue };
            let twice = l.sub.sum(&rest, |a| if again(a) { a.t as f64 } else { 0.0 });
            let path: Path = out.into_iter().chain(rest).collect();
            let t = time(&path);
            let r = rate(pain(&path), t) + 1.5 * twice.max(self.doubled(l, &path)) / t;
            if t <= budget && r < best.0 {
                best = (r, path);
            }
        }
        best.1
    }

    /// Sekunden, die ein Weg dicht neben sich selbst zurückläuft, etwa auf einer Mole hin und her.
    fn doubled(&self, l: &Local, path: &[u32]) -> f64 {
        const CELL_M: f64 = 30.0;
        const AFTER_M: f64 = 400.0;
        let at = |i: u32| if i == l.s { l.from.at } else if i == l.e { l.to.at } else { deg(self.g.nodes()[l.nodes[i as usize] as usize]) };
        let (dy, dx) = (CELL_M / 111_195.0, CELL_M / 111_195.0 / l.from.at[0].to_radians().cos());
        let mut seen: HashMap<(i32, i32), f64> = HashMap::new();
        let (mut gone, mut sum) = (0.0, 0.0);
        for &i in path {
            let a = &l.sub.arcs[i as usize];
            let (p, q) = (at(a.from), at(a.to));
            let len = dist(p, q);
            let n = (len / CELL_M).ceil().max(1.0) as usize;
            for k in 1..=n {
                gone += len / n as f64;
                let f = k as f64 / n as f64;
                let c = (((p[0] + (q[0] - p[0]) * f) / dy) as i32, ((p[1] + (q[1] - p[1]) * f) / dx) as i32);
                let near = (-1..=1).flat_map(|y| (-1..=1).map(move |x| (c.0 + y, c.1 + x)));
                if near.filter_map(|c| seen.get(&c)).any(|&m| gone - m > AFTER_M) {
                    sum += a.t as f64 / n as f64;
                }
                seen.entry(c).or_insert(gone);
            }
        }
        sum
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
        let at = self.snap(r.from, &ctx, 1500.0, None).ok_or(Err::NoWayStart)?;
        let cap = r.dur_s as f32;
        let q = self.query(&ctx, &[at.edge], &r.live);
        let seeds: Vec<(u32, f32)> = self.starts(&q, at).iter().map(|s| (s.0, s.1)).collect();
        let tf = self.reach(&q, &seeds, false, |_, t| t <= cap * 0.6).ok_or(Err::TooFar)?;
        let back: Vec<(u32, f32)> = self.goals(&q, at).iter().map(|g| (g.state, g.rest)).collect();
        let tb = self.reach(&q, &back, true, |n, t| t + tf[n as usize] <= cap).ok_or(Err::TooFar)?;
        let l = self.build(&q, at, at, &tf, &tb, cap, None)?;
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
        let mut taken: Vec<Vec<Piece>> = vec![];
        for (_, p) in found {
            let p = self.pieces(&l, &p);
            if taken.len() < 3 && taken.iter().all(|t| overlap(t, &p) < 0.5) {
                out.routes.push(describe::route(self, &ctx, Kind::Round, &p));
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

/// Nicht langsamer und mindestens so schön.
fn beats(a: &Route, b: &Route) -> bool {
    a.dur_s <= b.dur_s && a.beauty >= b.beauty
}

/// Anteil der Zeit von `b`, der auch in `a` vorkommt.
fn overlap(a: &[Piece], b: &[Piece]) -> f64 {
    let ids: HashSet<u32> = a.iter().map(|p| p.edge).collect();
    let all: f64 = b.iter().map(|p| p.t as f64).sum();
    b.iter().filter(|p| ids.contains(&p.edge)).map(|p| p.t as f64).sum::<f64>() / all.max(1e-9)
}

/// Hängt den nächsten Abschnitt an. Geht es an einem Zwischenziel mitten auf der Kante
/// in gleicher Richtung weiter, bleibt es ein Stück, damit dort nichts angesagt wird.
fn join(all: &mut Vec<Piece>, next: Vec<Piece>) {
    let mut next = next.into_iter();
    if let (Some(a), Some(b)) = (all.last_mut(), next.as_slice().first().copied())
        && a.edge == b.edge && a.rev == b.rev && a.to == b.from && a.to > 0.0 && a.to < 1.0
    {
        a.to = b.to;
        a.t += b.t;
        next.next();
    }
    all.extend(next);
}

pub fn bearing_deg(a: LatLon, b: LatLon) -> f64 {
    let k = a[0].to_radians().cos();
    ((b[1] - a[1]) * k).atan2(b[0] - a[0]).to_degrees().rem_euclid(360.0)
}

/// Differenz zweier Richtungen, −180..180, positiv = rechts.
pub fn angle(from: f64, to: f64) -> f64 {
    (to - from + 540.0).rem_euclid(360.0) - 180.0
}

fn hash(a: u32, b: u32) -> u32 {
    let mut x = (a.wrapping_mul(0x9E37_79B9)) ^ b.wrapping_mul(0x85EB_CA6B);
    x ^= x >> 15;
    x = x.wrapping_mul(0x2C1B_3C6D);
    x ^ (x >> 13)
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::api::{Line, Speed};
    use crate::format::{Ban, Camera, Meta, Raw};
    use proptest::prelude::*;

    const N: u32 = 3;

    /// Kleines Raster mit Lücken, Einbahnen, Anliegerwegen und Abbiegeverboten.
    fn town(bits: &[u32]) -> Raw {
        let mut r = Raw { meta: Meta { id: "test".into(), ..Meta::default() }, ..Raw::default() };
        for i in 0..N * N {
            let j = (bits[i as usize] & 0x7fff) as i32;
            r.nodes.push(Node { lat: 535_500_000 + (i / N) as i32 * 12_000 + j % 3000, lon: 99_900_000 + (i % N) as i32 * 20_000 + j % 5000 });
        }
        let mut k = 0;
        for i in 0..N * N {
            for to in [(i % N + 1 < N).then_some(i + 1), (i / N + 1 < N).then_some(i + N)].into_iter().flatten() {
                k += 1;
                let b = bits[(k + 9) % bits.len()].rotate_left(k as u32);
                if b % 9 == 0 {
                    continue;
                }
                let all = access::FOOT | access::BIKE | access::SCOOTER;
                let fwd = all | if (b >> 3) % 9 == 0 { access::CAR_DEST } else { access::CAR };
                let back = if (b >> 7) % 4 == 0 { access::FOOT } else { fwd };
                let len = dist(deg(r.nodes[i as usize]), deg(r.nodes[to as usize]));
                r.edges.push(Edge {
                    a: i,
                    b: to,
                    len_dm: (len * 10.0) as u32,
                    class: if b % 5 == 0 { Class::Residential } else { Class::Tertiary } as u8,
                    access: fwd | back << access::BACK,
                    speed: [30 + (b % 70) as u8; 2],
                    beauty: (b >> 8) as u8,
                    ..Edge::default()
                });
            }
        }
        r.link();
        for n in 0..r.nodes.len() {
            let leaving = &r.halves[r.first[n] as usize..r.first[n + 1] as usize];
            for x in leaving {
                for y in leaving {
                    if (x.edge.wrapping_mul(2_654_435_761) ^ y.edge.wrapping_mul(40_503) ^ bits[n]) % 5 == 0 {
                        r.bans.push(Ban { from: x.edge ^ REV, via: n as u32, to: y.edge });
                    }
                }
            }
        }
        r.bans.sort_unstable_by_key(|b| (b.from, b.to));
        r
    }

    /// Alle erlaubten Fahrten, die keine Halbkante zweimal benutzen, mit eigener Fassung der Regeln.
    struct Full<'a> {
        r: &'a Region,
        q: &'a Query<'a>,
        goals: Vec<Goal>,
        budget: f64,
        lambda: f64,
        /// Bestes `pain + lambda·t` im Budget und bestes `safe` ohne Budget.
        best: (f64, f64),
        seen: Vec<u32>,
    }

    impl Full<'_> {
        fn usable(&self, h: u32) -> bool {
            let (e, rev) = (&self.r.g.edges()[(h & !REV) as usize], h & REV != 0);
            let shut = self.q.live.get(&h) == Some(&f32::INFINITY);
            self.q.ctx.allowed(e, rev) && !shut && (!self.q.car() || e.access(rev) & access::CAR != 0 || self.q.local.contains(&(h & !REV)))
        }

        fn end(&mut self, a: Arc, t: f64, value: f64, safe: f64) {
            self.best.1 = self.best.1.min(safe + a.safe as f64);
            if t + a.t as f64 <= self.budget {
                self.best.0 = self.best.0.min(value + a.pain as f64 + self.lambda * a.t as f64);
            }
        }

        /// Am Ende der Halbkante `h`.
        fn go(&mut self, h: u32, t: f64, value: f64, safe: f64) {
            let here = if self.q.car() { state(h) } else { self.r.head(h) };
            for i in 0..self.goals.len() {
                let g = &self.goals[i];
                if g.state == here {
                    let a = self.r.arc(self.q, g.half, 0, 0, g.part, g.turn).expect("Ziele sind befahrbar");
                    self.end(a, t, value, safe);
                }
            }
            if value >= self.best.0 && safe >= self.best.1 {
                return;
            }
            let via = self.r.head(h);
            let dead_end = !self.r.g.out(via).iter().any(|y| y.edge != h ^ REV && self.usable(y.edge));
            for x in self.r.g.out(via).to_vec() {
                let x = x.edge;
                if !self.usable(x) || self.seen.contains(&x) {
                    continue;
                }
                let car = self.q.car();
                if car && (self.r.g.bans().contains(&Ban { from: h, via, to: x }) || x == h ^ REV && !dead_end) {
                    continue;
                }
                let turn = if car { self.r.turn(self.q, h, x).expect("eben geprüft: erlaubt") } else { 0.0 };
                let a = self.r.arc(self.q, x, 0, 0, 1.0, turn).expect("befahrbar");
                let after = t + a.t as f64;
                let value = if after <= self.budget && value.is_finite() { value + a.pain as f64 + self.lambda * a.t as f64 } else { f64::INFINITY };
                if value >= self.best.0 && safe + a.safe as f64 >= self.best.1 {
                    continue;
                }
                self.seen.push(x);
                self.go(x, after, value, safe + a.safe as f64);
                self.seen.pop();
            }
        }
    }

    fn spot() -> impl Strategy<Value = LatLon> {
        (0.0..1.0f64, 0.0..1.0f64).prop_map(|(y, x)| [53.55 + y * 0.0026, 9.99 + x * 0.0045])
    }

    /// Gerade Straße A–B–C–E mit einem Umweg über D von A nach C.
    fn fork() -> Region {
        let mut raw = Raw { meta: Meta { id: "test".into(), bbox: [53.54, 9.98, 53.56, 10.01], ..Meta::default() }, ..Raw::default() };
        for (lat, lon) in [(53.5500, 9.9900), (53.5500, 9.9930), (53.5500, 9.9960), (53.5512, 9.9930), (53.5500, 9.9990)] {
            raw.nodes.push(Node { lat: (lat * 1e7) as i32, lon: (lon * 1e7) as i32 });
        }
        for (a, b) in [(0, 1), (1, 2), (0, 3), (3, 2), (2, 4)] {
            let len_dm = (dist(deg(raw.nodes[a]), deg(raw.nodes[b])) * 10.0) as u32;
            raw.edges.push(Edge { a: a as u32, b: b as u32, len_dm, class: Class::Tertiary as u8, access: access::CAR | access::CAR << access::BACK, speed: [50, 30], ..Edge::default() });
        }
        raw.link();
        // Misst ostwärts, auf halbem Weg von A nach B.
        raw.cameras.push(Camera { lat: 535_500_000, lon: 99_915_000, dir: 90, speed: 50, kind: camera::FIXED });
        Region::new(Graph::from_raw(&raw), 1_000)
    }

    /// Eine freie Straße, die nur über einen Anliegerweg erreichbar ist, bleibt erreichbar.
    #[test]
    fn leaving_a_fenced_street() {
        let mut raw = Raw { meta: Meta { id: "test".into(), bbox: [53.54, 9.98, 53.56, 10.01], ..Meta::default() }, ..Raw::default() };
        for k in 0..6 {
            raw.nodes.push(Node { lat: 535_500_000, lon: 99_900_000 + k * 20_000 });
        }
        raw.nodes.push(Node { lat: 535_505_000, lon: 99_920_000 });
        // 0–1 eingesperrt, 1–2 nur für Anlieger, ab 2 das freie Netz. Über 6 führt eine Einbahn hinaus.
        let both = |bits: u16| bits | bits << access::BACK;
        let ways = [(0, 1, both(access::CAR)), (1, 2, both(access::CAR_DEST)), (2, 3, both(access::CAR)), (3, 4, both(access::CAR)), (4, 5, both(access::CAR)), (0, 6, access::CAR), (6, 2, access::CAR)];
        for (a, b, bits) in ways {
            let len_dm = (dist(deg(raw.nodes[a]), deg(raw.nodes[b])) * 10.0) as u32;
            raw.edges.push(Edge { a: a as u32, b: b as u32, len_dm, class: Class::Tertiary as u8, access: bits, speed: [50; 2], ..Edge::default() });
        }
        raw.link();
        let r = Region::new(Graph::from_raw(&raw), 1_000);
        let req = RouteReq { from: [53.55, 9.9905], to: [53.55, 9.999], profile: Profile::Car, time: 1_782_040_000, ..RouteReq::default() };
        assert!(r.route(&req).is_ok());
        assert!(r.route(&RouteReq { from: req.to, to: req.from, ..req }).is_ok());
    }

    #[test]
    fn traffic_cameras_and_limits() {
        let r = fork();
        let (a, c) = ([53.55, 9.9901], [53.55, 9.998]);
        let drive = |from, to, live: &[Live]| {
            let req = RouteReq { from, to, profile: Profile::Car, only: Some(Kind::Direct), live: live.to_vec(), time: 1_782_040_000, ..RouteReq::default() };
            r.route(&req).unwrap().routes.remove(0)
        };
        let jam = |closed, delay_s| vec![Live { line: vec![[53.55001, 9.9931], [53.55001, 9.9959]], closed, delay_s }];
        // Nur die Fahrtrichtung der Linie ist betroffen, und davon nur B–C.
        assert_eq!(r.traffic(&jam(true, 0.0)).into_keys().collect::<Vec<_>>(), [1]);
        let free = drive(a, c, &[]);
        let slow = drive(a, c, &jam(false, 8.0));
        assert!((slow.dur_s - free.dur_s - 8.0).abs() < 0.5, "{} gegen {}", slow.dur_s, free.dur_s);
        assert!(drive(a, c, &jam(true, 0.0)).len_m > free.len_m + 50.0);
        assert!(drive(c, a, &jam(true, 0.0)).len_m < free.len_m + 5.0);

        let seen = |line| r.cameras(&CameraReq { route: Some(Line { line }), ..CameraReq::default() });
        let east = seen(free.line.clone());
        assert_eq!(east.len(), 1);
        assert!((east[0].m.unwrap() - 92.0).abs() < 5.0, "{:?}", east[0].m);
        assert!(seen(drive(c, a, &[]).line).is_empty());
        assert_eq!(r.cameras(&CameraReq { bbox: Some([53.54, 9.98, 53.56, 10.01]), ..CameraReq::default() }).len(), 1);

        assert_eq!(free.steps[0].speeds, [Speed { m: 0.0, kmh: 50, assumed: false }]);
        assert_eq!(drive(c, a, &[]).steps[0].speeds, [Speed { m: 0.0, kmh: 30, assumed: false }]);
    }

    proptest! {
        #![proptest_config(ProptestConfig::with_cases(1500))]

        /// Teilgraph, Abbiegeverbote und Budget zusammen: so gut wie alle Fahrten durchprobiert.
        #[test]
        fn region_search_equals_full_search(
            bits in prop::collection::vec(any::<u32>(), 24),
            a in spot(),
            b in spot(),
            profile in prop_oneof![Just(Profile::Car), Just(Profile::Car), Just(Profile::Foot), Just(Profile::Bike), Just(Profile::Scooter)],
            budget in 20.0..600.0f64,
            lambda in 0.0..2.0f64,
            jam in prop::collection::vec(any::<u8>(), 24),
        ) {
            let r = Region::new(Graph::from_raw(&town(&bits)), 1_000_000);
            let ctx = Ctx::new(profile, Default::default(), 1_782_040_000, a);
            let (Some(from), Some(to)) = (r.snap(a, &ctx, 1500.0, None), r.snap(b, &ctx, 1500.0, None)) else { return Ok(()) };
            let mut q = r.query(&ctx, &[from.edge, to.edge], &[]);
            let car = q.car();
            for (i, &v) in jam.iter().enumerate().filter(|_| car) {
                if v % 4 == 0 {
                    q.live.insert(half(i as u32), if v % 3 == 0 { f32::INFINITY } else { v as f32 });
                }
            }
            let mut full = Full { r: &r, q: &q, goals: r.goals(&q, to), budget, lambda, best: (f64::INFINITY, f64::INFINITY), seen: vec![] };
            let direct = if from.frac <= to.frac { from.edge } else { from.edge | REV };
            if from.edge == to.edge && full.usable(direct) {
                let a = r.arc(&q, direct, 0, 0, (from.frac - to.frac).abs(), 0.0).expect("befahrbar");
                full.end(a, 0.0, 0.0, 0.0);
            }
            for (_, _, h, part) in r.starts(&q, from) {
                let a = r.arc(&q, h, 0, 0, part, 0.0).expect("befahrbar");
                full.seen = vec![h];
                let value = if a.t as f64 <= budget { a.pain as f64 + lambda * a.t as f64 } else { f64::INFINITY };
                full.go(h, a.t as f64, value, a.safe as f64);
            }
            let near = |x: f64, y: f64| (x - y).abs() <= 1e-3 * y.max(1.0);

            // Ohne Budget: die direkte Fahrt.
            let got = r.local(&q, from, to, |_| 1e9, None).ok().and_then(|l| {
                let t = l.sub.tree(l.s, false, l.e, |a| a.safe as f64);
                l.sub.path(&t, l.e, false).map(|_| t.dist[l.e as usize])
            });
            match got {
                Some(v) => prop_assert!(near(v, full.best.1), "direkt {v} statt {}", full.best.1),
                None => prop_assert!(full.best.1.is_infinite(), "Fahrt übersehen: {}", full.best.1),
            }

            // Mit Budget: die schöne.
            let got = r.local(&q, from, to, |_| budget, None).ok().and_then(|l| {
                let s = l.sub.constrained(l.s, l.e, lambda, budget, 1_000_000)?;
                Some((l.sub.sum(&s.path, |a| a.pain as f64 + lambda * a.t as f64), l.sub.sum(&s.path, |a| a.t as f64), s.gap))
            });
            match got {
                Some((value, t, gap)) => {
                    prop_assert!(t <= budget + 1e-2, "Budget überschritten: {t} > {budget}");
                    prop_assert!(near(value, full.best.0), "{value} statt {}", full.best.0);
                    prop_assert!(gap < 1e-6);
                }
                None => prop_assert!(full.best.0.is_infinite(), "Fahrt übersehen: {}", full.best.0),
            }
        }
    }
}
