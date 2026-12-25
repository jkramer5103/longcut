//! Führung entlang einer Route: Zustandsmaschine ohne Uhr und I/O. Alles Veränderliche steht in
//! `NavState`; `Nav::new(route, profile, Some(state))` macht nach einem Prozess-Ende genau dort weiter.
//!
//! Die App ruft `update` mit jedem GPS-Fix auf. Bleiben Fixe aus, soll sie alle paar Sekunden einen
//! Fix mit aktueller Zeit und `at` = NaN schicken; daraus entsteht `WeakGps`.

use crate::api::{Fix, LatLon, NavEvent, NavState, NavView, Profile, Route, Turn};

/// Vorgaben je Fortbewegung, Zeiten in Sekunden.
struct Rule {
    /// Schneller bewegt sich niemand: entlarvt GPS-Sprünge.
    max_speed: f64,
    /// Abstand (m) und Dauer, ab denen die Route als verlassen gilt.
    off_m: f64,
    off_s: f64,
    /// Zeit bis zum Abbiegen für Vorankündigung und „jetzt“, Mindestabstand dazwischen.
    early: f64,
    now: f64,
    gap: f64,
    arrive_m: f64,
    /// Vorlauf für schöne Punkte.
    poi: f64,
    /// So schnell kann die Route höchstens geplant sein (m/s).
    top: f64,
    /// So schnell kommt man wirklich voran: Weiteres zählt nicht als zurückgelegt.
    real: f64,
    /// Vorankündigungen nach Metern, wo die Zufahrt schnell ist.
    far: &'static [f64],
    /// Ohne GPS mit dem letzten Tempo weiterschätzen (Tunnel).
    coasts: bool,
}
const FOOT: Rule = Rule { max_speed: 8.0, off_m: 30.0, off_s: 8.0, early: 45.0, now: 13.0, gap: 10.0, arrive_m: 18.0, poi: 25.0, top: 12.0, real: 4.0, far: &[], coasts: false };
const WHEELS: Rule = Rule { max_speed: 20.0, off_m: 35.0, off_s: 5.0, early: 28.0, now: 8.0, gap: 7.0, arrive_m: 22.0, poi: 14.0, top: 12.0, real: 15.0, far: &[], coasts: false };
const CAR: Rule = Rule { max_speed: 60.0, off_m: 50.0, off_s: 4.0, early: 30.0, now: 7.0, gap: 6.0, arrive_m: 30.0, poi: 10.0, top: 45.0, real: 60.0, far: &[2000.0, 1000.0, 400.0], coasts: true };
/// Ab diesem geplanten Tempo der Zufahrt (80 km/h) wird nach Metern angekündigt.
const FAST: f64 = 22.0;
/// Weiter wird ohne GPS nicht geschätzt, und nur, wenn man vorher zügig fuhr.
const COAST_MS: i64 = 120_000;
const COAST_SPEED: f64 = 8.0;
/// `NavState::said_stage` für „jetzt“; darunter liegen die Vorankündigungen.
const NOW: u8 = 4;

/// Ohne brauchbaren Fix gilt das GPS nach dieser Zeit als schwach.
const WEAK_MS: i64 = 10_000;
/// Fixe schlechter als das (m) helfen nicht.
const MAX_ACC: f64 = 60.0;
/// Abstand zwischen zwei Hinweisen auf schöne Punkte, Sekunden nach Plan.
const POI_EVERY: f64 = 150.0;
const POI_RANK: u8 = 100;
/// Glättung des Fortschritts, Sekunden.
const SMOOTH: f64 = 2.0;
/// Darunter (m/s, geglättet) steht der Nutzer.
const STILL: f64 = 0.4;
/// Gewicht der Laufrichtung bei der Ortung.
const COURSE: f64 = 2.5;

pub struct Nav {
    route: Route,
    rule: &'static Rule,
    /// Meter ab Start je Linienpunkt.
    cum: Vec<f64>,
    /// (Meter, Planzeit) an den Abschnittsgrenzen.
    plan: Vec<(f64, f64)>,
    /// Meter ab Start je Schritt.
    steps: Vec<f64>,
    /// Vorab geplante Hinweise: (Planzeit der Ansage, Meter des Punkts, Index in `route.pois`).
    pois: Vec<(f64, f64, u32)>,
    state: NavState,
    last: Option<NavView>,
    /// Geschätzter Fortschritt, solange das GPS fehlt.
    coast: Option<f64>,
}

