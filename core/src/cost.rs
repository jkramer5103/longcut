//! Zeit und „Unlust“ je Wegstück. Die Unlust enthält Schönheit, Sicherheit und Tageszeit.

use crate::api::{Profile, Taste};
use crate::format::{Class, Edge, NO_LIMIT, Surface, access, feat, flag};
use crate::sun;

/// Alles, was für eine Anfrage feststeht.
#[derive(Clone, Debug)]
pub struct Ctx {
    pub profile: Profile,
    pub taste: Taste,
    pub night: bool,
    /// Neue deutsche E-Scooter-Regeln gelten schon.
    pub scooter_later: bool,
    /// 0 = Schatten egal, 1 = volle Hitze (Sonne hoch am Himmel).
    pub heat: f32,
    /// 0..=1 rund um den Sonnenuntergang.
    pub golden: f32,
    pub sun_az: f32,
    pub sun_alt: f32,
}

/// Kosten in einer Richtung.
#[derive(Clone, Copy, Debug, PartialEq)]
pub struct Cost {
    /// Echte Dauer in Sekunden.
    pub t: f32,
    /// Dauer mit Sicherheitsaufschlag; danach sucht „Direkt“.
    pub safe: f32,
    /// Unlust in Sekunden: `t · (1 − Schönheit)` plus Aufschläge.
    pub pain: f32,
}

impl Ctx {
    pub fn new(profile: Profile, taste: Taste, unix: i64, at: [f64; 2]) -> Ctx {
        let (az, alt) = sun::position(unix, at[0], at[1]);
        let (_, later) = sun::position(unix + 600, at[0], at[1]);
        Ctx {
            profile,
            taste,
            night: alt < -4.0,
            scooter_later: unix >= flag::SCOOTER_CUTOFF,
            // Die Sonnenhöhe ersetzt das Wetter: über 35° steht sie hier nur im Sommerhalbjahr.
            heat: ((alt as f32 - 35.0) / 20.0).clamp(0.0, 1.0),
            golden: if later < alt { (1.0 - (alt as f32 - 3.0).abs() / 8.0).max(0.0) } else { 0.0 },
            sun_az: az as f32,
            sun_alt: alt as f32,
        }
    }

    fn scooter(&self, e: &Edge, a: u16) -> bool {
        a & access::SCOOTER != 0 || self.scooter_later && e.has(flag::SCOOTER_LATER) && a & access::BIKE != 0
    }

    /// Nur schiebend möglich?
    pub fn pushes(&self, e: &Edge, rev: bool) -> bool {
        let a = e.access(rev);
        match self.profile {
            Profile::Foot | Profile::Car => false,
            Profile::Bike => a & access::BIKE == 0,
            Profile::Scooter => !self.scooter(e, a),
        }
    }

    pub fn allowed(&self, e: &Edge, rev: bool) -> bool {
        let a = e.access(rev);
        // Ab `demanding_mountain_hiking` braucht es Trittsicherheit: nie vorschlagen.
        e.sac <= 2
            && match self.profile {
                Profile::Foot => a & access::FOOT != 0,
                Profile::Bike => a & (access::BIKE | access::PUSH) != 0,
                // Wo Fahren verboten ist, darf man den Roller dort schieben, wo man gehen darf.
                Profile::Scooter => a & (access::PUSH | access::FOOT) != 0 || self.scooter(e, a),
                // `CAR_DEST` nur nahe Start oder Ziel; das entscheidet die Suche.
                Profile::Car => a & access::CARS != 0,
            }
    }

    /// Gefährliche Straße für die Art, wie man hier unterwegs ist: Schieben ist Gehen.
    pub fn danger(&self, e: &Edge, push: bool) -> bool {
        self.profile != Profile::Car && e.has(if self.profile == Profile::Foot || push { flag::DANGER_FOOT } else { flag::DANGER_BIKE })
    }

    /// Schatten 0..=1 bei aktuellem Sonnenstand; `bearing` ist die Wegrichtung in Grad.
    pub fn shade(&self, e: &Edge, bearing: f32) -> f32 {
        let tree = e.f[feat::TREE_SHADE] as f32 / 255.0;
        if self.sun_alt <= 0.0 {
            return 1.0;
        }
        // Schattenlänge quer zur Straße, gemessen in Straßenbreiten.
        let ratio = e.f[feat::CANYON] as f32 / 128.0;
        let across = (self.sun_az - bearing).to_radians().sin().abs();
        let house = (ratio * across / self.sun_alt.to_radians().tan()).min(1.0);
        tree.max(house)
    }

