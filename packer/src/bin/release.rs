//! Prepares finished region folders for the GitHub release.
//!   release region <id> <dir>               writes NOTICE and region.json
//!   release catalog <outdir> <dir>…       catalog.json and every file under its name in the release
//!   release check <catalog.json> <root>     compares catalog, region folders and release files
//! The format is in docs/CATALOG.md, the app reads it in data/Regions.kt.

use longcut_core::format::MAGIC;
use serde::{Deserialize, Serialize};
use sha2::{Digest, Sha256};
use std::{collections::BTreeMap, env, error::Error, fs, io, io::Read, path::Path};

type Res<T> = Result<T, Box<dyn Error>>;
type Names = BTreeMap<String, String>;

/// Limit for one file in a GitHub release.
const MAX_ASSET: u64 = 2_000_000_000;

#[derive(Deserialize)]
struct RegionDef {
    name: Names,
    country: String,
    bbox: [f64; 4],
    // The rest is written by tools/region.sh; without it the tables below hold, by id.
    /// Credit lines for the relief.
    terrain: Option<Vec<String>>,
    /// Whether search.bin holds the register's house numbers.
    addresses: Option<bool>,
    /// (dataset, licence) of the places in search.bin, as tools/places.py printed them.
    places: Option<Vec<(String, String)>>,
}

#[derive(Serialize, Deserialize, Clone, Debug, PartialEq)]
struct FileInfo {
    name: String,
    size: u64,
    sha256: String,
}

/// `region.json` in the folder; a catalog entry is the same with total size and release names.
#[derive(Serialize, Deserialize, Clone, Debug, PartialEq)]
struct Region {
    id: String,
    name: Names,
    country: String,
    bbox: [f64; 4],
    osm_date: String,
    /// Version of graph.bin.
    format: u8,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    size: Option<u64>,
    files: Vec<FileInfo>,
}

#[derive(Serialize, Deserialize)]
struct Catalog {
    format: u32,
    regions: Vec<Region>,
}

fn defs() -> Res<BTreeMap<String, RegionDef>> {
    Ok(serde_json::from_str(&longcut_packer::regions()?)?)
}

/// Terrain sources per region (mapterhorn.com/attribution): checked by hand here, else what tools/region.sh read
/// from Mapterhorn's coverage.
fn terrain(id: &str, def: &RegionDef) -> Res<String> {
    Ok(match id {
        "denia" | "barcelona" => "Terrain: MDT02 / MDT05, Instituto Geográfico Nacional, CC-BY 4.0 scne.es\n",
        "hamburg" => concat!(
            "Terrain: Freie und Hansestadt Hamburg, Landesbetrieb Geoinformation und Vermessung (LGV), dl-de/by-2-0, ",
            "https://www.govdata.de/dl-de/by-2-0\n",
            "Terrain: © GeoBasis-DE/LVermGeo SH/CC BY 4.0\n",
            "Terrain: Landesamt für Geoinformation und Landesvermessung Niedersachsen (LGLN), CC BY 4.0\n",
        ),
        "new-york" | "san-francisco" => "Terrain: U.S. Geological Survey, 3D Elevation Program, public domain\n",
        "amsterdam" => "Terrain: Actueel Hoogtebestand Nederland (AHN5), AHN.nl, CC BY 4.0\n",
        "lisbon" => "Terrain: Direção-Geral do Território, CC BY 4.0\n",
        "prague" => "Terrain: Land Survey Office (ČÚZK), DMR 4G, CC BY 4.0\n",
        "krakow" => "Terrain: Head Office of Geodesy and Cartography (GUGiK), Numeryczny Model Terenu\n",
        "paris" => "Terrain: Institut national de l'information géographique et forestière (IGN), RGE ALTI and LiDAR HD, Licence Ouverte 2.0\n",
        "edinburgh" => "Terrain: Scottish Government, LiDAR for Scotland, Open Government Licence v3.0\n",
        // No national source covers the region here, the relief comes from GLO-30 alone (named above).
        "istanbul" | "cinque-terre" => "Terrain: Copernicus GLO-30, see above\n",
        _ => {
            return match &def.terrain {
                Some(lines) if !lines.is_empty() => Ok(lines.iter().map(|l| format!("{l}\n")).collect()),
                _ => Err(format!("no terrain credits for region {id}").into()),
            };
        }
    }
    .into())
}

