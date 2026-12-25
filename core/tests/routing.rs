//! Eigenschaften der fertigen Routen auf zufälligen kleinen Städten.

use proptest::prelude::*;
use longcut_core::api::{Err, Kind, Profile, RoundReq, RouteReq, Taste, Turn};
use longcut_core::cost::dist;
use longcut_core::format::{Ban, Class, Edge, Graph, Meta, Node, REV, Raw, access, feat, flag};
use longcut_core::route::Region;

const N: i32 = 9;
const LAT: i32 = 535_500_000;
const LON: i32 = 99_900_000;

/// Straßenraster mit Lücken, Einbahnen, Sperren, Treppen, Abbiegeverboten und zufälligen Merkmalen.
fn city(bits: &[u32]) -> Raw {
    let mut r = Raw { meta: Meta { id: "test".into(), bbox: [53.5, 9.9, 53.7, 10.1], ..Meta::default() }, ..Raw::default() };
    for y in 0..N {
        for x in 0..N {
            let j = bits[(y * N + x) as usize] as i32;
            r.nodes.push(Node { lat: LAT + y * 12_000 + j % 3000, lon: LON + x * 20_000 + (j / 7) % 5000 });
        }
    }
    let name = r.add_string("Hauptstraße");
    let mut k = 0;
    for y in 0..N {
        for x in 0..N {
            for (dy, dx) in [(0, 1), (1, 0)] {
                if y + dy >= N || x + dx >= N {
                    continue;
                }
                k += 1;
                let b = bits[k % bits.len()].rotate_left(k as u32 % 31);
                let (a, c) = ((y * N + x) as u32, ((y + dy) * N + x + dx) as u32);
                if b % 11 == 0 {
                    continue;
                }

                let len = dist(deg(r.nodes[a as usize]), deg(r.nodes[c as usize]));
                let acc = match b % 9 {
                    0 => access::FOOT,
                    1 => access::FOOT | access::PUSH,
                    2 => 0,
                    _ => access::FOOT | access::BIKE | access::SCOOTER,
                };
                let back = if b % 7 == 0 { acc & access::FOOT } else { acc };
                let car = match (b >> 3) % 12 {
                    0 => 0,
                    1 => access::CAR_DEST,
                    _ => access::CAR,
                };
                let (acc, back) = (acc | car, back | if (b >> 7) % 6 == 0 { 0 } else { car });
                let mut f = [0; feat::COUNT];
                for (i, v) in f.iter_mut().enumerate() {
                    *v = b.rotate_left(i as u32 * 3) as u8;
                }
                r.edges.push(Edge {
                    a,
                    b: c,
                    len_dm: (len * 10.0) as u32,
                    geom: r.geom.len() as u32,
                    name: if b % 3 == 0 { name } else { 0 },
                    up_dm: (b % 40) as u16,
                    down_dm: (b / 40 % 40) as u16,
                    class: if b % 13 == 0 { Class::Steps } else { Class::Residential } as u8,
                    access: acc | back << access::BACK,
                    speed: [30 + (b % 70) as u8; 2],
                    sac: if b % 17 == 0 { 4 } else { 0 },
                    flags: if b % 13 == 0 { flag::STEPS } else { 0 } | if b % 5 == 0 { flag::DANGER_FOOT } else { 0 } | if b % 2 == 0 { flag::LIT } else { 0 },
                    beauty: (b >> 8) as u8,
                    f,
                    ..Edge::default()
                });
            }
        }
    }
    r.link();
    for n in 0..r.nodes.len() {
        let leaving = &r.halves[r.first[n] as usize..r.first[n + 1] as usize];
        for x in leaving {
            for y in leaving {
                if x != y && (x.edge.wrapping_mul(2_654_435_761) ^ y.edge ^ bits[n % bits.len()]) % 7 == 0 {
                    r.bans.push(Ban { from: x.edge ^ REV, via: n as u32, to: y.edge });
                }
            }
        }
    }
    r.bans.sort_unstable_by_key(|b| (b.from, b.to));
    r
}

fn deg(n: Node) -> [f64; 2] {
    [n.lat as f64 * 1e-7, n.lon as f64 * 1e-7]
}

