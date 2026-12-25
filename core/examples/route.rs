//! Rechnet Routen auf einer gepackten Region: `route <graph.bin>`, je Zeile stdin eine `RouteReq` als JSON.
//! Antwort je Zeile wie `Engine::call`: `{"ok":…}` oder `{"err":…}`.

use std::{error::Error, io, path::Path, time::Instant};
use longcut_core::{api::RouteReq, format::Graph, route::Region};

fn main() -> Result<(), Box<dyn Error>> {
    let file = std::env::args().nth(1).ok_or("Aufruf: route <graph.bin> < anfragen.jsonl")?;
    let region = Region::new(Graph::open(Path::new(&file))?, usize::MAX);
    for line in io::stdin().lines() {
        let req: RouteReq = serde_json::from_str(&line?)?;
        let t = Instant::now();
        let out = match region.route(&req) {
            Ok(mut r) => {
                r.ms = t.elapsed().as_secs_f64() * 1000.0;
                serde_json::json!({ "ok": r })
            }
            Err(e) => serde_json::json!({ "err": e }),
        };
        println!("{out}");
    }
    Ok(())
}
