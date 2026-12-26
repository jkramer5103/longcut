//! Walkable beaches: a line along the water inside every sand beach, joined to the ways that reach it.
//! Sand carries no OSM way, yet people walk there.

use crate::graph::rings;
use crate::osm::{Osm, Tags, tag};
use longcut_core::format::Node;
use std::collections::{HashMap, HashSet};

/// Shorter stretches of shore are not worth it.
const MIN_SHORE_M: f64 = 150.0;
/// Step along the water line.
const STEP_M: f64 = 10.0;
/// Distance of the path to the water, where the beach is wide enough.
const INLAND_M: f64 = 8.0;
/// The beach may start this far behind the mapped water line.
const REACH_M: f64 = 40.0;
/// Largest gap between two pieces of shore that is walked across.
const GAP_M: f64 = 30.0;
/// A way ending this close to the beach leads onto it.
const EDGE_M: f64 = 25.0;
/// Longest way across the sand from an access to the shore line.
const LINK_M: f64 = 150.0;
/// Accesses closer together than this add nothing.
const APART_M: f64 = 30.0;
/// One way along the beach (boardwalk, back path) needs no rung more often than this.
const SAME_WAY_M: f64 = 100.0;

/// A way that may lead onto a beach.
pub struct Walk<'a> {
    pub refs: &'a [i64],
    /// Bridge or tunnel: only its ends are on the ground.
    pub over: bool,
}

/// Added ways. Negative node IDs are new: `-1 - i` is `nodes[i]`.
#[derive(Default)]
pub struct Beaches {
    pub nodes: Vec<Node>,
    pub ways: Vec<(Tags, Vec<i64>)>,
}

/// Wanted besides highways: what bounds a beach or stands in the way.
pub fn wants_way(t: &Tags) -> bool {
    water(t)
        || river(t)
        || matches!(tag(t, "natural"), Some("cliff"))
        || matches!(tag(t, "barrier"), Some("wall" | "fence" | "retaining_wall" | "city_wall"))
        || private(t) && tag(t, "highway").is_none()
}

pub fn wants_rel(t: &Tags) -> bool {
    water(t)
}

fn water(t: &Tags) -> bool {
    (matches!(tag(t, "natural"), Some("coastline" | "water")) || matches!(tag(t, "waterway"), Some("riverbank" | "dock"))) && tag(t, "intermittent") != Some("yes")
}

fn river(t: &Tags) -> bool {
    matches!(tag(t, "waterway"), Some("river" | "stream" | "canal")) && tag(t, "intermittent") != Some("yes") && tag(t, "tunnel").is_none()
}

fn private(t: &Tags) -> bool {
    matches!(tag(t, "access"), Some("private" | "no"))
}

/// Sand (or unknown) and open to all.
fn walkable(t: &Tags) -> bool {
    tag(t, "natural") == Some("beach") && !private(t) && !matches!(tag(t, "foot"), Some("private" | "no")) && matches!(tag(t, "surface"), None | Some("sand" | "fine_gravel"))
}

type P = (f64, f64);

fn sub(a: P, b: P) -> P {
    (a.0 - b.0, a.1 - b.1)
}
fn len(a: P) -> f64 {
    a.0.hypot(a.1)
}
fn mix(a: P, b: P, t: f64) -> P {
    (a.0 + (b.0 - a.0) * t, a.1 + (b.1 - a.1) * t)
}
fn cross(a: P, b: P, c: P) -> f64 {
    (b.0 - a.0) * (c.1 - a.1) - (b.1 - a.1) * (c.0 - a.0)
}
/// Do the two segments cross? Touching at an end does not count.
fn crosses(a: P, b: P, c: P, d: P) -> bool {
    cross(a, b, c) * cross(a, b, d) < 0.0 && cross(c, d, a) * cross(c, d, b) < 0.0
}
/// Nearest point of segment a–b: (distance, fraction).
fn near(p: P, a: P, b: P) -> (f64, f64) {
    let (d, v) = (sub(b, a), sub(p, a));
    let l = d.0 * d.0 + d.1 * d.1;
    let t = if l > 0.0 { ((v.0 * d.0 + v.1 * d.1) / l).clamp(0.0, 1.0) } else { 0.0 };
    (len(sub(p, mix(a, b, t))), t)
}

