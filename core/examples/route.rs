//! Computes routes on a packed region: `route <graph.bin>`, one `RouteReq` as JSON per line of stdin.
//! Reply per line as in `Engine::call`: `{"ok":…}` or `{"err":…}`.

use std::{error::Error, io, path::Path, time::Instant};
use longcut_core::{api::RouteReq, format::Graph, route::Region};

fn main() -> Result<(), Box<dyn Error>> {
    let file = std::env::args().nth(1).ok_or("usage: route <graph.bin> < requests.jsonl")?;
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
