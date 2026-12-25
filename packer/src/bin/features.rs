//! Merkmale für eine Punktliste: Trainingsdaten und Prüfpunkte.
//! `features <süd,west,nord,ost> <rohdaten> <punkte.tsv: nr breite länge> <ziel.f32> <pbf…>`
//! Ziel: je Punkt f32 [nr, X…, Merkmale…, Bodenhöhe]. Große Ausschnitte werden gekachelt.

use rayon::prelude::*;
use std::{error::Error, io::Write, path::Path, time::Instant};
use longcut_core::format::Node;
use longcut_packer::features::{Env, Shapes};

fn main() -> Result<(), Box<dyn Error>> {
    let a: Vec<String> = std::env::args().skip(1).collect();
    let [s, w, n, e] = a[0].split(',').map(str::parse).collect::<Result<Vec<f64>, _>>()?[..] else {
        return Err("Ausschnitt: süd,west,nord,ost".into());
    };
    let mut pts: Vec<(f32, f64, f64)> = vec![];
    for l in std::fs::read_to_string(&a[2])?.lines() {
        let c: Vec<&str> = l.split('\t').collect();
        let p = (c[0].parse()?, c[1].parse()?, c[2].parse()?);
        if p.1 >= s && p.1 < n && p.2 >= w && p.2 < e {
            pts.push(p);
        }
    }
    let t = Instant::now();
    let files: Vec<_> = a[4..].iter().map(Into::into).collect();
    let shapes = Shapes::read(&files, [s, w, n, e])?;
    eprintln!("OSM {:?}", t.elapsed());
    let mut out = std::io::BufWriter::new(std::fs::File::create(&a[3])?);
    let (rows, cols) = (((n - s) / 0.55).ceil(), ((e - w) / 0.95).ceil());
    let (dy, dx) = ((n - s) / rows, (e - w) / cols);
    for i in 0..(rows * cols) as usize {
        let (y, x) = (s + (i / cols as usize) as f64 * dy, w + (i % cols as usize) as f64 * dx);
        let here: Vec<_> = pts.iter().filter(|p| p.1 >= y && p.1 < y + dy && p.2 >= x && p.2 < x + dx).collect();
        if here.is_empty() {
            continue;
        }
        let env = Env::build([y, x, y + dy, x + dx], &shapes, Path::new(&a[1]))?;
        let built = t.elapsed();
        let found: Vec<Vec<f32>> = here
            .par_iter()
            .map(|p| {
                let at = Node { lat: (p.1 * 1e7).round() as i32, lon: (p.2 * 1e7).round() as i32 };
                let s = env.at(at);
                [&[p.0][..], &s.x, &s.feat.map(|v| v as f32), &[env.ground(at)]].concat()
            })
            .collect();
        for v in found.iter().flatten() {
            out.write_all(&v.to_le_bytes())?;
        }
        eprintln!("Kachel {y:.2},{x:.2}: {} Punkte, Aufbau bis {built:?}, fertig {:?}", here.len(), t.elapsed());
    }
    Ok(())
}
