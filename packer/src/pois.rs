//! Sehenswertes und Nützliches als Punkte, mit Bedeutung und ohne Dubletten.

use crate::graph::rings;
use crate::osm::{Osm, Tags, tag};
use std::collections::HashMap;
use longcut_core::cost::dist;
use longcut_core::format::{Edge, Node, Poi, PoiKind, Raw, access};
use longcut_core::route::{deg, project};

pub fn wants(t: &Tags) -> bool {
    kind(t).is_some()
}

/// Art und Grundbedeutung.
fn kind(t: &Tags) -> Option<(PoiKind, u8)> {
    use PoiKind::*;
    let v = |k| tag(t, k).unwrap_or("");
    if matches!(v("access"), "private" | "no") || ["disused", "abandoned"].iter().any(|k| v(k) == "yes") {
        return None;
    }
    if v("man_made") == "lighthouse" {
        return Some((Lighthouse, 110));
    }
    let named = tag(t, "name").is_some();
    let by = |k, r| Some((k, r));
    let found = match v("tourism") {
        "viewpoint" => by(Viewpoint, 90),
        "artwork" => by(Art, if named { 40 } else { 15 }),
        "museum" | "gallery" => by(Attraction, 70),
        "attraction" | "zoo" | "aquarium" | "theme_park" => by(Attraction, 60),
        _ => None,
    };
    let found = found.or(match v("natural") {
        "beach" => by(Beach, 60),
        "peak" => by(Peak, 60),
        "spring" | "cave_entrance" | "waterfall" => by(Attraction, 45),
        "water" if named => by(Water, 25),
        _ => None,
    });
    let found = found.or(match v("historic") {
        "castle" | "fort" | "archaeological_site" | "city_gate" | "citywalls" | "aqueduct" | "tower" | "monastery" | "ruins" => by(Historic, 70),
        "monument" | "ship" | "manor" | "windmill" | "watermill" | "church" => by(Historic, 60),
        // Stolpersteine gibt es zu Tausenden, sie würden alles andere verdrängen.
        "memorial" if v("memorial").contains("stolperstein") => None,
        "memorial" | "building" | "wayside_cross" | "wayside_shrine" | "boundary_stone" | "milestone" if named => by(Historic, 15),
        _ => None,
    });
    let found = found.or(match (v("man_made"), v("waterway"), v("place"), v("leisure")) {
        ("windmill" | "watermill" | "watchtower", ..) => by(Historic, 50),
        (_, "waterfall", ..) => by(Attraction, 60),
        (_, _, "square", _) if named => by(Square, 45),
        (.., "park") if named => by(Park, 35),
        (.., "garden") if named && v("garden:type") != "residential" => by(Park, 35),
        (.., "nature_reserve") if named => by(Park, 40),
        _ => None,
    });
    found.or(match v("amenity") {
        "place_of_worship" if named => by(Church, 30),
        "fountain" => by(Art, if named { 35 } else { 15 }),
        "cafe" | "ice_cream" if named => by(Cafe, 20),
        "drinking_water" => by(DrinkingWater, 30),
        "toilets" => by(Toilets, 20),
        "bench" => by(Bench, 1),
        _ => None,
    })
}

/// Bedeutung: fremde Belege zählen mehr als die Art, die Größe nur bei Flächen.
fn rank(t: &Tags, base: u8, area_m2: f64) -> u8 {
    let has = |k: &str| t.iter().any(|(q, _)| &**q == k || q.starts_with(k) && q.as_bytes().get(k.len()) == Some(&b':'));
    let mut r = base as f64;
    if has("wikipedia") {
        r += 50.0;
    }
    if has("wikidata") {
        r += 30.0;
    }
    if has("heritage") {
        r += 20.0;
    }
    let langs = t.iter().filter(|(k, _)| k.starts_with("name:")).count();
    r += (langs.min(10) * 3) as f64 + t.len().min(25) as f64;
    if area_m2 > 5000.0 {
        r += ((area_m2 / 5000.0).log10() * 12.0).min(30.0);
    }
    r.min(255.0) as u8
}