/// Lotpunkt auf der Route.
#[derive(Clone, Copy)]
struct Foot {
    m: f64,
    d: f64,
}

impl Nav {
    pub fn new(route: Route, profile: Profile, state: Option<NavState>) -> Nav {
        let rule = match profile {
            Profile::Foot => &FOOT,
            Profile::Bike | Profile::Scooter => &WHEELS,
            // Jede weitere Art fährt selbst.
            #[allow(unreachable_patterns)]
            _ => &CAR,
        };
        Nav::with(route, rule, state)
    }

    /// Für das Auto, solange `Profile` es nicht kennt.
    pub fn car(route: Route, state: Option<NavState>) -> Nav {
        Nav::with(route, &CAR, state)
    }

    fn with(route: Route, rule: &'static Rule, state: Option<NavState>) -> Nav {
        let mut cum = Vec::with_capacity(route.line.len());
        let mut m = 0.0;
        for (i, p) in route.line.iter().enumerate() {
            if i > 0 {
                m += dist(route.line[i - 1], *p);
            }
            cum.push(m);
        }
        let at = |i: u32| cum.get(i as usize).copied().unwrap_or(m);
        let mut plan = vec![];
        let mut t = 0.0;
        for s in &route.segs {
            plan.push((at(s.i), t));
            t += (s.dur_s as f64).max(0.0);
        }
        if t <= 0.0 {
            // Ohne Abschnitte: gleichmäßig nach Gesamtzeit.
            plan = vec![(0.0, 0.0)];
            t = if route.dur_s > 0.0 { route.dur_s } else { m / 1.3 };
        }
        plan.push((m, t));
        let steps: Vec<f64> = route.steps.iter().map(|s| at(s.i)).collect();
        let mut nav = Nav { rule, cum, plan, steps, pois: vec![], state: state.unwrap_or_default(), last: None, coast: None, route };
        nav.pois = nav.plan_pois();
        if nav.state.pace <= 0.0 || !nav.state.pace.is_finite() {
            nav.state.pace = 1.0;
        }
        nav.state.m = if nav.state.m.is_finite() { nav.state.m.clamp(0.0, m) } else { 0.0 };
        if nav.state.started != 0 {
            nav.last = Some(nav.show(nav.state.last_at, vec![]));
        }
        nav
    }

    /// Letzter Stand ohne Ereignisse; `None` vor dem ersten Fix.
    pub fn view(&self) -> Option<NavView> {
        self.last.clone()
    }

    pub fn update(&mut self, fix: Fix) -> NavView {
        let mut events = vec![];
        let at = self.step_state(fix, &mut events);
        let shown = at.or(self.last.as_ref().map(|v| v.at)).or(self.state.last_at);
        let view = self.show(shown, events);
        self.last = Some(NavView { events: vec![], ..view.clone() });
        view
    }

    fn len(&self) -> f64 {
        self.cum.last().copied().unwrap_or(0.0)
    }

    fn is_off(&self) -> bool {
        self.state.off_since.is_some_and(|t| self.state.last_t.saturating_sub(t) as f64 >= self.rule.off_s * 1000.0)
    }

