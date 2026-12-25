//! Führung gegen erzeugte GPS-Spuren mit zeitlich korreliertem Rauschen. Alles deterministisch.
//! Messwerte: `cargo test --release -p umweg-core --test nav_traces -- --nocapture`.

use umweg_core::api::*;
use umweg_core::nav::Nav;

type P = (f64, f64); // Meter Ost, Nord
const ORIGIN: LatLon = [53.55, 9.99];
const T0: i64 = 1_800_000_000_000;

fn deg(p: P) -> LatLon {
    [ORIGIN[0] + p.1 / 111_195.0, ORIGIN[1] + p.0 / (111_195.0 * ORIGIN[0].to_radians().cos())]
}
fn dist(a: P, b: P) -> f64 {
    (a.0 - b.0).hypot(a.1 - b.1)
}

struct Rng(u64);
impl Rng {
    fn uniform(&mut self) -> f64 {
        self.0 = self.0.wrapping_add(0x9e37_79b9_7f4a_7c15);
        let mut z = self.0;
        z = (z ^ (z >> 30)).wrapping_mul(0xbf58_476d_1ce4_e5b9);
        z = (z ^ (z >> 27)).wrapping_mul(0x94d0_49bb_1331_11eb);
        ((z ^ (z >> 31)) >> 11) as f64 / (1u64 << 53) as f64
    }
    fn normal(&mut self) -> f64 {
        (-2.0 * (1.0 - self.uniform()).ln()).sqrt() * (std::f64::consts::TAU * self.uniform()).cos()
    }
    fn range(&mut self, a: f64, b: f64) -> f64 {
        a + (b - a) * self.uniform()
    }
}

/// Route aus Eckpunkten: jede Ecke über 30° ist ein Schritt.
fn route(pts: &[P], speed: f64) -> Route {
    let mut m = vec![0.0];
    for w in pts.windows(2) {
        m.push(m[m.len() - 1] + dist(w[0], w[1]));
    }
    let step = |i: usize, turn| Step { i: i as u32, m: m[i], turn, name: String::new(), class: 1, exit: 0 };
    let mut steps = vec![step(0, Turn::Depart)];
    for i in 1..pts.len() - 1 {
        let dir = |a: P, b: P| (b.0 - a.0).atan2(b.1 - a.1).to_degrees();
        let t = (dir(pts[i], pts[i + 1]) - dir(pts[i - 1], pts[i]) + 540.0).rem_euclid(360.0) - 180.0;
        if t.abs() > 150.0 {
            steps.push(step(i, Turn::UTurn));
        } else if t.abs() > 30.0 {
            steps.push(step(i, if t > 0.0 { Turn::Right } else { Turn::Left }));
        }
    }
    steps.push(step(pts.len() - 1, Turn::Arrive));
    let len = m[m.len() - 1];
    let segs = m.windows(2).enumerate().map(|(i, w)| Seg {
        i: i as u32, beauty: 50, len_m: (w[1] - w[0]) as f32, dur_s: ((w[1] - w[0]) / speed) as f32,
        push: false, steps: false, f: Default::default(),
    });
    Route {
        kind: Kind::Scenic, dur_s: len / speed, len_m: len, up_m: 0.0, down_m: 0.0, beauty: 50.0,
        line: pts.iter().map(|p| deg(*p)).collect(), segs: segs.collect(), why: vec![], pois: vec![], steps, warn: vec![],
    }
}

/// Wahre Positionen im Sekundentakt entlang eines Wegs.
fn walk(pts: &[P], speed: f64) -> Vec<P> {
    let mut out = vec![pts[0]];
    let mut left = speed;
    for w in pts.windows(2) {
        let len = dist(w[0], w[1]);
        while left <= len {
            let f = left / len;
            out.push((w[0].0 + (w[1].0 - w[0].0) * f, w[0].1 + (w[1].1 - w[0].1) * f));
            left += speed;
        }
        left -= len;
    }
    out.push(pts[pts.len() - 1]);
    out
}
fn stay(at: P, secs: usize) -> Vec<P> {
    vec![at; secs]
}