/// Segments by 100 m cells.
#[derive(Default)]
struct Segs {
    all: Vec<(P, P)>,
    cells: HashMap<(i32, i32), Vec<u32>>,
}

fn cells(a: P, b: P, margin: f64) -> impl Iterator<Item = (i32, i32)> {
    let c = |v: f64| (v / 100.0).floor() as i32;
    let (x, y) = ((c(a.0.min(b.0) - margin), c(a.0.max(b.0) + margin)), (c(a.1.min(b.1) - margin), c(a.1.max(b.1) + margin)));
    (x.0..=x.1).flat_map(move |i| (y.0..=y.1).map(move |j| (i, j)))
}

impl Segs {
    fn add(&mut self, a: P, b: P) {
        let n = self.all.len() as u32;
        self.all.push((a, b));
        for c in cells(a, b, 0.0) {
            self.cells.entry(c).or_default().push(n);
        }
    }
    fn cut(&self, a: P, b: P) -> bool {
        cells(a, b, 0.0).any(|c| self.cells.get(&c).is_some_and(|v| v.iter().any(|&i| crosses(a, b, self.all[i as usize].0, self.all[i as usize].1))))
    }
}

struct Area {
    rings: Vec<Vec<P>>,
    lo: P,
    hi: P,
    name: Box<str>,
}

impl Area {
    fn has(&self, p: P) -> bool {
        if p.0 < self.lo.0 || p.0 > self.hi.0 || p.1 < self.lo.1 || p.1 > self.hi.1 {
            return false;
        }
        let mut c = false;
        for r in &self.rings {
            for w in r.windows(2) {
                let (a, b) = (w[0], w[1]);
                if (a.1 > p.1) != (b.1 > p.1) && a.0 + (p.1 - a.1) / (b.1 - a.1) * (b.0 - a.0) > p.0 {
                    c = !c;
                }
            }
        }
        c
    }
    /// Distance to the boundary.
    fn edge(&self, p: P) -> f64 {
        self.rings.iter().flat_map(|r| r.windows(2)).map(|w| near(p, w[0], w[1]).0).fold(f64::INFINITY, f64::min)
    }
}

struct World<'a> {
    areas: Vec<Area>,
    by_cell: HashMap<(i32, i32), Vec<u32>>,
    /// Water lines.
    wet: Segs,
    /// Walls, fences, rivers, cliffs, private ground.
    stop: Segs,
    /// Metres per 1e-7 degree east and north.
    k: P,
    /// Building, military or other closed ground.
    blocked: &'a dyn Fn(Node) -> bool,
    /// Ground height in metres.
    height: &'a dyn Fn(Node) -> f32,
}