    /// Verarbeitet einen Fix; liefert die gemessene Position, wenn sie brauchbar war.
    fn step_state(&mut self, fix: Fix, events: &mut Vec<NavEvent>) -> Option<LatLon> {
        let len = self.len();
        let s = &mut self.state;
        if s.started == 0 {
            s.started = fix.t.max(1);
            s.last_t = fix.t;
            s.mark_t = fix.t;
        } else if fix.t < s.last_t.saturating_sub(WEAK_MS) {
            // Die Uhr wurde zurückgestellt: neu verankern statt alles Weitere zu verwerfen.
            (s.last_t, s.mark_t) = (fix.t, fix.t);
            s.off_since = s.off_since.map(|_| fix.t);
        } else if fix.t <= s.last_t && s.last_at.is_some() {
            return None;
        }
        let dt = fix.t.saturating_sub(s.last_t) as f64 / 1000.0;
        // 0 oder NaN heißt auf manchen Geräten „unbekannt“.
        let acc = if fix.acc > 0.0 { fix.acc.max(3.0) } else { 20.0 };
        let valid = fix.at[0].abs() <= 90.0 && fix.at[1].abs() <= 180.0 && acc <= MAX_ACC && self.route.line.len() > 1;
        let speed = fix.speed.filter(|v| (0.0..60.0).contains(v));
        let hop = acc.max(15.0);
        let moved = s.last_at.map(|a| dist(a, fix.at));
        let reach = self.rule.max_speed.max(speed.unwrap_or(0.0) * 1.5) * dt + 3.0 * acc + hop;
        let jump = dt * 1000.0 < WEAK_MS as f64 && moved.is_some_and(|d| d > reach);
        if !valid || jump {
            let gone = fix.t.saturating_sub(s.last_t);
            if gone > WEAK_MS && !s.weak {
                s.weak = true;
                events.push(NavEvent::WeakGps);
            }
            let v = s.speed.filter(|v| *v > COAST_SPEED);
            if let Some(v) = v.filter(|_| self.rule.coasts && !s.arrived && gone <= COAST_MS)
                && !self.is_off()
            {
                let m = (self.state.m + v * gone as f64 / 1000.0).min(len);
                self.coast = Some(m);
                // Nur ansagen, nie ankommen oder Zustand vorrücken: geschätzt ist nicht gemessen.
                self.announce(m, 20.0, Some(v), events);
            }
            return None;
        }
        s.weak = false;
        self.coast = None;
        if s.arrived {
            s.last_t = fix.t;
            return Some(fix.at);
        }

        // Der Ort wandert im Stehen, das gemessene Tempo nicht.
        if let Some(v) = speed {
            let old = s.speed.unwrap_or(v);
            s.speed = Some(old + (v - old) * (1.0 - (-dt / 10.0).exp()));
        }
        let still = s.speed.is_some_and(|v| v < STILL);

        // Bewegungsrichtung: GPS-Kurs in Fahrt, sonst der Weg seit der letzten Marke.
        let heading = match (fix.bearing, speed) {
            (Some(b), Some(v)) if v > 1.0 && b.is_finite() => Some(b),
            _ => self.state.last_at.filter(|a| dist(*a, fix.at) >= 10.0).map(|a| bearing(a, fix.at)),
        };
        let was_off = self.is_off();
        let limit = {
            // Vor dem Losgehen (Haus, Innenhof) ist mehr Abstand normal.
            let base = if self.state.said_stage == 0 { 150.0 } else { self.rule.off_m };
            f64::max(base, 2.2 * acc)
        };
        // Koppelnavigation: gemessenes Tempo in Routenrichtung, falls bekannt.
        let forward = match (speed, heading) {
            (Some(v), Some(h)) if v > 0.7 && !was_off => v.min(self.rule.max_speed) * turn(h, self.bearing_at(self.state.m)).to_radians().cos().max(0.0) * dt.min(10.0),
            _ => 0.0,
        };
        let (foot, jumped) = self.locate(fix.at, acc, dt, fix.t, heading, limit, was_off);

        let s = &mut self.state;
        s.last_t = fix.t;
        let near = foot.d <= if was_off { limit * 0.6 } else { limit };
        if near {
            if jumped {
                s.m = foot.m;
                s.peak_m = foot.m;
            } else {
                // Glättet das Zittern (träger bei schlechtem GPS); nach Lücken zählt der neue Punkt voll.
                let k = if s.last_at.is_none() { 1.0 } else { (1.0 - (-dt / SMOOTH).exp()) * if still { 0.1 } else { 1.0 } };
                let guess = (s.m + forward).min(len);
                s.m = guess + (foot.m - guess) * k;
                s.peak_m = s.peak_m.max(s.m);
            }
            s.off_since = None;
            if was_off {
                events.push(NavEvent::BackOnRoute);
            }
        } else if still && !was_off {
            s.off_since = None;
        } else if s.off_since.is_none() || (dt * 1000.0 > WEAK_MS as f64 && !was_off) {
            s.off_since = Some(fix.t);
        } else if !was_off {
            // Parallel zur Route ist es eher GPS-Versatz als ein falscher Weg: die Frist läuft langsamer.
            let parallel = foot.d < 1.5 * limit && heading.is_some_and(|h| turn(h, self.bearing_at(foot.m)).abs() < 35.0);
            if parallel {
                self.state.off_since = self.state.off_since.map(|o| o.saturating_add((dt * 650.0) as i64));
            }
            if self.is_off() {
                events.push(NavEvent::OffRoute);
            }
        }

        if !still {
            self.measure(fix, hop, near && !jumped);
        }
        if !near {
            return Some(fix.at);
        }
        // Wer kurz davor stehen bleibt, ist da: Eingänge liegen selten genau am Routenende.
        if len - self.state.m <= self.rule.arrive_m + if still { acc.min(15.0) } else { 0.0 } {
            self.state.arrived = true;
            events.push(NavEvent::Arrived);
        } else {
            self.announce(self.done_m(), acc, speed, events);
        }
        Some(fix.at)
    }

