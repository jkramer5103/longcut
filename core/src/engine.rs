//! Ein Eingang für alles: `call("{"m":…,"p":…}")`. Hält die geladenen Regionen und die laufende Führung.

use crate::api::{Err, LatLon, NavState, Profile, RoundReq, Route, RouteReq, Routes, SearchReq};
use crate::format::Graph;
use crate::nav::Nav;
use crate::route::Region;
use crate::search::Search;
use crate::sun;
use serde::{Deserialize, Serialize, de::DeserializeOwned};
use serde_json::{Value, json};
use std::path::PathBuf;
use std::sync::{Arc, Mutex, RwLock};
use std::time::Instant;

struct Loaded {
    region: Region,
    search: Option<Search>,
}

pub struct Engine {
    root: PathBuf,
    max_nodes: usize,
    regions: RwLock<Vec<Arc<Loaded>>>,
    nav: Mutex<Option<Nav>>,
}

#[derive(Deserialize)]
struct Call {
    m: String,
    #[serde(default)]
    p: Value,
}

#[derive(Deserialize)]
struct At {
    at: LatLon,
    #[serde(default)]
    time: i64,
}

#[derive(Deserialize)]
struct NavStart {
    route: Route,
    profile: Profile,
    state: Option<NavState>,
}

fn arg<T: DeserializeOwned>(v: Value) -> Result<T, Err> {
    serde_json::from_value(v).map_err(|_| Err::BadRequest)
}
fn ok(v: impl Serialize) -> Result<Value, Err> {
    serde_json::to_value(v).map_err(|_| Err::Internal)
}
/// NaN und unsinnige Koordinaten gar nicht erst in die Suche lassen.
fn valid(p: LatLon) -> Result<(), Err> {
    if p[0].abs() <= 85.0 && p[1].abs() <= 180.0 { Ok(()) } else { Err(Err::BadRequest) }
}

impl Engine {
    /// `root` enthält je Region einen Ordner mit `graph.bin` und `search.bin`.
    pub fn open(root: PathBuf, max_nodes: usize) -> Engine {
        let e = Engine { root, max_nodes, regions: RwLock::default(), nav: Mutex::default() };
        e.reload();
        e
    }

    /// Beschädigte oder halb geladene Regionen werden übergangen, der Rest bleibt nutzbar.
    fn reload(&self) {
        let mut v: Vec<_> = std::fs::read_dir(&self.root)
            .into_iter()
            .flatten()
            .flatten()
            .filter_map(|d| {
                let g = Graph::open(&d.path().join("graph.bin")).ok()?;
                let search = Search::open(&d.path().join("search.bin")).ok();
                Some(Arc::new(Loaded { region: Region::new(g, self.max_nodes), search }))
            })
            .collect();
        v.sort_by(|a, b| a.region.g.meta.id.cmp(&b.region.g.meta.id));
        *self.regions.write().unwrap_or_else(|e| e.into_inner()) = v;
    }

    fn all(&self) -> Vec<Arc<Loaded>> {
        self.regions.read().unwrap_or_else(|e| e.into_inner()).clone()
    }

    pub fn call(&self, req: &[u8]) -> Vec<u8> {
        // Ein Programmfehler darf weder App noch Server mitreißen.
        let r = std::panic::catch_unwind(std::panic::AssertUnwindSafe(|| self.run(req))).unwrap_or(Err(Err::Internal));
        let v = match r {
            Ok(v) => json!({ "ok": v }),
            Err(e) => json!({ "err": e }),
        };
        serde_json::to_vec(&v).unwrap_or_else(|_| br#"{"err":"internal"}"#.to_vec())
    }

    fn run(&self, req: &[u8]) -> Result<Value, Err> {
        let c: Call = serde_json::from_slice(req).map_err(|_| Err::BadRequest)?;
        let mut nav = || self.nav.lock().unwrap_or_else(|e| e.into_inner());
        match c.m.as_str() {
            "reload" => {
                self.reload();
                ok(self.all().iter().map(|r| &r.region.g.meta).collect::<Vec<_>>())
            }
            "regions" => ok(self.all().iter().map(|r| &r.region.g.meta).collect::<Vec<_>>()),
            "route" => {
                let r: RouteReq = arg(c.p)?;
                valid(r.from)?;
                valid(r.to)?;
                self.timed(|x| x.route(&r))
            }
            "round" => {
                let r: RoundReq = arg(c.p)?;
                valid(r.from)?;
                self.timed(|x| x.round(&r))
            }
            "search" => {
                let r: SearchReq = arg(c.p)?;
                let mut hits: Vec<_> = self.all().iter().filter_map(|l| l.search.as_ref()).flat_map(|s| s.find(&r)).collect();
                if r.near.is_some() && self.all().len() > 1 {
                    // Mehrere Regionen: die eigene zuerst (stabil, Rangfolge darin bleibt).
                    hits.sort_by_key(|h| h.dist_m.is_some_and(|d| d > 100_000.0));
                }
                hits.truncate(r.limit.clamp(1, 50) as usize);
                ok(hits)
            }
            "reverse" => {
                let a: At = arg(c.p)?;
                valid(a.at)?;
                ok(self.all().iter().filter(|l| l.region.contains(a.at)).find_map(|l| l.search.as_ref()?.reverse(a.at)))
            }
            "sun" => {
                let a: At = arg(c.p)?;
                valid(a.at)?;
                let (az, alt) = sun::position(a.time, a.at[0], a.at[1]);
                ok(json!({ "az": az, "alt": alt, "sunset": sun::next_sunset(a.time, a.at[0], a.at[1]) }))
            }
            "nav_start" => {
                let s: NavStart = arg(c.p)?;
                if s.route.line.len() < 2 {
                    return Err(Err::BadRequest);
                }
                let n = Nav::new(s.route, s.profile, s.state);
                let view = n.view();
                *nav() = Some(n);
                ok(view)
            }
            "nav_fix" => {
                let fix = arg(c.p)?;
                ok(nav().as_mut().ok_or(Err::BadRequest)?.update(fix))
            }
            "nav_stop" => {
                *nav() = None;
                Ok(Value::Null)
            }
            _ => Err(Err::BadRequest),
        }
    }

    /// Fragt die Regionen der Reihe nach; der aussagekräftigste Fehler gewinnt.
    fn timed(&self, f: impl Fn(&Region) -> Result<Routes, Err>) -> Result<Value, Err> {
        let start = Instant::now();
        let mut err = Err::OutsideRegion;
        for l in self.all() {
            match f(&l.region) {
                Ok(mut r) => {
                    r.ms = start.elapsed().as_secs_f64() * 1000.0;
                    return ok(r);
                }
                Err(Err::OutsideRegion) => {}
                Err(e) => err = e,
            }
        }
        Err(err)
    }
}