struct Found {
    at: Node,
    /// Umriss, falls eine Fläche.
    ring: Vec<Node>,
    kind: PoiKind,
    rank: u8,
    name: String,
}

/// Fläche in m² und Schwerpunkt.
fn centroid(r: &[Node]) -> (f64, Node) {
    let o = r[0];
    let k = (o.lat as f64 * 1e-7).to_radians().cos();
    let xy = |p: Node| ((p.lon - o.lon) as f64 * k, (p.lat - o.lat) as f64);
    let (mut a, mut x, mut y) = (0.0, 0.0, 0.0);
    for i in 0..r.len() {
        let ((x0, y0), (x1, y1)) = (xy(r[i]), xy(r[(i + 1) % r.len()]));
        let c = x0 * y1 - x1 * y0;
        a += c;
        x += (x0 + x1) * c;
        y += (y0 + y1) * c;
    }
    if a.abs() < 1.0 {
        return (0.0, o);
    }
    let at = Node { lat: o.lat + (y / (3.0 * a)) as i32, lon: o.lon + (x / (3.0 * a) / k) as i32 };
    ((a / 2.0).abs() * 0.011_119_5f64.powi(2), at)
}

pub fn find(o: &Osm, raw: &mut Raw) {
    let mut all: Vec<Found> = vec![];
    let mut add = |t: &Tags, ring: Vec<Node>, at: Option<Node>| {
        let Some((kind, base)) = kind(t) else { return };
        let (area, mid) = if ring.len() > 2 { centroid(&ring) } else { (0.0, at.unwrap_or_default()) };
        let name = tag(t, "name").unwrap_or("").to_string();
        all.push(Found { at: mid, rank: rank(t, base, area), ring, kind, name });
    };
    for (_, p, t) in &o.nodes {
        add(t, vec![], Some(*p));
    }
    for w in &o.ways {
        let pts: Vec<Node> = w.refs.iter().filter_map(|&i| o.coord(i)).collect();
        let closed = w.refs.first() == w.refs.last() && pts.len() > 3;
        // Mauern und Wälle sind Linien: ihre Mitte zählt.
        if let Some(&mid) = pts.get(pts.len() / 2) {
            add(&w.tags, if closed { pts } else { vec![] }, Some(mid));
        }
    }
    for r in &o.rels {
        if kind(&r.tags).is_some() {
            let big = rings(r, o).into_iter().map(|c| c.iter().filter_map(|&i| o.coord(i)).collect::<Vec<_>>()).filter(|c| c.len() > 3).max_by(|a, b| centroid(a).0.total_cmp(&centroid(b).0));
            if let Some(ring) = big {
                add(&r.tags, ring, None);
            }
        }
    }
    let ways = Near::new(raw);
    for f in &mut all {
        if !f.ring.is_empty() {
            f.at = ways.edge_point(&f.ring, f.at);
        }
    }
    let [s, w, n, e] = raw.meta.bbox.map(|v| (v * 1e7) as i32);
    all.retain(|f| f.at.lat >= s && f.at.lat <= n && f.at.lon >= w && f.at.lon <= e);

    // Dubletten: gleicher Name (oder beide ohne Namen, gleiche Art) in der Nähe; der wichtigere Eintrag bleibt.
    all.sort_by(|a, b| b.rank.cmp(&a.rank).then(a.at.lat.cmp(&b.at.lat)).then(a.at.lon.cmp(&b.at.lon)));
    let cell = |p: Node| (p.lat.div_euclid(30_000), p.lon.div_euclid(45_000)); // etwa 300 m
    let mut kept: HashMap<(i32, i32), Vec<usize>> = HashMap::new();
    let mut out: Vec<usize> = vec![];
    for (i, f) in all.iter().enumerate() {
        let c = cell(f.at);
        let twin = (-1..=1).flat_map(|y| (-1..=1).map(move |x| (c.0 + y, c.1 + x))).flat_map(|c| kept.get(&c).into_iter().flatten()).any(|&j| {
            let g = &all[j];
            let m = dist(deg(f.at), deg(g.at));
            if f.name.is_empty() { g.kind == f.kind && m < if f.kind == PoiKind::Bench { 5.0 } else { 40.0 } } else { g.name == f.name && m < 300.0 }
        });
        if !twin {
            kept.entry(c).or_default().push(i);
            out.push(i);
        }
    }
    out.sort_by_key(|&i| (all[i].at.lat, all[i].at.lon));
    let mut names: HashMap<&str, u32> = HashMap::new();
    for i in out {
        let f = &all[i];
        let name = *names.entry(&f.name).or_insert_with(|| raw.add_string(&f.name));
        raw.pois.push(Poi { lat: f.at.lat, lon: f.at.lon, name, kind: f.kind as u8, rank: f.rank, _pad: 0 });
    }
}