impl World<'_> {
    fn xy(&self, n: Node) -> P {
        (n.lon as f64 * self.k.0, n.lat as f64 * self.k.1)
    }
    fn node(&self, p: P) -> Node {
        Node { lat: (p.1 / self.k.1).round() as i32, lon: (p.0 / self.k.0).round() as i32 }
    }
    fn area(&self, p: P) -> Option<&Area> {
        let c = ((p.0 / 100.0).floor() as i32, (p.1 / 100.0).floor() as i32);
        self.by_cell.get(&c)?.iter().map(|&i| &self.areas[i as usize]).find(|a| a.has(p))
    }
    /// Nothing between a and b.
    fn free(&self, a: P, b: P) -> bool {
        if self.wet.cut(a, b) || self.stop.cut(a, b) {
            return false;
        }
        let n = (len(sub(b, a)) / 2.0).ceil().max(1.0) as usize;
        (0..=n).all(|i| !(self.blocked)(self.node(mix(a, b, i as f64 / n as f64))))
    }
    /// No cliff or bank in between, also where OSM draws none.
    fn level(&self, a: P, b: P) -> bool {
        let n = (len(sub(b, a)) / 5.0).ceil().max(1.0) as usize;
        let h: Vec<f32> = (0..=n).map(|i| (self.height)(self.node(mix(a, b, i as f64 / n as f64)))).collect();
        let (lo, hi) = h.iter().fold((f32::MAX, f32::MIN), |r, &v| (r.0.min(v), r.1.max(v)));
        ((hi - lo) as f64) <= (0.3 * len(sub(b, a))).max(4.0)
    }
    /// Free and on the sand all the way.
    fn sand(&self, a: P, b: P) -> bool {
        let n = (len(sub(b, a)) / 3.0).ceil().max(1.0) as usize;
        (0..=n).all(|i| self.area(mix(a, b, i as f64 / n as f64)).is_some()) && self.free(a, b)
    }

    /// Point on the sand next to the water at `p`, in direction `n`.
    fn inland(&self, p: P, n: P) -> Option<P> {
        let at = |d: f64| (p.0 + n.0 * d, p.1 + n.1 * d);
        let on = |d: f64| self.area(at(d)).is_some();
        let from = (1..=REACH_M as u32).map(f64::from).find(|&d| on(d))?;
        let mut to = from;
        while to < REACH_M && on(to + 1.0) {
            to += 1.0;
        }
        let h = ((to - from) / 2.0).min(3.0);
        let q = at(INLAND_M.clamp(from + h, to - h));
        (on(len(sub(q, p))) && !(self.blocked)(self.node(q)) && !self.wet.cut(at(0.5), q) && !self.stop.cut(at(0.5), q)).then_some(q)
    }

    /// Fewer points (Douglas-Peucker), never leaving the sand.
    fn thin(&self, p: &[P], out: &mut Vec<P>) {
        let (a, b) = (p[0], p[p.len() - 1]);
        let far = (1..p.len() - 1).map(|i| (near(p[i], a, b).0, i)).max_by(|x, y| x.0.total_cmp(&y.0));
        match far {
            Some((d, i)) if d > 2.5 || !self.sand(a, b) => {
                self.thin(&p[..=i], out);
                self.thin(&p[i..], out);
            }
            _ => out.push(b),
        }
    }

    /// Lines along the water line `w`, landward of it (`side` +1 = left of the direction).
    fn shore(&self, w: &[P], side: f64, out: &mut Vec<(Box<str>, Vec<P>)>) {
        // Evenly spaced points on the water line.
        let mut pts = vec![w[0]];
        let mut left = STEP_M;
        for s in w.windows(2) {
            let l = len(sub(s[1], s[0]));
            while left <= l {
                pts.push(mix(s[0], s[1], left / l));
                left += STEP_M;
            }
            left -= l;
        }
        pts.push(w[w.len() - 1]);
        let mut run: Vec<P> = vec![];
        let mut name: Box<str> = "".into();
        let mut end = |run: &mut Vec<P>, name: &Box<str>| {
            if run.len() > 1 {
                let mut v = vec![run[0]];
                self.thin(run, &mut v);
                out.push((name.clone(), v));
            }
            run.clear();
        };
        for i in 0..pts.len() {
            let d = sub(pts[(i + 1).min(pts.len() - 1)], pts[i.saturating_sub(1)]);
            let l = len(d);
            if l == 0.0 {
                continue;
            }
            let Some(q) = self.inland(pts[i], (-d.1 / l * side, d.0 / l * side)) else {
                end(&mut run, &name);
                continue;
            };
            // Inner side of a bend: cut off the loop the offset line makes.
            let n = run.len();
            if n > 2 {
                if let Some(j) = (n.saturating_sub(12)..n - 2).find(|&j| crosses(run[j], run[j + 1], run[n - 1], q)) {
                    run.truncate(j + 1);
                }
            }
            let here = &self.area(q).expect("inland points are on a beach").name;
            match run.last() {
                Some(&last) if len(sub(q, last)) < 3.0 => {}
                Some(&last) if len(sub(q, last)) <= GAP_M && self.sand(last, q) => {
                    run.push(q);
                    if *here != name {
                        end(&mut run, &name);
                        run.push(q);
                        name = here.clone();
                    }
                }
                _ => {
                    end(&mut run, &name);
                    run.push(q);
                    name = here.clone();
                }
            }
        }
        end(&mut run, &name);
    }
}