/// Halbkante, auf der das Linienstück p→q liegt. Im Raster ist sie eindeutig.
fn under(g: &Graph, p: [f64; 2], q: [f64; 2]) -> Option<u32> {
    g.edges().iter().enumerate().find_map(|(i, _)| {
        let l = g.line(i as u32, false);
        let (a, b) = (deg(l[0]), deg(l[l.len() - 1]));
        let on = |x| longcut_core::route::project(x, a, b).1 < 0.3;
        let forward = (q[0] - p[0]) * (b[0] - a[0]) + (q[1] - p[1]) * (b[1] - a[1]) > 0.0;
        (on(p) && on(q)).then_some(i as u32 | if forward { 0 } else { REV })
    })
}

/// Halbkanten der Route der Reihe nach.
fn halves(g: &Graph, line: &[[f64; 2]]) -> Vec<u32> {
    let mut out: Vec<u32> = line.windows(2).filter(|w| dist(w[0], w[1]) > 0.5).filter_map(|w| under(g, w[0], w[1])).collect();
    out.dedup();
    out
}

/// Kein verbotenes Abbiegen, kein Wenden außer am Ende einer Sackgasse, Anliegerwege nur an den Enden.
fn car_rules(g: &Graph, line: &[[f64; 2]]) -> Result<(), String> {
    let path = halves(g, line);
    let edge = |h: u32| &g.edges()[(h & !REV) as usize];
    for w in path.windows(2) {
        if g.banned(w[0], w[1]) {
            return Err(format!("verbotenes Abbiegen {w:?}"));
        }
        if w[1] == w[0] ^ REV {
            let e = edge(w[0]);
            let via = if w[0] & REV != 0 { e.a } else { e.b };
            let other = g.out(via).iter().any(|x| x.edge != w[1] && edge(x.edge).sac <= 2 && edge(x.edge).access(x.edge & REV != 0) & access::CAR != 0);
            if other {
                return Err(format!("Wenden mitten im Netz {w:?}"));
            }
        }
    }
    let only = |h: &u32| edge(*h).access(*h & REV != 0) & access::CAR == 0;
    let head = path.iter().position(|h| !only(h)).unwrap_or(path.len());
    let tail = path.iter().rposition(|h| !only(h)).map_or(path.len(), |i| i + 1);
    // Zwischen dem ersten und letzten freien Stück höchstens noch Anliegerwege, die zu einem Ende gehören.
    let ends: Vec<u32> = path[..head].iter().chain(&path[tail.max(head)..]).chain(path.first()).chain(path.last()).map(|h| h & !REV).collect();
    // Freie Straßen außerhalb des größten Netzes gehören zum Anliegerbereich dahinter.
    let free = |j: u32| (edge(j).access(false) | edge(j).access(true)) & access::CAR != 0;
    // Größtes Netz, in dem man frei hin und zurück kommt.
    let reach = |from: u32, back: bool| {
        let mut net = vec![from];
        let mut k = 0;
        while k < net.len() {
            for x in g.out(net[k]) {
                let h = if back { x.edge ^ REV } else { x.edge };
                if edge(h).access(h & REV != 0) & access::CAR != 0 && !net.contains(&x.to) {
                    net.push(x.to);
                }
            }
            k += 1;
        }
        net
    };
    let nodes = (0..g.nodes().len() as u32).map(|n| {
        let back = reach(n, true);
        reach(n, false).into_iter().filter(|m| back.contains(m)).collect::<Vec<_>>()
    });
    let big = nodes.max_by_key(Vec::len).unwrap_or_default();
    let main: Vec<u32> = (0..g.edges().len() as u32).filter(|&j| free(j) && big.contains(&edge(j).a) && big.contains(&edge(j).b)).collect();
    let near = |h: u32| {
        let mut seen = vec![h & !REV];
        let mut i = 0;
        while i < seen.len() {
            let e = &g.edges()[seen[i] as usize];
            for x in g.out(e.a).iter().chain(g.out(e.b)) {
                let j = x.edge & !REV;
                let f = &g.edges()[j as usize];
                if (f.access(false) | f.access(true)) & access::CARS != 0 && !main.contains(&j) && !seen.contains(&j) {
                    seen.push(j);
                }
            }
            i += 1;
        }
        ends.iter().any(|e| seen.contains(e))
    };
    match path.iter().find(|h| only(h) && !near(**h)) {
        Some(h) => Err(format!("Anliegerweg {h} mitten in der Route")),
        None => Ok(()),
    }
}

fn spot() -> impl Strategy<Value = [f64; 2]> {
    (0.0..1.0f64, 0.0..1.0f64).prop_map(|(y, x)| [53.55 + y * 0.0096, 9.99 + x * 0.016])
}