    /// Sucht den Ort auf der Route. Normal nur in einem Fenster um den bisherigen Fortschritt, damit
    /// Schleifen, Serpentinen und Rückwege nicht verwechselt werden; `true` = bewusster Sprung.
    #[allow(clippy::too_many_arguments)]
    fn locate(&self, at: LatLon, acc: f64, dt: f64, t: i64, heading: Option<f64>, limit: f64, off: bool) -> (Foot, bool) {
        let s = &self.state;
        let v = self.speed_at(s.m) * s.pace;
        // Kurz neben der Route (Abkürzung an der Ecke) läuft der Fortschritt weiter.
        let since = s.off_since.filter(|_| !off).map_or(dt, |o| t.saturating_sub(o) as f64 / 1000.0).max(dt).min(3600.0);
        let ahead = s.m + v * dt.min(3600.0);
        let wide = 8.0 + acc + v * since;
        let (lo, hi) = (s.m - 20.0 - acc - v * 1.5 * since, s.m + 30.0 + acc + v * 2.0 * since);
        let cost = |f: &Foot| {
            let gap = f.m - ahead;
            // Der Kurs verrät an Ecken als Erstes, dass schon der nächste Abschnitt gilt.
            let course = heading.map_or(0.0, |h| COURSE * (1.0 - turn(h, self.bearing_at(f.m)).to_radians().cos()));
            course + (f.d / (4.0 + acc / 1.5)).powi(2) + (gap * if gap < 0.0 { 1.3 } else { 1.0 } / wide).powi(2)
        };
        let here = self
            .feet(at, lo, hi)
            .min_by(|a, b| cost(a).total_cmp(&cost(b)))
            .unwrap_or(Foot { m: s.m, d: f64::MAX });

        let along = |f: &Foot| heading.is_some_and(|h| turn(h, self.bearing_at(f.m)).abs() < 60.0);
        let against = heading.is_some_and(|h| turn(h, self.bearing_at(here.m)).abs() > 120.0);
        // Wer deutlich zurückgeht und dabei schon auf dem Rückweg oder der nächsten Kehre ist, hat
        // vor dem Wendepunkt umgedreht. Je weiter zurück, desto weiter darf der Sprung sein.
        let back = s.peak_m - here.m;
        if against && back > (1.5 * acc).max(20.0) && here.d <= limit {
            let reach = if back < 100.0 { (4.0 * back + 60.0).min(200.0) } else { 4.0 * back + 60.0 };
            let next = self
                .feet(at, s.peak_m, s.peak_m + reach)
                .filter(|f| f.d <= here.d + 3.0 && along(f))
                .min_by(|a, b| a.m.total_cmp(&b.m));
            if let Some(f) = next {
                return (f, true);
            }
        }
        if here.d <= if off { limit * 0.6 } else { limit } {
            return (here, false);
        }
        // Neben der Route: ein naher Abschnitt voraus zählt nur in Laufrichtung (Rundwege rückwärts
        // enden sonst sofort) und nicht beim ersten Ausreißer. Nach dem Verlassen gilt die ganze Route.
        if !off && since < 0.5 * self.rule.off_s {
            return (here, false);
        }
        let score = |f: &Foot| {
            let gap = f.m - s.m - v * since;
            (f.d / (4.0 + acc / 1.5)).powi(2) + if gap < 0.0 { -3.0 * gap } else { gap } / 40.0
        };
        let (lo, hi) = if off { (0.0, self.len()) } else { (s.m, s.m + 300.0) };
        self.feet(at, lo, hi)
            .filter(|f| f.d <= limit * 0.6 && (along(f) || (off && (f.m - s.m).abs() < 150.0)))
            .min_by(|a, b| score(a).total_cmp(&score(b)))
            .map_or((here, false), |f| (f, true))
    }