/// Joins ways head to tail; the direction of the coastline matters.
fn chains(ways: &[&[i64]]) -> Vec<Vec<i64>> {
    let by_start: HashMap<i64, usize> = ways.iter().enumerate().map(|(i, w)| (w[0], i)).collect();
    let ends: HashSet<i64> = ways.iter().map(|w| w[w.len() - 1]).collect();
    let mut used = vec![false; ways.len()];
    let mut out = vec![];
    // Open lines from their beginning first, then the rings.
    for i in (0..ways.len()).filter(|&i| !ends.contains(&ways[i][0])).chain(0..ways.len()) {
        if std::mem::replace(&mut used[i], true) {
            continue;
        }
        let mut c = ways[i].to_vec();
        while let Some(&j) = by_start.get(&c[c.len() - 1]) {
            if std::mem::replace(&mut used[j], true) {
                break;
            }
            c.extend(&ways[j][1..]);
        }
        out.push(c);
    }
    out
}

fn find(root: &mut Vec<usize>, mut i: usize) -> usize {
    while root[i] != i {
        root[i] = root[root[i]];
        i = root[i];
    }
    i
}

/// Shore lines and links of all walkable beaches.
pub fn ways(o: &Osm, walks: &[Walk], blocked: &dyn Fn(Node) -> bool, height: &dyn Fn(Node) -> f32) -> Beaches {
    let coords = |ids: &[i64]| ids.iter().filter_map(|&i| o.coord(i)).collect::<Vec<_>>();
    let mut raw: Vec<(Vec<Vec<Node>>, &str)> = vec![];
    for w in o.ways.iter().filter(|w| walkable(&w.tags) && w.refs.len() > 3 && w.refs.first() == w.refs.last()) {
        raw.push((vec![coords(&w.refs)], tag(&w.tags, "name").unwrap_or("")));
    }
    for r in o.rels.iter().filter(|r| walkable(&r.tags)) {
        raw.push((rings(r, o).iter().map(|c| coords(c)).collect(), tag(&r.tags, "name").unwrap_or("")));
    }
    let Some(first) = raw.iter().flat_map(|a| a.0.iter().flatten()).next() else { return Beaches::default() };
    let north = 1e-7 * 111_195.0;
    let mut w = World { areas: vec![], by_cell: HashMap::new(), wet: Segs::default(), stop: Segs::default(), k: (north * (first.lat as f64 * 1e-7).to_radians().cos(), north), blocked, height };
    let mut around: HashSet<(i32, i32)> = HashSet::new();
    for (rings, name) in raw {
        let rings: Vec<Vec<P>> = rings.iter().map(|r| r.iter().map(|&n| w.xy(n)).collect()).collect();
        let (mut lo, mut hi) = ((f64::MAX, f64::MAX), (f64::MIN, f64::MIN));
        for p in rings.iter().flatten() {
            (lo, hi) = ((lo.0.min(p.0), lo.1.min(p.1)), (hi.0.max(p.0), hi.1.max(p.1)));
        }
        if rings.is_empty() || lo.0 > hi.0 {
            continue;
        }
        for c in cells(lo, hi, 0.0) {
            w.by_cell.entry(c).or_default().push(w.areas.len() as u32);
        }
        around.extend(cells(lo, hi, LINK_M + 50.0));
        w.areas.push(Area { rings, lo, hi, name: name.into() });
    }

    // Water lines and obstacles near a beach.
    let close = |w: &World, ids: &[i64]| coords(ids).windows(2).any(|s| cells(w.xy(s[0]), w.xy(s[1]), 0.0).any(|c| around.contains(&c)));
    let (mut coast, mut inland): (Vec<&[i64]>, Vec<&[i64]>) = (vec![], vec![]);
    let members = o.rels.iter().filter(|r| water(&r.tags)).flat_map(|r| r.ways.iter().filter_map(|m| o.way(m.0)));
    for way in o.ways.iter().filter(|x| water(&x.tags) && tag(&x.tags, "natural") != Some("coastline")).chain(members) {
        inland.push(&way.refs);
    }
    for way in &o.ways {
        if tag(&way.tags, "natural") == Some("coastline") {
            coast.push(&way.refs);
        } else if !water(&way.tags) && wants_way(&way.tags) && !walkable(&way.tags) {
            for s in coords(&way.refs).windows(2) {
                let (a, b) = (w.xy(s[0]), w.xy(s[1]));
                if cells(a, b, 0.0).any(|c| around.contains(&c)) {
                    w.stop.add(a, b);
                }
            }
        }
    }
    coast.retain(|ids| close(&w, ids));
    inland.retain(|ids| close(&w, ids));
    inland.sort_unstable();
    inland.dedup();
    let line = |w: &World, ids: &[i64]| coords(ids).iter().map(|&n| w.xy(n)).collect::<Vec<P>>();
    let coast: Vec<Vec<P>> = chains(&coast).iter().map(|c| line(&w, c)).filter(|c| c.len() > 1).collect();
    let inland: Vec<Vec<P>> = chains(&inland).iter().map(|c| line(&w, c)).filter(|c| c.len() > 1).collect();
    for c in coast.iter().chain(&inland) {
        for s in c.windows(2) {
            w.wet.add(s[0], s[1]);
        }
    }

    // Coastline: land on the left. Lakes and rivers: land is wherever the beach is.
    let mut found: Vec<(Box<str>, Vec<P>)> = vec![];
    for c in &coast {
        w.shore(c, 1.0, &mut found);
    }
    for c in &inland {
        for side in [1.0, -1.0] {
            w.shore(c, side, &mut found);
        }
    }

    // Points of all lines, shared where they meet.
    let mut pts: Vec<P> = vec![];
    let mut at: HashMap<(i64, i64), usize> = HashMap::new();
    let mut point = |p: P, pts: &mut Vec<P>| {
        *at.entry(((p.0 * 10.0).round() as i64, (p.1 * 10.0).round() as i64)).or_insert_with(|| {
            pts.push(p);
            pts.len() - 1
        })
    };
    let mut runs: Vec<(Box<str>, Vec<usize>)> = found.into_iter().map(|(n, r)| (n, r.into_iter().map(|p| point(p, &mut pts)).collect())).collect();

    // Walk across small gaps: between pieces of one beach and to the next beach.
    let ends: Vec<(usize, usize)> = runs.iter().enumerate().flat_map(|(r, x)| [(r, x.1[0]), (r, x.1[x.1.len() - 1])]).collect();
    let mut by_cell: HashMap<(i32, i32), Vec<usize>> = HashMap::new();
    for (i, e) in ends.iter().enumerate() {
        by_cell.entry(cells(pts[e.1], pts[e.1], 0.0).next().expect("one cell")).or_default().push(i);
    }
    let mut pairs = vec![];
    for (i, a) in ends.iter().enumerate() {
        for c in cells(pts[a.1], pts[a.1], GAP_M) {
            for &j in by_cell.get(&c).into_iter().flatten() {
                let b = ends[j];
                let d = len(sub(pts[a.1], pts[b.1]));
                if j > i && a.1 != b.1 && a.0 != b.0 && d <= GAP_M {
                    pairs.push((d, i, j));
                }
            }
        }
    }
    pairs.sort_by(|a, b| a.0.total_cmp(&b.0).then((a.1, a.2).cmp(&(b.1, b.2))));
    let mut taken = vec![false; ends.len()];
    for (_, i, j) in pairs {
        let (a, b) = (ends[i], ends[j]);
        if !taken[i] && !taken[j] && w.free(pts[a.1], pts[b.1]) && w.level(pts[a.1], pts[b.1]) {
            (taken[i], taken[j]) = (true, true);
            runs.push((runs[a.0].0.clone(), vec![a.1, b.1]));
        }
    }

    // Drop what is too short altogether.
    let mut root: Vec<usize> = (0..pts.len()).collect();
    for r in &runs {
        for &p in &r.1[1..] {
            let (a, b) = (find(&mut root, r.1[0]), find(&mut root, p));
            root[a] = b;
        }
    }
    let mut size: HashMap<usize, f64> = HashMap::new();
    for r in &runs {
        *size.entry(find(&mut root, r.1[0])).or_default() += r.1.windows(2).map(|s| len(sub(pts[s[0]], pts[s[1]]))).sum::<f64>();
    }
    runs.retain(|r| size[&find(&mut root, r.1[0])] >= MIN_SHORE_M);

    // Where do ways reach a beach? (length over the sand, node, run, segment, fraction)
    let mut segs: HashMap<(i32, i32), Vec<(usize, usize)>> = HashMap::new();
    for (r, x) in runs.iter().enumerate() {
        for i in 0..x.1.len() - 1 {
            for c in cells(pts[x.1[i]], pts[x.1[i + 1]], 0.0) {
                segs.entry(c).or_default().push((r, i));
            }
        }
    }
    let mut links: Vec<(f64, i64, usize, usize, f64, usize)> = vec![];
    let mut seen = HashSet::new();
    for (wi, walk) in walks.iter().enumerate() {
        for (i, &id) in walk.refs.iter().enumerate() {
            let end = i == 0 || i == walk.refs.len() - 1;
            if walk.over && !end {
                continue;
            }
            let Some(p) = o.coord(id).map(|n| w.xy(n)) else { continue };
            if !around.contains(&cells(p, p, 0.0).next().expect("one cell")) || !seen.insert((id, end)) {
                continue;
            }
            // On the beach or touching it; a way's end also a little way off.
            let reach = if end { EDGE_M } else { 2.0 };
            let on = w.area(p).is_some()
                || cells(p, p, reach).any(|c| w.by_cell.get(&c).into_iter().flatten().any(|&a| w.areas[a as usize].edge(p) <= reach));
            if !on {
                continue;
            }
            let best = cells(p, p, LINK_M)
                .flat_map(|c| segs.get(&c).into_iter().flatten())
                .map(|&(r, s)| {
                    let (d, t) = near(p, pts[runs[r].1[s]], pts[runs[r].1[s + 1]]);
                    (d, r, s, t)
                })
                .min_by(|a, b| a.0.total_cmp(&b.0));
            if let Some((d, r, s, t)) = best {
                let q = mix(pts[runs[r].1[s]], pts[runs[r].1[s + 1]], t);
                // From behind the beach, not down a drop.
                if d <= LINK_M && w.free(p, q) && (w.area(p).is_some() || w.level(p, q)) {
                    links.push((d, id, r, s, t, wi));
                }
            }
        }
    }
    links.sort_by(|a, b| a.0.total_cmp(&b.0).then(a.1.cmp(&b.1)));
    let mut kept: Vec<(P, P, usize)> = vec![];
    let mut cuts: HashMap<(usize, usize), Vec<(f64, usize)>> = HashMap::new();
    let mut joins: Vec<(usize, i64, usize)> = vec![];
    for (_, id, r, s, t, wi) in links {
        let p = w.xy(o.coord(id).expect("checked above"));
        let (a, b) = (pts[runs[r].1[s]], pts[runs[r].1[s + 1]]);
        let q = mix(a, b, t);
        if kept.iter().any(|k| len(sub(k.0, p)) < APART_M && len(sub(k.1, q)) < APART_M || k.2 == wi && len(sub(k.1, q)) < SAME_WAY_M) {
            continue;
        }
        kept.push((p, q, wi));
        let l = len(sub(b, a));
        let node = if t * l < 1.0 {
            runs[r].1[s]
        } else if (1.0 - t) * l < 1.0 {
            runs[r].1[s + 1]
        } else {
            pts.push(q);
            cuts.entry((r, s)).or_default().push((t, pts.len() - 1));
            pts.len() - 1
        };
        joins.push((r, id, node));
    }

    let mut out = Beaches { nodes: pts.iter().map(|&p| w.node(p)).collect(), ways: vec![] };
    let own = |i: usize| -1 - i as i64;
    let tags = |name: &str| -> Tags {
        let mut t: Tags = vec![("highway".into(), "path".into()), ("surface".into(), "sand".into())];
        if !name.is_empty() {
            t.push(("name".into(), name.into()));
        }
        t
    };
    for (r, (name, run)) in runs.iter().enumerate() {
        let mut ids = vec![own(run[0])];
        for s in 0..run.len() - 1 {
            if let Some(c) = cuts.get_mut(&(r, s)) {
                c.sort_by(|a, b| a.0.total_cmp(&b.0));
                ids.extend(c.iter().map(|x| own(x.1)));
            }
            ids.push(own(run[s + 1]));
        }
        out.ways.push((tags(name), ids));
    }
    for (r, id, node) in joins {
        out.ways.push((tags(&runs[r].0), vec![id, own(node)]));
    }
    out
}