/// Rauschen: Gauß-Markov mit 30 s Gedächtnis; `acc` ist der 68-%-Radius. Die gemeldete Genauigkeit
/// weicht um ±30 % davon ab, Tempo und Kurs kommen wie beim echten GPS aus der Bewegung.
fn fixes(truth: &[P], acc: f64, rng: &mut Rng) -> Vec<Fix> {
    let sd = acc / 1.51;
    let (mut x, mut y) = (rng.normal() * sd, rng.normal() * sd);
    let keep: f64 = (-1.0f64 / 30.0).exp();
    let fresh = (1.0 - keep * keep).sqrt() * sd;
    truth.iter().enumerate().map(|(i, p)| {
        x = x * keep + rng.normal() * fresh;
        y = y * keep + rng.normal() * fresh;
        let (a, b) = (truth[i.saturating_sub(1)], truth[(i + 1).min(truth.len() - 1)]);
        let v = dist(a, b) / 2.0;
        Fix {
            at: deg((p.0 + x + rng.normal(), p.1 + y + rng.normal())),
            acc: acc * rng.range(0.7, 1.3),
            t: T0 + i as i64 * 1000,
            speed: Some((v + rng.normal() * 0.3).max(0.0)),
            bearing: (v > 0.5).then(|| ((b.0 - a.0).atan2(b.1 - a.1).to_degrees() + rng.normal() * 15.0).rem_euclid(360.0)),
        }
    }).collect()
}

fn run(nav: &mut Nav, fixes: &[Fix]) -> Vec<NavView> {
    fixes.iter().map(|f| nav.update(*f)).collect()
}
fn count(views: &[NavView], f: impl Fn(&NavEvent) -> bool) -> usize {
    views.iter().flat_map(|v| &v.events).filter(|e| f(e)).count()
}
fn off(views: &[NavView]) -> usize {
    count(views, |e| *e == NavEvent::OffRoute)
}
fn arrived(views: &[NavView]) -> usize {
    count(views, |e| *e == NavEvent::Arrived)
}

/// Zufälliger Stadtweg: Stücke von 25 bis 250 m mit Abzweigen von 40 bis 120°.
fn city(rng: &mut Rng, n: usize) -> Vec<P> {
    let (mut p, mut dir) = ((0.0, 0.0), rng.range(0.0, 6.28));
    let mut out = vec![p];
    for _ in 0..n {
        let len = 25.0 * (10f64).powf(rng.uniform());
        p = (p.0 + len * f64::sin(dir), p.1 + len * f64::cos(dir));
        out.push(p);
        dir += rng.range(0.7, 2.1) * if rng.uniform() < 0.5 { -1.0 } else { 1.0 };
    }
    out
}

/// Zählt je Abbiegung: verpasst, doppelt, zu spät (erst nach der Ecke).
#[derive(Default, Debug)]
struct Said { turns: usize, missed: usize, twice: usize, late: usize, early: usize }
fn said(r: &Route, truth_m: &[f64], views: &[NavView], out: &mut Said, max_early: f64) {
    for (k, s) in r.steps.iter().enumerate().filter(|(_, s)| ![Turn::Depart, Turn::Arrive].contains(&s.turn)) {
        out.turns += 1;
        for stage in [1, 2] {
            let at: Vec<usize> = views.iter().enumerate()
                .filter(|(_, v)| v.events.iter().any(|e| matches!(e, NavEvent::Turn { step, stage: s, .. } if *step == k as u32 && *s == stage)))
                .map(|(i, _)| i).collect();
            out.twice += at.len().saturating_sub(1);
            if stage == 2 {
                match at.first() {
                    None => out.missed += 1,
                    Some(&i) if truth_m[i] > s.m + 3.0 => out.late += 1,
                    Some(&i) if truth_m[i] < s.m - max_early => out.early += 1,
                    _ => {}
                }
            }
        }
    }
}