    /// Persönliche Schönheit 0..=1.
    pub fn beauty(&self, e: &Edge, bearing: f32) -> f32 {
        let f = |i: usize| e.f[i] as f32 / 255.0;
        let mut s = e.beauty as f32 / 255.0;
        for (i, w) in self.taste.0.iter().enumerate() {
            if *w != 0.0 {
                s += 0.35 * w * f(i);
            }
        }
        // Direkt am Wasser zu gehen ist mehr wert, als das Modell aus Straßenfotos kennt; Lärm nimmt es wieder.
        // Eine Überfahrt zählt nur als hübsch, sonst wäre die Fähre der schönste Spaziergang.
        if e.has(flag::FERRY) {
            return 0.5;
        }
        s += 0.3 * f(feat::SEA).max(0.7 * f(feat::WATER)) * f(feat::QUIET);
        s -= 0.3 * (1.0 - f(feat::QUIET)).powi(2);
        if self.heat > 0.0 {
            s += 0.3 * self.heat * (self.shade(e, bearing) - 0.5);
        }
        s += self.golden * 0.25 * f(feat::VIEW).max(f(feat::SEA));
        if self.night {
            // Landschaft ist kaum zu sehen; Licht und Leben zählen.
            s = 0.35 * s + 0.2 * f(feat::LIVELY) + 0.15 * f(feat::HISTORIC) + if e.has(flag::LIT) { 0.2 } else { 0.0 };
        }
        s.clamp(0.0, 1.0)
    }

    pub fn cost(&self, e: &Edge, rev: bool, bearing: f32) -> Option<Cost> {
        if !self.allowed(e, rev) {
            return None;
        }
        let push = self.pushes(e, rev);
        let t = self.seconds(e, rev, push);
        let car = self.profile == Profile::Car;
        let mut extra = 0.0; // Aufschlag, gilt für alle Routenarten
        if self.danger(e, push) {
            extra += 6.0;
        }
        if e.has(flag::DESTINATION) {
            extra += 1.0;
        }
        if push {
            // Der Roller wird oft weit geschoben, weil Fahren verboten ist: ein fahrbarer Umweg soll dann öfter gewinnen.
            extra += if self.profile == Profile::Scooter { 1.0 } else { 0.3 };
        }
        // Fahrplan und Fahrkarte kennt die App nicht: nur übersetzen, wenn es an Land viel weiter wäre.
        if e.class == Class::Ferry as u8 {
            extra += 3.0;
        }
        if e.has(flag::STEPS) && self.profile != Profile::Foot {
            extra += 3.0;
        }
        if self.night && !e.has(flag::LIT) && !car {
            let remote = e.f[feat::REMOTE];
            let wild = matches!(Class::from_u8(e.class), Class::Path | Class::Track | Class::Bridleway | Class::Steps);
            extra += if wild && remote > 50 || e.sac > 0 { 12.0 } else if remote > 50 { 2.0 } else { 0.6 };
        }
        // Wohnstraßen und Zufahrten sind für Autos kein Schleichweg.
        if car {
            extra += match Class::from_u8(e.class) {
                Class::Residential => 1.0,
                Class::Service => 2.0,
                Class::LivingStreet | Class::Track | Class::Pedestrian => 3.0,
                _ => 0.0,
            };
        }
        // Quadratisch: Ein sehr schöner Weg darf ein Mehrfaches eines mittelmäßigen dauern.
        let mut pain = (1.0 - self.beauty(e, bearing)).powi(2);
        // Ein ausdrücklicher Wunsch („ans Meer“) macht Wege ohne das Gewünschte teurer, nicht nur solche damit schöner.
        let wish = |i: usize| (self.taste.0[i] - 0.5).max(0.0) * 2.0;
        let want = (0..feat::COUNT).map(wish).fold(0.0, f32::max);
        if want > 0.0 {
            let has = (0..feat::COUNT).map(|i| wish(i) * e.f[i] as f32 / 255.0).fold(0.0, f32::max);
            pain += 0.6 * (want - has).max(0.0);
        }
        if e.has(flag::STEPS) && self.profile == Profile::Foot {
            pain += 0.1;
        }
        let mut cost = Cost { t, safe: t * (1.0 + extra), pain: t * (pain + extra) };
        // Schön fahren heißt Landstraße: Autobahn und Schnellstraße lohnen nur, wenn die Zeit drängt.
        if car && matches!(Class::from_u8(e.class), Class::Motorway | Class::Trunk) {
            cost.pain += 0.4 * t;
        }
        Some(cost)
    }