#[cfg(test)]
mod tests {
    use super::*;

    /// Node at x metres east, y metres north.
    fn at(x: f64, y: f64) -> Node {
        Node { lat: (y / 111_195.0 * 1e7) as i32, lon: (x / 111_195.0 * 1e7) as i32 }
    }

    fn map(ways: &[(&[(&str, &str)], &[(f64, f64)])]) -> Osm {
        let mut o = Osm::default();
        let mut next = 1;
        for (i, (tags, line)) in ways.iter().enumerate() {
            let mut refs: Vec<i64> = line
                .iter()
                .map(|&(x, y)| {
                    o.push_node(next, at(x, y), &[]);
                    next += 1;
                    next - 1
                })
                .collect();
            if line.first() == line.last() {
                *refs.last_mut().unwrap() = refs[0];
            }
            o.ways.push(crate::osm::Way { id: i as i64, tags: tags.iter().map(|t| (t.0.into(), t.1.into())).collect(), refs });
        }
        o
    }

    const SAND: &[(&str, &str)] = &[("natural", "beach"), ("surface", "sand"), ("name", "Playa")];
    const WAY: &[(&str, &str)] = &[("highway", "footway")];
    const BEACH: &[(f64, f64)] = &[(0.0, 0.0), (800.0, 0.0), (800.0, 50.0), (0.0, 50.0), (0.0, 0.0)];
    // Water to the right of the line, so south of it.
    const COAST: &[(f64, f64)] = &[(-100.0, 0.0), (900.0, 0.0)];