/// Regions whose search.bin also holds the official house numbers (`tools/addresses.py` prints the source).
fn addresses(id: &str, def: &RegionDef) -> &'static str {
    match def.addresses.unwrap_or(matches!(id, "denia" | "barcelona")) {
        true => concat!(
            "\nHouse numbers: scne.es (Instituto Geográfico Nacional), CC BY 4.0, https://creativecommons.org/licenses/by/4.0/\n",
            "Distributed by OpenAddresses (es/countrywide, https://openaddresses.io) and the Overture Maps Foundation ",
            "(https://overturemaps.org). Street names rewritten and merged with OpenStreetMap.\n",
        ),
        false => "",
    }
}

/// Places from Overture Maps in search.bin. The licences want their texts, Foursquare's notice and a word on the
/// changes passed on with the data.
fn places(id: &str, def: &RegionDef) -> Res<String> {
    const CDLA: &str = "Available under CDLA Permissive 2.0.";
    const CC0: &str = "Available under CC0 1.0. https://creativecommons.org/publicdomain/zero/1.0/";
    const APACHE: &str = "Available under Apache 2.0.";
    const FOURSQUARE: &str = "Copyright 2024 Foursquare Labs, Inc. All rights reserved. ";
    let credits = match &def.places {
        Some(sources) if sources.is_empty() => return Ok(String::new()),
        Some(sources) => {
            let mut by: BTreeMap<&str, Vec<&str>> = BTreeMap::new();
            let mut foursquare = false;
            for (dataset, licence) in sources {
                let text = match licence.as_str() {
                    "CDLA-Permissive-2.0" => CDLA,
                    "CC0-1.0" => CC0,
                    "Apache-2.0" => APACHE,
                    _ => return Err(format!("{id}: no text for the licence {licence} of {dataset}").into()),
                };
                match dataset.as_str() {
                    "Foursquare" => foursquare = true,
                    // Named in the first line.
                    "Overture" => {}
                    "meta" => by.entry(text).or_default().push("Meta"),
                    other => by.entry(text).or_default().push(other),
                }
            }
            let mut out: String = by.iter().map(|(text, who)| format!("Data from {}. {text}\n", who.join(", "))).collect();
            if foursquare {
                out += &format!("Data from Foursquare. {FOURSQUARE}{APACHE}\n");
            }
            out
        }
        None => {
            // Who is in one region's rows and not in all of them.
            let more = match id {
                "denia" => "",
                "barcelona" => ", OpenTravel Alliance",
                "hamburg" => ", Krick",
                _ => return Ok(String::new()),
            };
            format!(
                "Data from Meta, Microsoft, BrightQuery, DAC, PinMeTo, Uberall{more}. {CDLA}
Data from AllThePlaces. {CC0}
Data from Foursquare. {FOURSQUARE}{APACHE}
"
            )
        }
    };
    Ok(format!(
        "
Places: Overture Maps Foundation, overturemaps.org (https://docs.overturemaps.org/attribution/).
{credits}Changed by Longcut: filtered, names, kinds and addresses rewritten, merged with OpenStreetMap into search.bin.

--- NOTICE.txt of Foursquare ---

{}
--- Community Data License Agreement - Permissive, Version 2.0 ---

{}
--- Apache License, Version 2.0 ---
{}",
        include_str!("../../licences/Foursquare-NOTICE.txt"),
        include_str!("../../licences/CDLA-Permissive-2.0.txt"),
        include_str!("../../licences/Apache-2.0.txt"),
    ))
}

fn notice(id: &str) -> Res<String> {
    notice_of(id, defs()?.get(id).ok_or_else(|| format!("unknown region id {id}"))?)
}

fn notice_of(id: &str, def: &RegionDef) -> Res<String> {
    Ok(format!(
        "graph.bin and search.bin are made available under the Open Database License (ODbL) 1.0.
The two .pmtiles files carry the terms of the sources named at the end.
https://opendatacommons.org/licenses/odbl/1-0/

Contains information from OpenStreetMap, © OpenStreetMap contributors, ODbL 1.0.
https://www.openstreetmap.org/copyright
{}
Contains information from ScenicOrNot, which is made available here under the Open Database License (ODbL).
Used to train the beauty score. https://scenicornot.datasciencelab.co.uk/

produced using Copernicus WorldDEM-30 © DLR e.V. 2010-2014 and © Airbus Defence and Space GmbH 2014-2018 provided under COPERNICUS by the European Union and ESA; all rights reserved
The organisations in charge of the Copernicus programme by law or by delegation do not incur any liability for any use of the Copernicus WorldDEM-30.

© ESA WorldCover project 2021 / Contains modified Copernicus Sentinel data (2021) processed by ESA WorldCover consortium, CC BY 4.0, sampled along paths.
https://esa-worldcover.org https://creativecommons.org/licenses/by/4.0/

Meta and World Resources Institute (WRI) - 2026. Version 2 High Resolution Canopy Height Maps (CHMv2). Source imagery for CHM © 2016 Vantor.
CC BY 4.0, sampled along paths. https://creativecommons.org/licenses/by/4.0/

Map tiles: Protomaps Basemap, © OpenStreetMap, Natural Earth, ESA WorldCover. https://protomaps.com
Relief: Mapterhorn. https://mapterhorn.com/attribution
{}{}",
        addresses(id, def),
        terrain(id, def)?,
        places(id, def)?
    ))
}

fn hash(path: &Path) -> Res<FileInfo> {
    let mut sha = Sha256::new();
    let size = io::copy(
        &mut fs::File::open(path).map_err(|e| format!("{}: {e}", path.display()))?,
        &mut sha,
    )?;
    let name = path
        .file_name()
        .ok_or("file without name")?
        .to_string_lossy()
        .into_owned();
    Ok(FileInfo {
        name,
        size,
        sha256: format!("{:x}", sha.finalize()),
    })
}

fn json<T: Serialize>(path: &Path, value: &T) -> Res<()> {
    let mut bytes = serde_json::to_vec_pretty(value)?;
    bytes.push(b'\n');
    Ok(fs::write(path, bytes)?)
}

fn read<T: for<'a> Deserialize<'a>>(path: &Path) -> Res<T> {
    Ok(serde_json::from_slice(
        &fs::read(path).map_err(|e| format!("{}: {e}", path.display()))?,
    )?)
}

/// The same permission as in the app: `map-` or `relief-`, then only digits and dashes.
fn dated(name: &str, prefix: &str) -> bool {
    name.strip_prefix(prefix)
        .and_then(|n| n.strip_suffix(".pmtiles"))
        .is_some_and(|d| {
            (1..=20).contains(&d.len()) && d.bytes().all(|b| b.is_ascii_digit() || b == b'-')
        })
}

fn region(id: &str, dir: &Path, osm_date: &str) -> Res<()> {
    let defs = defs()?;
    let def = defs.get(id).ok_or("unknown region id")?;
    let mut head = [0; 8];
    fs::File::open(dir.join("graph.bin"))?.read_exact(&mut head)?;
    if head != MAGIC {
        return Err("graph.bin was written by another version of the packer".into());
    }
    fs::write(dir.join("NOTICE"), notice(id)?)?;
    let mut files = vec![
        hash(&dir.join("NOTICE"))?,
        hash(&dir.join("graph.bin"))?,
        hash(&dir.join("search.bin"))?,
    ];
    for prefix in ["map-", "relief-"] {
        let mut found = Vec::new();
        for entry in fs::read_dir(dir)? {
            let path = entry?.path();
            if path
                .file_name()
                .is_some_and(|n| dated(&n.to_string_lossy(), prefix))
                && path.is_file()
            {
                found.push(hash(&path)?);
            }
        }
        if found.len() != 1 {
            return Err(format!(
                "expected exactly one {prefix}<date>.pmtiles, found {}",
                found.len()
            )
            .into());
        }
        files.extend(found);
    }
    files.sort_by(|a, b| a.name.cmp(&b.name));
    let info = Region {
        id: id.into(),
        name: def.name.clone(),
        country: def.country.clone(),
        bbox: def.bbox,
        osm_date: osm_date.into(),
        format: MAGIC[7],
        size: None,
        files,
    };
    json(&dir.join("region.json"), &info)
}

/// The entry for a region folder looks like this: files are called `<id>-<name>` in the release.
fn entry(info: Region) -> Region {
    let size = Some(info.files.iter().map(|f| f.size).sum());
    let files = info
        .files
        .iter()
        .map(|f| FileInfo {
            name: format!("{}-{}", info.id, f.name),
            ..f.clone()
        })
        .collect();
    Region {
        size,
        files,
        ..info
    }
}

fn catalog(out: &Path, dirs: &[String]) -> Res<()> {
    fs::create_dir_all(out)?;
    let mut regions = Vec::new();
    for dir in dirs {
        let dir = Path::new(dir);
        let info: Region = read(&dir.join("region.json"))?;
        for f in &info.files {
            if hash(&dir.join(&f.name))? != *f {
                return Err(format!(
                    "{}: {} changed since region.json was written",
                    info.id, f.name
                )
                .into());
            }
            if f.size >= MAX_ASSET {
                return Err(format!("{}: {} is too large for a release", info.id, f.name).into());
            }
            let asset = out.join(format!("{}-{}", info.id, f.name));
            let _ = fs::remove_file(&asset);
            // Linking saves the copy; it does not work across file systems.
            if fs::hard_link(dir.join(&f.name), &asset).is_err() {
                fs::copy(dir.join(&f.name), &asset)?;
            }
        }
        regions.push(entry(info));
    }
    regions.sort_by(|a, b| a.id.cmp(&b.id));
    json(&out.join("catalog.json"), &Catalog { format: 1, regions })
}

fn check(path: &Path, root: &Path) -> Res<()> {
    let catalog: Catalog = read(path)?;
    if catalog.format != 1 || catalog.regions.is_empty() {
        return Err("catalog has an unknown format or no regions".into());
    }
    if !catalog.regions.windows(2).all(|w| w[0].id < w[1].id) {
        return Err("catalog regions are not sorted by id or appear twice".into());
    }
    let assets = path.parent().ok_or("catalog without folder")?;
    for listed in &catalog.regions {
        let id = &listed.id;
        let fail = |what: &str| -> Box<dyn Error> { format!("{id}: {what}").into() };
        let notice = notice(id)?;
        let dir = root.join(id);
        let info: Region = read(&dir.join("region.json"))?;
        if *listed != entry(info.clone()) {
            return Err(fail("catalog entry does not match region.json"));
        }
        let has =
            |test: &dyn Fn(&str) -> bool| info.files.iter().filter(|f| test(&f.name)).count() == 1;
        if info.files.len() != 5
            || !["NOTICE", "graph.bin", "search.bin"]
                .iter()
                .all(|n| has(&|f| f == *n))
            || !["map-", "relief-"].iter().all(|p| has(&|f| dated(f, p)))
        {
            return Err(fail("files are missing or unexpected"));
        }
        if fs::read_to_string(dir.join("NOTICE"))? != notice {
            return Err(fail("NOTICE does not carry the required credits"));
        }
        for (f, asset) in info.files.iter().zip(&listed.files) {
            if hash(&dir.join(&f.name))? != *f || hash(&assets.join(&asset.name))? != *asset {
                return Err(fail(&format!("{} is damaged or was swapped", f.name)));
            }
        }
    }
    Ok(())
}

fn run() -> Res<()> {
    let a: Vec<String> = env::args().skip(1).collect();
    match a.first().map(String::as_str) {
        Some("region") if a.len() == 3 => {
            let date = env::var("OSM_DATE").map_err(|_| "OSM_DATE must be set (YYYY-MM-DD)")?;
            region(&a[1], Path::new(&a[2]), &date)
        }
        Some("catalog") if a.len() >= 3 => catalog(Path::new(&a[1]), &a[2..]),
        Some("check") if a.len() == 3 => check(Path::new(&a[1]), Path::new(&a[2])),
        _ => Err("usage: release region <id> <dir> | catalog <outdir> <dir>… | check <catalog.json> <root>".into()),
    }
}

fn main() {
    if let Err(e) = run() {
        eprintln!("release: {e}");
        std::process::exit(1)
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    /// Changes a file, checks the failure and restores it.
    fn broken(path: &Path, change: impl FnOnce(&mut Vec<u8>), test: impl Fn() -> bool) {
        let good = fs::read(path).unwrap();
        let mut bad = good.clone();
        change(&mut bad);
        // Delete first: the release file is a hard link to the same data.
        fs::remove_file(path).unwrap();
        fs::write(path, bad).unwrap();
        assert!(!test(), "{}", path.display());
        fs::write(path, good).unwrap();
        assert!(test());
    }

    #[test]
    fn check_covers_files_entries_and_notice() {
        let t = env::temp_dir().join(format!("release-test-{}", std::process::id()));
        let _ = fs::remove_dir_all(&t);
        let (dir, out) = (t.join("denia"), t.join("out"));
        fs::create_dir_all(&dir).unwrap();
        fs::write(dir.join("graph.bin"), [&MAGIC[..], b"graph"].concat()).unwrap();
        for f in [
            "search.bin",
            "map-20260101.pmtiles",
            "relief-20260101.pmtiles",
        ] {
            fs::write(dir.join(f), f).unwrap();
        }
        assert!(notice("denia").unwrap().contains("scne.es (Instituto") && !notice("hamburg").unwrap().contains("House numbers"));
        let has = |id: &str, what: &str| notice(id).unwrap().contains(what);
        assert!(has("hamburg", "Data from Foursquare") && has("hamburg", "Apache License") && has("hamburg", "Krick"));
        assert!(!has("denia", "Krick") && !has("prague", "Foursquare"));
        let asked: RegionDef = serde_json::from_str(
            r#"{"name": {}, "country": "ES", "bbox": [0, 0, 1, 1], "terrain": ["Terrain: IGN"], "addresses": true,
                "places": [["meta", "CDLA-Permissive-2.0"], ["Foursquare", "Apache-2.0"], ["New", "CC0-1.0"]]}"#,
        )
        .unwrap();
        let text = notice_of("somewhere", &asked).unwrap();
        for part in ["Data from Meta. Available under CDLA", "Data from New. Available under CC0", "Data from Foursquare", "Terrain: IGN\n", "House numbers"] {
            assert!(text.contains(part), "{part}");
        }
        let strange = RegionDef { places: Some(vec![("x".into(), "SomethingElse".into())]), ..asked };
        assert!(notice_of("somewhere", &strange).is_err());
        region("denia", &dir, "2026-01-01").unwrap();
        catalog(&out, &[dir.to_string_lossy().into_owned()]).unwrap();
        let cat = out.join("catalog.json");
        let ok = || check(&cat, &t).is_ok();
        check(&cat, &t).unwrap();

        for path in [
            dir.join("search.bin"),
            dir.join("NOTICE"),
            out.join("denia-graph.bin"),
        ] {
            broken(&path, |b| b[0] ^= 1, ok);
        }
        for (from, to) in [
            ("Costa Blanca", "Costa Brava"),
            ("2026-01-01", "2026-01-02"),
            ("\"size\": ", "\"size\": 1"),
            ("denia-NOTICE", "denia-NOTICF"),
        ] {
            broken(
                &cat,
                |b| {
                    *b = String::from_utf8_lossy(b)
                        .replacen(from, to, 1)
                        .into_bytes()
                },
                ok,
            );
        }
        fs::remove_file(out.join("denia-search.bin")).unwrap();
        assert!(!ok());
        fs::remove_dir_all(t).unwrap();
    }
}