fn normal(profile: Profile, speed: f64, runs: u64) {
    for acc in [5.0, 10.0, 15.0, 25.0] {
        let (mut s, mut alarms, mut secs, mut no_end, mut early_end) = (Said::default(), 0, 0, 0, 0);
        let mut err = vec![];
        for seed in 0..runs {
            let mut rng = Rng(seed * 1000 + acc as u64);
            let pts = city(&mut rng, 14);
            let r = route(&pts, 1.05 * speed);
            let mut truth = walk(&pts, speed);
            let truth_m: Vec<f64> = (0..truth.len()).map(|i| (i as f64 * speed).min(r.len_m)).chain([r.len_m; 40]).collect();
            truth.extend(stay(pts[pts.len() - 1], 40));
            let v = run(&mut Nav::new(r.clone(), profile, None), &fixes(&truth, acc, &mut rng));
            alarms += off(&v);
            for (i, x) in v.iter().enumerate().filter(|(_, x)| x.events.contains(&NavEvent::OffRoute)) {
                println!("   Fehlalarm seed {seed}: i {i} wahr {:.0} m {:.0} off {:.0}", truth_m[i], x.state.m, x.off_m);
            }
            secs += v.len();
            said(&r, &truth_m, &v, &mut s, 60.0 * speed / 1.3);
            match v.iter().position(|v| v.state.arrived) {
                None => no_end += 1,
                Some(i) => early_end += (r.len_m - truth_m[i] > 60.0) as usize,
            }
            err.extend(v.iter().zip(&truth_m).take_while(|(v, _)| !v.state.arrived).map(|(v, m)| (v.state.m - m).abs()));
        }
        err.sort_by(f64::total_cmp);
        println!(
            "{profile:?} {acc:>2} m: {:.1} h, falsch verlassen {alarms}, {s:?}, nicht angekommen {no_end}, zu früh {early_end}, Fehler entlang Median {:.0} m, 95 % {:.0} m",
            secs as f64 / 3600.0, err[err.len() / 2], err[err.len() * 95 / 100]
        );
    }
}

#[test]
fn normal_walk_and_ride() {
    normal(Profile::Foot, 1.35, 300);
    normal(Profile::Bike, 4.8, 300);
}
#[test]
fn zz() {
    for (seed, acc, to) in [(148u64, 25.0, 64), (283, 25.0, 54), (65, 15.0, 160)] {
        let mut rng = Rng(seed * 1000 + acc as u64);
        let pts = city(&mut rng, 14);
        let r = route(&pts, 1.05 * 4.8);
        println!("Schritte {:?}", r.steps.iter().map(|s| s.m as i32).collect::<Vec<_>>());
        println!("Ecken {:?}", pts.iter().map(|s| (s.0 as i32, s.1 as i32)).collect::<Vec<_>>());
        let truth = walk(&pts, 4.8);
        let f = fixes(&truth, acc, &mut rng);
        let v = run(&mut Nav::new(r, Profile::Bike, None), &f);
        for i in to - 35..to {
            let b = ((f[i].at[1] - ORIGIN[1]) * 111195.0 * 0.594, (f[i].at[0] - ORIGIN[0]) * 111195.0);
            println!("Spur: {i} wahr {:.0} ({:.0},{:.0}) fix ({:.0},{:.0}) acc {:.0} v {:.1} b {:.0} m {:.0} off {:.0} brg {:.0}", i as f64 * 4.8, truth[i].0, truth[i].1, b.0, b.1, f[i].acc, f[i].speed.unwrap(), f[i].bearing.unwrap_or(-1.0), v[i].state.m, v[i].off_m, v[i].bearing);
        }
    }
}