    /// Nur die Dauer; schneller als `cost`, wenn die Schönheit egal ist.
    pub fn time(&self, e: &Edge, rev: bool) -> Option<f32> {
        self.allowed(e, rev).then(|| self.seconds(e, rev, self.pushes(e, rev)))
    }

    fn seconds(&self, e: &Edge, rev: bool, push: bool) -> f32 {
        let m = e.len_dm as f32 / 10.0;
        let (up, down) = if rev { (e.down_dm, e.up_dm) } else { (e.up_dm, e.down_dm) };
        let (up, down) = (up as f32 / 10.0, down as f32 / 10.0);
        let class = Class::from_u8(e.class);
        let s = |v: Surface| e.surface == v as u8;
        let wait = if e.has(if rev { flag::SIGNAL_A } else { flag::SIGNAL_B }) { 10.0 } else { 0.0 };
        if class == Class::Ferry {
            return m / 4.0 + 600.0;
        }
        if self.profile == Profile::Car {
            return drive(e, rev, m) + wait;
        }
        if self.profile == Profile::Foot || push {
            let v = if e.has(flag::STEPS) { 0.75 } else if s(Surface::Sand) { 0.95 } else if s(Surface::Ground) || s(Surface::Gravel) { 1.25 } else { 1.35 };
            let v = if push { v * if e.has(flag::STEPS) { 0.5 } else { 0.85 } } else { v };
            // Naismith/Langmuir: 6 s je Höhenmeter hinauf, steil hinab ebenfalls langsamer.
            let steep = if down > 0.12 * m { 3.0 * (down - 0.12 * m) } else { 0.0 };
            return m / v + 6.0 * up + steep + wait;
        }
        let v = match class {
            Class::Cycleway | Class::Tertiary | Class::Secondary | Class::Primary => 5.0,
            Class::Path | Class::Footway | Class::Bridleway | Class::Track => 3.9,
            Class::Pedestrian | Class::LivingStreet | Class::Corridor => 2.8,
            Class::Service => 4.0,
            _ => 4.6,
        };
        let (rough, climb) = if self.profile == Profile::Bike { (1.0, 7.0) } else { (1.6, 3.0) };
        let slow = if s(Surface::Sand) { 1.0 + 1.2 * rough } else if s(Surface::Ground) || s(Surface::Gravel) { 1.0 + 0.3 * rough } else if s(Surface::Cobble) { 1.0 + 0.3 * rough } else if s(Surface::Compacted) { 1.08 } else { 1.0 };
        m / v * slow + climb * up + wait
    }
}

/// Fahrzeit im Auto: knapp unter dem Limit, je Straßenart so, wie man dort wirklich vorankommt.
fn drive(e: &Edge, rev: bool, m: f32) -> f32 {
    let limit = match e.speed[rev as usize] {
        0 => 30.0,
        NO_LIMIT => 130.0,
        v => v as f32,
    };
    let cap = match Class::from_u8(e.class) {
        Class::Motorway if e.has(flag::MOTORWAY_LINK) => 70.0,
        Class::Motorway => 130.0,
        Class::Trunk => 110.0,
        Class::Primary => 90.0,
        Class::Secondary => 80.0,
        Class::Tertiary => 70.0,
        Class::Unclassified => 60.0,
        Class::Residential => 35.0,
        Class::Service => 15.0,
        Class::Track => 20.0,
        Class::LivingStreet | Class::Pedestrian => 7.0,
        _ => 30.0,
    };
    let v = (limit * 0.9f32).min(cap);
    let v = match e.surface {
        s if s == Surface::Paved as u8 => v,
        s if s == Surface::Cobble as u8 => v * 0.8,
        s if s == Surface::Compacted as u8 => v.min(40.0),
        _ => v.min(25.0),
    };
    m * 3.6 / v.max(5.0)
}

/// Richtung von a nach b in Grad.
pub fn bearing(a: crate::format::Node, b: crate::format::Node) -> f32 {
    let k = (a.lat as f64 * 1e-7).to_radians().cos();
    let (dy, dx) = ((b.lat - a.lat) as f64, (b.lon as f64 - a.lon as f64) * k);
    dx.atan2(dy).to_degrees().rem_euclid(360.0) as f32
}

/// Entfernung in Metern (ebene Näherung, für Regionen genau genug).
pub fn dist(a: [f64; 2], b: [f64; 2]) -> f64 {
    let k = ((a[0] + b[0]) / 2.0).to_radians().cos();
    let (dy, dx) = ((a[0] - b[0]) * 111_195.0, (a[1] - b[1]) * 111_195.0 * k);
    dy.hypot(dx)
}