    fn run(o: &Osm) -> Beaches {
        let walks: Vec<Walk> = o.ways.iter().filter(|w| tag(&w.tags, "highway").is_some()).map(|w| Walk { refs: &w.refs, over: false }).collect();
        ways(o, &walks, &|_| false, &|_| 0.0)
    }

    /// Are the two OSM nodes joined over the added ways?
    fn joined(b: &Beaches, x: i64, y: i64) -> bool {
        let mut seen = HashSet::from([x]);
        loop {
            let n = seen.len();
            for s in b.ways.iter().flat_map(|w| w.1.windows(2)) {
                if seen.contains(&s[0]) || seen.contains(&s[1]) {
                    seen.extend([s[0], s[1]]);
                }
            }
            if seen.len() == n {
                break;
            }
        }
        seen.contains(&y)
    }

    #[test]
    fn two_accesses_are_joined() {
        // One way ends on the beach, one 15 m behind it.
        let o = map(&[(&[("natural", "coastline")], COAST), (SAND, BEACH), (WAY, &[(100.0, 200.0), (100.0, 45.0)]), (WAY, &[(700.0, 200.0), (700.0, 65.0)])]);
        let b = run(&o);
        let ends: Vec<i64> = o.ways[2..].iter().map(|w| w.refs[1]).collect();
        assert!(joined(&b, ends[0], ends[1]));
        for n in &b.nodes {
            let y = n.lat as f64 * 1e-7 * 111_195.0;
            assert!((5.0..=50.0).contains(&y), "{y}");
        }
        assert!(b.ways.iter().all(|w| tag(&w.0, "name") == Some("Playa")));
    }

    #[test]
    fn not_over_a_river_mouth_or_a_wall() {
        for barrier in [&[("waterway", "river")][..], &[("barrier", "wall")]] {
            let o = map(&[(&[("natural", "coastline")], COAST), (SAND, BEACH), (barrier, &[(400.0, -20.0), (400.0, 80.0)]), (WAY, &[(100.0, 200.0), (100.0, 45.0)]), (WAY, &[(700.0, 200.0), (700.0, 45.0)])]);
            let b = run(&o);
            assert!(!b.ways.is_empty());
            assert!(!joined(&b, o.ways[3].refs[1], o.ways[4].refs[1]));
        }
    }

    #[test]
    fn not_private_stony_or_tiny() {
        let coast: (&[(&str, &str)], &[(f64, f64)]) = (&[("natural", "coastline")], COAST);
        for t in [&[("natural", "beach"), ("access", "private")][..], &[("natural", "beach"), ("surface", "pebbles")]] {
            assert!(run(&map(&[coast, (t, BEACH)])).ways.is_empty());
        }
        assert!(run(&map(&[coast, (SAND, &[(0.0, 0.0), (100.0, 0.0), (100.0, 50.0), (0.0, 50.0), (0.0, 0.0)])])).ways.is_empty());
    }
}