/// Prüft eine Route gegen den Graphen: jeder Punkt liegt auf einer für das Profil erlaubten Kante.
fn on_allowed(g: &Graph, p: Profile, line: &[[f64; 2]]) -> bool {
    line.windows(2).filter(|w| dist(w[0], w[1]) > 0.5).all(|w| {
        let mid = [(w[0][0] + w[1][0]) / 2.0, (w[0][1] + w[1][1]) / 2.0];
        g.edges().iter().enumerate().any(|(i, e)| {
            let l = g.line(i as u32, false);
            let d = |n: Node| [n.lat as f64 * 1e-7, n.lon as f64 * 1e-7];
            let (a, b) = (d(l[0]), d(l[1]));
            let near = longcut_core::route::project(mid, a, b).1 < 0.3;
            let forward = (w[1][0] - w[0][0]) * (b[0] - a[0]) + (w[1][1] - w[0][1]) * (b[1] - a[1]) > 0.0;
            let bits = e.access(!forward);
            near && e.sac <= 2
                && match p {
                    Profile::Foot => bits & access::FOOT != 0,
                    Profile::Bike => bits & (access::BIKE | access::PUSH) != 0,
                    Profile::Scooter => bits & (access::SCOOTER | access::PUSH) != 0,
                    Profile::Car => bits & access::CARS != 0,
                }
        })
    })
}

proptest! {
    #![proptest_config(ProptestConfig::with_cases(400))]

    #[test]
    fn routes_are_legal_and_in_budget(
        bits in prop::collection::vec(any::<u32>(), 200),
        from in spot(), to in spot(),
        prof in prop_oneof![Just(Profile::Foot), Just(Profile::Bike), Just(Profile::Scooter), Just(Profile::Car)],
        time in 1_780_000_000i64..1_810_000_000,
        taste in prop::array::uniform12(-1f32..1.0),
        max_s in prop::option::of(100f64..4000.0),
    ) {
        let r = Region::new(Graph::from_raw(&city(&bits)), 1_000_000);
        let req = RouteReq { from, to, profile: prof, time, taste: Taste(taste), max_s, ..RouteReq::default() };
        let out = match r.route(&req) {
            Ok(o) => o,
            Err(e) => {
                prop_assert!(matches!(e, Err::NoRoute | Err::TooClose | Err::NoWayStart | Err::NoWayEnd), "{e:?}");
                return Ok(());
            }
        };
        prop_assert!(!out.routes.is_empty());
        let direct = r.route(&RouteReq { only: Some(Kind::Direct), ..req.clone() }).unwrap().routes.remove(0);
        for x in &out.routes {
            prop_assert!(on_allowed(&r.g, prof, &x.line), "{:?} benutzt gesperrten Weg", x.kind);
            if prof == Profile::Car {
                prop_assert_eq!(car_rules(&r.g, &x.line), Ok(()), "{:?}", x.kind);
            }
            let cap = match max_s {
                Some(m) if m >= direct.dur_s => m,
                _ => direct.dur_s * 1.6 + 900.0,
            };
            prop_assert!(x.kind == Kind::Direct || x.dur_s <= cap + 1.0, "{} > {cap}", x.dur_s);
            // Länge stimmt mit der Linie überein, Abschnitte und Schritte sind geordnet.
            let len: f64 = x.line.windows(2).map(|w| dist(w[0], w[1])).sum();
            prop_assert!((len - x.len_m).abs() < 2.0 + 0.01 * len, "{len} statt {}", x.len_m);
            prop_assert_eq!(x.segs[0].i, 0);
            prop_assert!(x.segs.windows(2).all(|s| s[0].i <= s[1].i));
            prop_assert!((x.segs.iter().map(|s| s.dur_s as f64).sum::<f64>() - x.dur_s).abs() < 1.0);
            prop_assert_eq!(x.steps[0].turn, Turn::Depart);
            prop_assert_eq!(x.steps.last().unwrap().turn, Turn::Arrive);
            prop_assert!(x.steps.windows(2).all(|s| s[0].m <= s[1].m && s[0].i <= s[1].i));
            prop_assert!((0.0..=100.0).contains(&x.beauty));
        }
    }

    #[test]
    fn rounds_come_home(
        bits in prop::collection::vec(any::<u32>(), 200), from in spot(), dur in 600f64..2400.0, seed in 0u32..5,
        profile in prop_oneof![Just(Profile::Foot), Just(Profile::Car)],
    ) {
        let r = Region::new(Graph::from_raw(&city(&bits)), 1_000_000);
        // Im Auto ist das Raster in wenigen Minuten durchfahren.
        let dur = if profile == Profile::Car { dur / 4.0 } else { dur }.max(300.0);
        let req = RoundReq { from, profile, dur_s: dur, seed, time: 1_782_040_000, ..RoundReq::default() };
        if let Ok(out) = r.round(&req) {
            for x in out.routes {
                prop_assert!((x.dur_s - dur).abs() <= 0.21 * dur, "{} statt {dur}", x.dur_s);
                prop_assert!(dist(x.line[0], *x.line.last().unwrap()) < 1.0);
                prop_assert!(on_allowed(&r.g, profile, &x.line));
                if profile == Profile::Car {
                    prop_assert_eq!(car_rules(&r.g, &x.line), Ok(()));
                }
            }
        }
    }
}