/// Begehbare Kanten im Raster.
struct Near {
    cells: HashMap<(i32, i32), Vec<(Node, Node)>>,
}
const CELL: i32 = 10_000; // etwa 110 m

impl Near {
    fn new(raw: &Raw) -> Near {
        let mut cells: HashMap<_, Vec<_>> = HashMap::new();
        for w in raw.edges.windows(2) {
            let (e, next): (&Edge, &Edge) = (&w[0], &w[1]);
            if (e.access | e.access >> 4) & access::FOOT == 0 {
                continue;
            }
            let mut p = raw.nodes[e.a as usize];
            for &q in raw.geom[e.geom as usize..next.geom as usize].iter().chain([&raw.nodes[e.b as usize]]) {
                let mid = Node { lat: p.lat + (q.lat - p.lat) / 2, lon: p.lon + (q.lon - p.lon) / 2 };
                cells.entry((mid.lat.div_euclid(CELL), mid.lon.div_euclid(CELL))).or_default().push((p, q));
                p = q;
            }
        }
        Near { cells }
    }

    fn off(&self, p: Node) -> f64 {
        let (y, x) = (p.lat.div_euclid(CELL), p.lon.div_euclid(CELL));
        (-1..=1)
            .flat_map(|dy| (-1..=1).map(move |dx| (y + dy, x + dx)))
            .flat_map(|c| self.cells.get(&c).into_iter().flatten())
            .map(|&(a, b)| project(deg(p), deg(a), deg(b)).1)
            .fold(f64::INFINITY, f64::min)
    }

    /// Schwerpunkt, wenn ein Weg dort vorbeiführt; sonst der Randpunkt, der einem Weg am nächsten liegt.
    fn edge_point(&self, ring: &[Node], mid: Node) -> Node {
        if self.off(mid) <= 50.0 {
            return mid;
        }
        let best = ring.iter().map(|&p| (self.off(p), dist(deg(p), deg(mid)), p)).min_by(|a, b| {
            // Auf 10 m gleich nah: der zur Mitte nähere Punkt.
            ((a.0 / 10.0).floor()).total_cmp(&(b.0 / 10.0).floor()).then(a.1.total_cmp(&b.1))
        });
        best.filter(|b| b.0.is_finite()).map_or(mid, |b| b.2)
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn centroid_of_square() {
        let n = |lat, lon| Node { lat, lon };
        let (a, c) = centroid(&[n(0, 0), n(0, 10_000), n(10_000, 10_000), n(10_000, 0), n(0, 0)]);
        assert_eq!(c, n(5000, 5000));
        assert!((a - 111.195f64.powi(2)).abs() < 1.0, "{a}");
    }

    #[test]
    fn evidence_beats_kind() {
        let t = |v: &[(&str, &str)]| v.iter().map(|(k, v)| ((*k).into(), (*v).into())).collect::<Tags>();
        let plain = t(&[("tourism", "viewpoint")]);
        let known = t(&[("historic", "memorial"), ("name", "X"), ("wikipedia", "de:X"), ("wikidata", "Q1"), ("heritage", "2")]);
        assert!(rank(&known, kind(&known).unwrap().1, 0.0) > rank(&plain, kind(&plain).unwrap().1, 0.0));
        assert!(kind(&t(&[("tourism", "viewpoint"), ("access", "private")])).is_none());
        assert!(kind(&t(&[("amenity", "cafe")])).is_none());
    }
}