    /// Lotpunkte aller Linienstücke zwischen `lo` und `hi` Metern.
    fn feet(&self, at: LatLon, lo: f64, hi: f64) -> impl Iterator<Item = Foot> + '_ {
        let (lo, hi) = (lo.max(0.0), hi.min(self.len()));
        let first = self.cum.partition_point(|c| *c <= lo).max(1);
        let k = at[0].to_radians().cos();
        let flat = move |p: LatLon| ((p[1] - at[1]) * k * DEG, (p[0] - at[0]) * DEG);
        (first..self.cum.len()).take_while(move |i| self.cum[i - 1] <= hi).map(move |i| {
            let (a, b) = (flat(self.route.line[i - 1]), flat(self.route.line[i]));
            let (dx, dy, len) = (b.0 - a.0, b.1 - a.1, self.cum[i] - self.cum[i - 1]);
            let sq = dx * dx + dy * dy;
            let f = if sq > 0.0 { -(a.0 * dx + a.1 * dy) / sq } else { 0.0 };
            let m = (self.cum[i - 1] + f.clamp(0.0, 1.0) * len).clamp(lo, hi);
            let f = if len > 0.0 { (m - self.cum[i - 1]) / len } else { 0.0 };
            Foot { m, d: (a.0 + f * dx).hypot(a.1 + f * dy) }
        })
    }

    /// Zurückgelegte Strecke und Tempo, in Schritten von mindestens `hop` Metern, damit Zittern nicht zählt.
    fn measure(&mut self, fix: Fix, hop: f64, steady: bool) {
        let m = self.state.m;
        let moved = self.state.last_at.map(|a| dist(a, fix.at));
        if moved.is_some_and(|d| d < hop) && steady {
            return;
        }
        if let Some(d) = moved.filter(|d| *d >= hop) {
            let way = m - self.state.mark_m;
            let add = if steady { way.abs().max(d.min(way.abs() * 1.5)) } else { d };
            // Ein GPS-Sprung ist weiter, als man seit der Marke gekommen sein kann: Marke halten.
            let fastest = self.state.speed.map_or(self.rule.real, |v| (2.0 * v).clamp(2.0, self.rule.real));
            if add > fastest * fix.t.saturating_sub(self.state.mark_t) as f64 / 1000.0 + 15.0 {
                return;
            }
            self.state.walked_m += add;
            let took = fix.t.saturating_sub(self.state.mark_t) as f64 / 1000.0;
            let ratio = (self.time_at(m) - self.time_at(self.state.mark_m)) / took;
            // Pausen und Umwege sind kein Tempo.
            if steady && (0.25..4.0).contains(&ratio) {
                let p = &mut self.state.pace;
                *p = (*p + (took / 240.0).min(0.3) * (ratio - *p)).clamp(0.3, 3.0);
            }
        } else if moved.is_some() {
            return;
        }
        let s = &mut self.state;
        (s.last_at, s.mark_t, s.mark_m) = (Some(fix.at), fix.t, m);
    }

    /// Fortschritt für Schritte: kurzes Zurückspringen des GPS holt Erledigtes nicht wieder hervor.
    fn done_m(&self) -> f64 {
        self.state.m.max(self.state.peak_m.min(self.state.m + 25.0))
    }
    fn next_step(&self) -> usize {
        self.step_after(self.done_m())
    }
    fn step_after(&self, m: f64) -> usize {
        self.steps.iter().position(|p| *p > m).unwrap_or(self.steps.len().saturating_sub(1))
    }

    /// Höchstens eine Ansage je Fix; Abbiegen geht vor.
    fn announce(&mut self, m: f64, acc: f64, speed: Option<f64>, events: &mut Vec<NavEvent>) {
        let r = self.rule;
        let s = &self.state;
        if s.said_stage == 0 && self.route.steps.first().is_some_and(|s| s.turn == Turn::Depart) {
            self.state.said_stage = NOW;
            events.push(NavEvent::Turn { step: 0, stage: 2, dist_m: 0.0 });
            return;
        }
        let mut k = self.step_after(m);
        // Wirklich weit zurückgegangen: Schritte dürfen wieder angesagt werden, sonst nicht.
        let done = s.said_step as usize + (s.said_stage >= NOW) as usize;
        if done > k && s.peak_m - s.m > f64::max(70.0, 6.0 * acc) {
            (self.state.said_step, self.state.said_stage) = (k.saturating_sub(1) as u32, NOW);
        } else if done > k {
            k = done;
        } else if done < k && m - self.steps[k - 1] < 12.0 + 0.5 * acc {
            // Vom Zittern übersprungen: knapp danach ist besser als gar nicht.
            k -= 1;
        }
        let Some(&pos) = self.steps.get(k) else { return };
        let s = &self.state;
        let said = if s.said_step as usize == k { s.said_stage } else { 0 };
        let dist_m = (pos - m).max(0.0);
        // Ungenaues GPS: lieber etwas früher.
        let left = (dist_m - 0.3 * acc).max(0.0);
        let planned = (self.time_at(pos) - self.time_at(pos - left)) / s.pace;
        let secs = speed.filter(|v| *v > 0.5).map_or(planned, |v| planned.min(left / v));
        let since = if k > 0 { (self.time_at(m) - self.time_at(self.steps[k - 1])) / s.pace } else { f64::MAX };
        let last = self.route.steps[k].turn == Turn::Arrive;
        // Auf der Schnellstraße nach Metern (2 km, 1 km, 400 m), sonst einmal nach Zeit.
        let far = (!r.far.is_empty() && self.speed_at((pos - 200.0).max(0.0)) >= FAST)
            .then(|| r.far.iter().rposition(|d| dist_m <= *d))
            .flatten();
        let stage = if secs <= r.now && !last {
            NOW
        } else if let Some(i) = far {
            // Nur nahe an der Stufe: „in 1 km“ soll nicht gleich nach „in 2 km“ bei 1,1 km kommen.
            if dist_m >= 0.6 * r.far[i] && since >= 3.0 { i as u8 + 1 } else { 0 }
        } else if secs <= r.early && secs > r.now + r.gap && since >= 3.0 {
            1
        } else {
            0
        };
        if stage > said {
            (self.state.said_step, self.state.said_stage) = (k as u32, stage);
            events.push(NavEvent::Turn { step: k as u32, stage: if stage == NOW { 2 } else { 1 }, dist_m });
            return;
        }
        let now = self.time_at(m);
        while let Some(&(t, at, idx)) = self.pois.get(self.state.said_poi as usize) {
            if m >= at {
                self.state.said_poi += 1; // vorbei
            } else {
                if now >= t {
                    self.state.said_poi += 1;
                    events.push(NavEvent::Poi { idx, dist_m: at - m });
                }
                break;
            }
        }
    }

    /// Wählt die bedeutendsten Punkte mit Abstand zueinander und legt die Ansage so, dass sie nicht
    /// mit einer Abbiegeansage zusammenfällt.
    fn plan_pois(&self) -> Vec<(f64, f64, u32)> {
        let r = self.rule;
        let scale = if self.route.len_m > 0.0 { self.len() / self.route.len_m } else { 1.0 };
        let handy = ["bench", "toilets", "drinking_water", "cafe"];
        let mut all: Vec<_> = self.route.pois.iter().enumerate()
            .filter(|(_, p)| p.rank >= POI_RANK && p.m.is_finite() && !handy.contains(&p.kind.as_str()))
            .collect();
        all.sort_by_key(|(i, p)| (std::cmp::Reverse(p.rank), *i));
        let busy: Vec<(f64, f64)> = self.steps.iter().map(|p| self.time_at(*p))
            .flat_map(|t| [(t - r.now - 7.0, t + 3.0), (t - r.early - 6.0, t - r.early + 6.0)])
            .collect();
        let mut out: Vec<(f64, f64, u32)> = vec![];
        for (i, p) in all {
            let m = (p.m * scale).clamp(0.0, self.len());
            let t = self.time_at(m);
            let slot = [1.0, 0.8, 1.2, 0.6, 1.5, 1.8]
                .map(|f| t - f * r.poi)
                .into_iter()
                .find(|t| *t > 5.0 && !busy.iter().any(|b| (b.0..b.1).contains(t)));
            if let Some(t) = slot.filter(|t| out.iter().all(|o| (o.0 - t).abs() >= POI_EVERY)) {
                out.push((t, m, i as u32));
            }
        }
        out.sort_by(|a, b| a.0.total_cmp(&b.0));
        out
    }

    /// Planzeit bis Meter `m`.
    fn time_at(&self, m: f64) -> f64 {
        let i = self.plan.partition_point(|p| p.0 <= m).clamp(1, self.plan.len() - 1);
        let (a, b) = (self.plan[i - 1], self.plan[i]);
        if b.0 > a.0 { a.1 + (b.1 - a.1) * ((m - a.0) / (b.0 - a.0)).clamp(0.0, 1.0) } else { b.1 }
    }
    /// Geplantes Tempo in m/s rund um `m`, gemittelt, damit Treppen nicht alles bremsen.
    fn speed_at(&self, m: f64) -> f64 {
        let (a, b) = ((m - 50.0).max(0.0), (m + 50.0).min(self.len()));
        let t = self.time_at(b) - self.time_at(a);
        if t > 0.0 { ((b - a) / t).clamp(0.5, self.rule.top) } else { 1.3 }
    }

    fn point_at(&self, m: f64) -> LatLon {
        let i = self.cum.partition_point(|c| *c <= m).clamp(1, self.cum.len().max(2) - 1);
        let line = &self.route.line;
        let (Some(a), Some(b)) = (line.get(i - 1), line.get(i)) else { return line.first().copied().unwrap_or_default() };
        let len = self.cum[i] - self.cum[i - 1];
        let f = if len > 0.0 { ((m - self.cum[i - 1]) / len).clamp(0.0, 1.0) } else { 0.0 };
        [a[0] + (b[0] - a[0]) * f, a[1] + (b[1] - a[1]) * f]
    }
    /// Richtung der Route über die nächsten 12 m, am Ende über die letzten.
    fn bearing_at(&self, m: f64) -> f64 {
        let a = m.min(self.len() - 3.0).max(0.0);
        bearing(self.point_at(a), self.point_at(a + 12.0))
    }

    fn show(&self, at: Option<LatLon>, events: Vec<NavEvent>) -> NavView {
        let s = &self.state;
        let m = self.coast.unwrap_or(s.m);
        let on = self.point_at(m);
        let off_route = self.is_off();
        let step = self.coast.map_or_else(|| self.next_step(), |m| self.step_after(m));
        let left_m = if s.arrived { 0.0 } else { self.len() - m };
        NavView {
            at: at.filter(|_| off_route).unwrap_or(on),
            bearing: self.bearing_at(m),
            off_route,
            off_m: at.map_or(0.0, |a| self.feet(a, s.m - 50.0, s.m + 50.0).map(|f| f.d).fold(f64::MAX, f64::min)).min(1e7),
            step: step as u32,
            step_dist_m: (self.steps.get(step).copied().unwrap_or(0.0) - m).max(0.0),
            left_m,
            left_s: if s.arrived { 0.0 } else { (self.time_at(self.len()) - self.time_at(m)) / s.pace },
            events,
            state: s.clone(),
        }
    }
}

const DEG: f64 = 111_195.0;
/// Meter, ebene Näherung; Linienpunkte und Fixe liegen nah beieinander.
fn dist(a: LatLon, b: LatLon) -> f64 {
    let k = ((a[0] + b[0]) / 2.0).to_radians().cos();
    ((a[1] - b[1]) * k * DEG).hypot((a[0] - b[0]) * DEG)
}
/// Grad ab Nord im Uhrzeigersinn, 0..360.
fn bearing(a: LatLon, b: LatLon) -> f64 {
    let k = a[0].to_radians().cos();
    ((b[1] - a[1]) * k).atan2(b[0] - a[0]).to_degrees().rem_euclid(360.0)
}
fn turn(from: f64, to: f64) -> f64 {
    (to - from + 540.0).rem_euclid(360.0) - 180.0
}