/// Schutz davor, dass die Tests oben nur Fehlschläge sehen.
#[test]
fn most_requests_find_a_way() {
    for (profile, round_s, want) in [(Profile::Foot, 1500.0, (70, 30, 50)), (Profile::Car, 400.0, (40, 15, 40))] {
        let (mut routes, mut kinds, mut rounds) = (0, 0, 0);
        for s in 0..100u32 {
            let bits: Vec<u32> = (0..200u32).map(|i| (s * 1000 + i).wrapping_mul(2_654_435_761).rotate_left(i % 13)).collect();
            let r = Region::new(Graph::from_raw(&city(&bits)), 1_000_000);
            let req = RouteReq { from: [53.5502, 9.9902], to: [53.5590, 10.0050], profile, time: 1_782_040_000, ..RouteReq::default() };
            if let Ok(o) = r.route(&req) {
                routes += 1;
                kinds += usize::from(o.routes.len() > 1);
            }
            rounds += usize::from(r.round(&RoundReq { from: [53.5545, 9.997], profile, dur_s: round_s, time: 1_782_040_000, ..RoundReq::default() }).is_ok());
        }
        println!("{profile:?}: {routes} Routen, {kinds} mit Auswahl, {rounds} Rundwege von 100");
        assert!(routes > want.0 && kinds > want.1 && rounds > want.2, "{profile:?}: {routes} {kinds} {rounds}");
    }
}

/// Der Prüfstein aus dem Auftrag: Start und Ziel liegen an einer Straße, zwei Querwege führen zur Promenade.
/// Die kürzeste Summe bliebe auf der Straße; „Schönste“ muss ans Meer.
#[test]
fn scenic_goes_to_the_sea() {
    let at = |y: i32, x: i32| Node { lat: 388_400_000 + y * 18_000, lon: 1_100_000 + x * 23_000 };
    let mut r = Raw { nodes: (0..2).flat_map(|y| (0..4).map(move |x| at(y, x))).collect(), ..Raw::default() };
    let mut way = |a: u32, b: u32, beauty: u8, sea: u8, quiet: u8| {
        let mut f = [0; feat::COUNT];
        (f[feat::SEA], f[feat::QUIET]) = (sea, quiet);
        let m = dist(deg(r.nodes[a as usize]), deg(r.nodes[b as usize]));
        r.edges.push(Edge { a, b, len_dm: (m * 10.0) as u32, access: 0xff, beauty, f, flags: flag::LIT, ..Edge::default() });
    };
    for x in 0..3 {
        way(x, x + 1, 110, 0, 60);
        way(x + 4, x + 5, 200, 220, 230);
    }
    way(0, 4, 130, 40, 200);
    way(3, 7, 130, 40, 200);
    r.edges.push(Edge::default());
    r.meta.bbox = [38.83, 0.10, 38.86, 0.13];
    r.link();
    let region = Region::new(Graph::from_raw(&r), 1000);
    let req = RouteReq { from: deg(at(0, 0)), to: deg(at(0, 3)), time: 1_782_040_000, ..RouteReq::default() };
    let out = region.route(&req).unwrap().routes;
    assert!(out[0].why.iter().any(|w| w.k == "sea" && w.m > 500.0), "{:?}", out[0].why);
    let direct = out.last().unwrap();
    assert!(out[0].dur_s > direct.dur_s && out[0].beauty > direct.beauty + 20.0);
}
