//! Surroundings features at a point. The same function yields edge features and training data.
//! Data sources: docs/research/data.md.

use crate::osm::{Bbox, Osm, Rel, Tags, Way, tag};
use crate::raster::{Grid, Sums, Xy};
use rayon::prelude::*;
use std::{error::Error, path::{Path, PathBuf}};
use longcut_core::format::{Node, feat};

type Res<T> = Result<T, Box<dyn Error>>;

/// Model inputs; order = columns of the training data and of `ml/model.json`.
pub const X_NAMES: [&str; X] = [
    "water_150", "water_600", "green_150", "green_600", "open_150", "open_600", "wild_150", "wild_600", "crop_150", "crop_600",
    "tree_50", "tree_150", "tree_600", "beach_150", "beach_600", "ugly_150", "ugly_600", "built_50",
    "built_150", "built_600", "ped_150", "historic_150", "historic_600", "lively_150", "lively_600",
    "cliff_600", "viewpoint_300", "power_300", "noise_db", "building_dist", "sea_view", "sea_dist",
    "sea_600", "openness", "far", "relief", "drop", "range_300", "range_1000", "range_3000", "above",
    "slope",
];
pub const X: usize = 42;

/// Edge length of the fine cells in meters and ratio of the coarser/finer grids to it.
const CELL: f32 = 10.0;
const MASK: usize = 4; // building mask: 2.5 m
const COARSE: f64 = 30.0; // elevation model
/// Margin around the extract: neighborhood sums and sight distance.
const NEAR_M: f64 = 1000.0;
const SIGHT_M: f64 = 10_000.0;
const EYE: f32 = 1.7;
const RAYS: usize = 32;

/// Layers of the fine grid. Areas carry 0..=100 (cover in percent), points and noise carry sums.
#[derive(Clone, Copy, PartialEq, Debug)]
enum L {
    Water,
    Green,
    /// Meadow, pasture.
    Open,
    /// Heath, scrub, bog, rock.
    Wild,
    Crop,
    Tree,
    Beach,
    Ugly,
    Built,
    Ped,
    Historic,
    Lively,
    Cliff,
    Viewpoint,
    Power,
    Noise,
    Sea,
}
const LAYERS: usize = 17;

#[derive(Clone, Copy, PartialEq, Debug)]
enum How {
    /// Fill an area, the largest value wins.
    Area(L),
    /// Draw a line, the largest value wins.
    Line(L),
    /// Add up a point mass.
    Mass(L),
    /// Sound source per 10 m of length.
    Noise,
    /// Value = height in meters.
    Building,
    Coast,
}

struct Shape {
    how: How,
    val: u16,
    rings: Vec<Vec<Node>>,
}

/// Everything `Env` needs from OSM. For Great Britain read once, build many tiles from it.
pub struct Shapes(Vec<Shape>);

/// Tags → what gets painted.
fn classify(t: &Tags) -> Vec<(How, u16)> {
    use How::*;
    let mut o = vec![];
    if t.is_empty() {
        return o;
    }
    let get = |k| tag(t, k).unwrap_or("");
    let hidden = matches!(get("tunnel"), "yes" | "culvert" | "building_passage" | "flooded") || get("location") == "underground";
    let private = matches!(get("access"), "private" | "no");

    let building = get("building");
    if !building.is_empty() && !matches!(building, "no" | "roof" | "ruins" | "carport") && !hidden {
        let num = |k| get(k).trim_end_matches(" m").parse::<f32>().ok().filter(|v| (0.0..400.0).contains(v));
        let h = num("height").or(num("building:levels").map(|l| l * 3.1 + 1.0)).unwrap_or(match building {
            "apartments" | "office" | "hotel" | "hospital" => 14.0,
            "church" | "cathedral" => 18.0,
            "garage" | "garages" | "shed" | "hut" | "greenhouse" | "kiosk" | "service" => 3.0,
            _ => 7.0,
        });
        o.push((Building, h.clamp(2.0, 250.0) as u16));
        match building {
            "church" | "cathedral" | "chapel" | "monastery" | "castle" | "temple" | "mosque" | "synagogue" => o.push((Area(L::Historic), 50)),
            "industrial" | "warehouse" => o.push((Area(L::Ugly), 60)),
            _ => {}
        }
    }

    match get("natural") {
        "water" if get("intermittent") == "yes" => o.push((Area(L::Water), 20)),
        "water" => o.push((Area(L::Water), 100)),
        "wood" => o.push((Area(L::Tree), 100)),
        "tree_row" => o.push((Line(L::Tree), 100)),
        "tree" => o.push((Mass(L::Tree), 60)),
        "grassland" => o.push((Area(L::Open), 100)),
        "heath" | "scrub" | "wetland" | "fell" | "bare_rock" | "scree" => o.push((Area(L::Wild), 100)),
        "beach" | "sand" | "dune" | "shingle" => o.push((Area(L::Beach), 100)),
        "cliff" => o.push((Line(L::Cliff), 100)),
        "peak" => o.push((Mass(L::Viewpoint), 100)),
        "coastline" => o.push((Coast, 1)),
        _ => {}
    }
    match get("landuse") {
        "forest" => o.push((Area(L::Tree), 100)),
        "reservoir" => o.push((Area(L::Water), 100)),
        "village_green" | "recreation_ground" => o.push((Area(L::Green), 90)),
        "cemetery" => o.push((Area(L::Green), 80)),
        "allotments" | "orchard" | "vineyard" => o.push((Area(L::Green), 50)),
        "grass" => o.push((Area(L::Green), 40)),
        "meadow" => o.push((Area(L::Open), 100)),
        "industrial" | "landfill" | "quarry" | "depot" | "port" => o.push((Area(L::Ugly), 100)),
        "construction" | "brownfield" => o.push((Area(L::Ugly), 80)),
        "railway" => o.push((Area(L::Ugly), 70)),
        "commercial" | "retail" | "garages" | "greenhouse_horticulture" => o.push((Area(L::Ugly), 50)),
        _ => {}
    }
    match get("leisure") {
        "park" | "garden" if !private && get("garden:type") != "residential" => o.push((Area(L::Green), 100)),
        "common" | "dog_park" | "golf_course" => o.push((Area(L::Green), 60)),
        _ => {}
    }
    if get("amenity") == "grave_yard" {
        o.push((Area(L::Green), 80));
    }
    match get("amenity") {
        "parking" if matches!(get("parking"), "" | "surface") => o.push((Area(L::Ugly), 70)),
        "fuel" => o.push((Area(L::Ugly), 80)),
        "restaurant" | "cafe" | "bar" | "pub" | "biergarten" | "ice_cream" | "marketplace" | "theatre" => o.push((Mass(L::Lively), 100)),
        "fast_food" | "cinema" | "library" | "arts_centre" | "nightclub" => o.push((Mass(L::Lively), 60)),
        _ => {}
    }
    match get("power") {
        "line" => o.push((Line(L::Power), 100)),
        "plant" | "substation" => o.push((Area(L::Ugly), 80)),
        "generator" if get("generator:source") == "wind" => o.push((Mass(L::Power), 300)),
        _ => {}
    }
    if matches!(get("man_made"), "wastewater_plant" | "works") || get("aeroway") == "aerodrome" {
        o.push((Area(L::Ugly), 90));
    }
    if !matches!(get("shop"), "" | "no" | "vacant") {
        o.push((Mass(L::Lively), 60));
    }
    if get("highway") == "bus_stop" || matches!(get("railway"), "station" | "halt" | "tram_stop") {
        o.push((Mass(L::Lively), 40));
    }
    match get("tourism") {
        "viewpoint" => o.push((Mass(L::Viewpoint), 200)),
        "attraction" => o.push((Mass(L::Historic), 200)),
        "museum" | "gallery" => o.push((Mass(L::Historic), 200)),
        "artwork" => o.push((Mass(L::Historic), 50)),
        _ => {}
    }
    match get("historic") {
        "" | "no" => {}
        // Stolpersteine and boundary stones are numerous and say nothing about how the street looks.
        "memorial" if get("memorial").contains("stolper") || get("memorial:type").contains("stolper") => {}
        "boundary_stone" | "milestone" | "wreck" | "mine" | "mine_shaft" | "industrial" | "railway" | "charcoal_pile" => {}
        "memorial" | "wayside_cross" | "wayside_shrine" | "tomb" => o.push((Mass(L::Historic), 60)),
        "citywalls" | "city_wall" => o.push((Line(L::Historic), 100)),
        _ => o.extend([(Mass(L::Historic), 300), (Area(L::Historic), 100)]),
    }
    if get("barrier") == "city_wall" {
        o.push((Line(L::Historic), 100));
    }
    if !matches!(get("heritage"), "" | "no") && !building.is_empty() {
        o.push((Area(L::Historic), 60));
    }
    if get("place") == "square" {
        o.push((Area(L::Ped), 100));
    }
    match get("waterway") {
        "river" | "canal" if get("intermittent") != "yes" && !hidden => o.push((Line(L::Water), 100)),
        "stream" | "river" if !hidden => o.push((Line(L::Water), if get("intermittent") == "yes" { 5 } else { 40 })),
        "riverbank" | "dock" => o.push((Area(L::Water), 100)),
        _ => {}
    }

    let hw = get("highway");
    if hw == "pedestrian" {
        o.extend([(Area(L::Ped), 100), (Line(L::Ped), 100)]);
    } else if hw == "living_street" {
        o.push((Line(L::Ped), 40));
    }
    if !hw.is_empty() && matches!(get("surface"), "sett" | "cobblestone" | "unhewn_cobblestone") {
        o.push((Line(L::Historic), 10));
    }
    if !hidden && get("covered") != "yes" {
        // Sound energy per 10 m of road at usual speed, residential street = 20.
        let (base, usual) = match hw {
            "motorway" => (3000.0, 110.0),
            "trunk" => (2000.0, 80.0),
            "motorway_link" | "trunk_link" => (700.0, 60.0),
            "primary" => (1000.0, 50.0),
            "secondary" => (500.0, 50.0),
            "primary_link" | "secondary_link" => (300.0, 50.0),
            "tertiary" => (200.0, 50.0),
            "unclassified" => (40.0, 50.0),
            "residential" => (20.0, 40.0),
            "living_street" | "service" => (6.0, 20.0),
            _ => match get("railway") {
                "rail" if get("service").is_empty() => (400.0, 80.0),
                "rail" => (60.0, 30.0),
                "light_rail" | "subway" => (120.0, 60.0),
                "tram" => (60.0, 50.0),
                _ => (0.0, 1.0),
            },
        };
        let ms = get("maxspeed");
        let v = ms.trim_end_matches(" mph").parse::<f32>().map(|v| if ms.ends_with("mph") { v * 1.6 } else { v }).unwrap_or(usual);
        if base > 0.0 {
            o.push((Noise, (base * (v / usual).clamp(0.5, 2.0).powi(2)).max(1.0) as u16));
        }
    }
    o
}

/// Joins open pieces into rings, first over shared nodes, then (cut off at the edge of the extract)
/// each with the nearest end.
fn rings(r: &Rel, o: &Osm) -> Vec<Vec<Node>> {
    let mut open: Vec<Vec<i64>> = r.ways.iter().filter_map(|w| o.way(w.0)).map(|w| w.refs.clone()).filter(|r| r.len() > 1).collect();
    let mut done: Vec<Vec<Node>> = vec![];
    let mut cut: Vec<Vec<Node>> = vec![];
    let coords = |ids: &[i64]| ids.iter().filter_map(|&i| o.coord(i)).collect::<Vec<_>>();
    while let Some(mut c) = open.pop() {
        while c[0] != c[c.len() - 1] {
            let end = c[c.len() - 1];
            if let Some(i) = open.iter().position(|w| w[0] == end || w[w.len() - 1] == end) {
                let mut w = open.swap_remove(i);
                if w[0] != end {
                    w.reverse();
                }
                c.extend(&w[1..]);
            } else if open.iter().any(|w| w[0] == c[0] || w[w.len() - 1] == c[0]) {
                c.reverse();
            } else {
                break;
            }
        }
        let pts = coords(&c);
        if pts.len() > 1 {
            if c[0] == c[c.len() - 1] { &mut done } else { &mut cut }.push(pts);
        }
    }
    let gap = |a: Node, b: Node| (a.lat as f64 - b.lat as f64).hypot((a.lon as f64 - b.lon as f64) * 0.7);
    while let Some(mut c) = cut.pop() {
        loop {
            let end = c[c.len() - 1];
            let next = (0..cut.len()).flat_map(|i| [(i, false), (i, true)]).map(|(i, rev)| {
                let w: &Vec<Node> = &cut[i];
                (gap(end, if rev { w[w.len() - 1] } else { w[0] }), i, rev)
            });
            match next.min_by(|a, b| a.0.total_cmp(&b.0)) {
                Some((d, i, rev)) if d < gap(end, c[0]) => {
                    let mut w = cut.swap_remove(i);
                    if rev {
                        w.reverse();
                    }
                    c.extend(w);
                }
                _ => break,
            }
        }
        done.push(c);
    }
    done
}

/// Pieces of a way without the nodes outside the extract.
fn pieces(w: &Way, o: &Osm) -> Vec<Vec<Node>> {
    let pts: Vec<Option<Node>> = w.refs.iter().map(|&i| o.coord(i)).collect();
    pts.split(|p| p.is_none()).filter(|s| s.len() > 1).map(|s| s.iter().flatten().copied().collect()).collect()
}

fn grow(b: Bbox, m: f64) -> Bbox {
    let dy = m / 111_195.0;
    let dx = dy / b[2].to_radians().cos();
    [b[0] - dy, b[1] - dx, b[2] + dy, b[3] + dx]
}

impl Shapes {
    /// Reads the extract including the sight distance all around.
    pub fn read(files: &[PathBuf], bbox: Bbox) -> Res<Shapes> {
        let used = |t: &Tags| !classify(t).is_empty();
        let area = |t: &Tags| matches!(tag(t, "type"), Some("multipolygon")) && classify(t).iter().any(|c| matches!(c.0, How::Area(_) | How::Building | How::Mass(_)));
        let o = Osm::read(files, grow(bbox, SIGHT_M + 500.0), used, used, area)?;
        let mut all: Vec<Shape> = o
            .ways
            .par_iter()
            .flat_map_iter(|w| {
                let closed = w.refs.len() > 3 && w.refs[0] == w.refs[w.refs.len() - 1];
                let area_tag = tag(&w.tags, "area") == Some("yes");
                let walk = tag(&w.tags, "highway").is_some();
                let o = &o;
                classify(&w.tags).into_iter().filter_map(move |(how, val)| {
                    let rings = match how {
                        How::Area(_) if !closed || walk && !area_tag => return None,
                        How::Area(_) | How::Building => vec![w.refs.iter().filter_map(|&i| o.coord(i)).collect()],
                        How::Mass(_) => vec![vec![w.refs.iter().find_map(|&i| o.coord(i))?]],
                        How::Line(_) | How::Noise | How::Coast => pieces(w, o),
                    };
                    Some(Shape { how, val, rings })
                })
            })
            .collect();
        all.par_extend(o.rels.par_iter().flat_map_iter(|r| {
            let rings = rings(r, &o);
            classify(&r.tags).into_iter().filter_map(move |(how, val)| {
                let rings = match how {
                    How::Area(_) | How::Building => rings.clone(),
                    How::Mass(_) => vec![vec![*rings.first()?.first()?]],
                    _ => return None,
                };
                Some(Shape { how, val, rings })
            })
        }));
        all.par_extend(o.nodes.par_iter().flat_map_iter(|(_, p, t)| {
            classify(t).into_iter().filter(|c| matches!(c.0, How::Mass(_))).map(|(how, val)| Shape { how, val, rings: vec![vec![*p]] })
        }));
        Ok(Shapes(all))
    }
}

pub struct Env {
    g: Grid,
    /// Summed-area images per layer, index `L`.
    sums: Vec<Sums>,
    /// Buildings on the 2.5 m grid, one bit per cell.
    mask: Vec<u64>,
    fine: Grid,
    /// Per fine cell: building height in meters.
    height: Vec<u8>,
    tree: Vec<bool>,
    /// Tree shade 0..=255.
    shade: Vec<u8>,
    c: Grid,
    /// Surface with houses and trees, and smoothed ground, 30 m grid.
    surface: Vec<f32>,
    ground: Vec<f32>,
    sea: Vec<bool>,
}

pub struct Sample {
    pub feat: [u8; feat::COUNT],
    /// Model input, see `X_NAMES`.
    pub x: [f32; X],
}

impl Env {
    /// `data` is the raw data folder with `dem/`, `wc/` and optionally `chm/`.
    pub fn new(bbox: Bbox, files: &[PathBuf], data: &Path) -> Res<Env> {
        Env::build(bbox, &Shapes::read(files, bbox)?, data)
    }

    pub fn build(bbox: Bbox, shapes: &Shapes, data: &Path) -> Res<Env> {
        let g = Grid::new(bbox, NEAR_M, CELL as f64);
        let fine = g.finer(MASK);
        let c = Grid::new(bbox, SIGHT_M, COARSE);
        let to = |g: Grid| move |r: &Vec<Node>| r.iter().map(|&p| g.xy(p)).collect::<Vec<Xy>>();
        // Only what touches the fine grid.
        let near: Vec<&Shape> = shapes
            .0
            .par_iter()
            .filter(|s| {
                let (mut x0, mut y0, mut x1, mut y1) = (f32::MAX, f32::MAX, f32::MIN, f32::MIN);
                for &p in s.rings.iter().flatten() {
                    let (x, y) = g.xy(p);
                    (x0, y0, x1, y1) = (x0.min(x), y0.min(y), x1.max(x), y1.max(y));
                }
                x1 >= 0.0 && y1 >= 0.0 && x0 < g.w as f32 && y0 < g.h as f32
            })
            .collect();
        let coast: Vec<&Vec<Node>> = shapes.0.iter().filter(|s| s.how == How::Coast).flat_map(|s| &s.rings).collect();
        let coast_on = |g: Grid| coast.iter().map(|r| to(g)(r)).collect::<Vec<_>>();
        let near_sea = g.sea(&coast_on(g));
        let sea = c.sea(&coast_on(c));

        let stride = fine.w.div_ceil(64);
        let mut mask = vec![0u64; stride * fine.h];
        let mut height = vec![0u8; g.w * g.h];
        for s in near.iter().filter(|s| s.how == How::Building) {
            let rs: Vec<_> = s.rings.iter().map(to(fine)).collect();
            fine.fill(&rs, |a, b| {
                let y = a / fine.w;
                for x in a % fine.w..a % fine.w + b - a {
                    mask[y * stride + x / 64] |= 1 << (x % 64);
                    let h = &mut height[y / MASK * g.w + x / MASK];
                    *h = (*h).max(s.val.min(255) as u8);
                }
            });
        }

        let cover = g.load(&data.join("wc"), false)?;
        let layer = |l: L| -> (Vec<u16>, Vec<bool>) {
            let mut v = vec![0u16; g.w * g.h];
            for s in &near {
                match s.how {
                    How::Area(k) if k == l => {
                        let rs: Vec<_> = s.rings.iter().map(to(g)).collect();
                        g.fill(&rs, |a, b| v[a..b].iter_mut().for_each(|v| *v = (*v).max(s.val)));
                    }
                    How::Line(k) if k == l => s.rings.iter().for_each(|r| g.line(&to(g)(r), |i, _| v[i] = v[i].max(s.val))),
                    How::Mass(k) if k == l => {
                        let (x, y) = g.xy(s.rings[0][0]);
                        if let Some(i) = g.index(x, y) {
                            v[i] = v[i].saturating_add(s.val);
                        }
                    }
                    How::Noise if l == L::Noise => {
                        s.rings.iter().for_each(|r| g.line(&to(g)(r), |i, len| v[i] = v[i].saturating_add((s.val as f32 * len).ceil() as u16)))
                    }
                    _ => {}
                }
            }
            match l {
                L::Sea => v.iter_mut().zip(&near_sea).for_each(|(v, &s)| *v = s as u16 * 100),
                L::Built => v.par_iter_mut().enumerate().for_each(|(i, v)| {
                    let (x, y) = (i % g.w * MASK, i / g.w * MASK);
                    let n: u32 = (0..MASK).map(|k| (mask[(y + k) * stride + x / 64] >> (x % 64) & 15).count_ones()).sum();
                    *v = (n * 100 / 16) as u16;
                }),
                _ => {
                    // WorldCover fills in what OSM does not know.
                    let class = |c: f32| match l {
                        L::Tree => c == 10.0,
                        L::Open => c == 30.0,
                        L::Wild => matches!(c as u8, 20 | 90 | 95 | 100),
                        L::Crop => c == 40.0,
                        L::Water => c == 80.0,
                        _ => false,
                    };
                    if matches!(l, L::Tree | L::Open | L::Wild | L::Crop | L::Water) {
                        v.par_iter_mut().zip(&cover).for_each(|(v, &c)| if class(c) { *v = 100 });
                    }
                    if l == L::Tree {
                        v.iter_mut().for_each(|v| *v = (*v).min(100));
                    }
                    if l == L::Water {
                        // Water by the sea (harbour, surf zone) is no lake: keep 50 m distance.
                        let s = Sums::new(&g, &near_sea.iter().map(|&s| s as u16).collect::<Vec<_>>());
                        v.par_iter_mut().enumerate().for_each(|(i, v)| if *v > 0 && s.sum(i % g.w, i / g.w, 5) > 0 { *v = 0 });
                    }
                }
            }
            let tree = if l == L::Tree { v.iter().map(|&v| v >= 60).collect() } else { vec![] };
            (v, tree)
        };
        use L::*;
        let order = [Water, Green, Open, Wild, Crop, Tree, Beach, Ugly, Built, Ped, Historic, Lively, Cliff, Viewpoint, Power, Noise, Sea];
        let made: Vec<(Sums, Vec<bool>)> = order.par_iter().map(|&l| { let (v, t) = layer(l); (Sums::new(&g, &v), t) }).collect();
        let mut tree = vec![];
        let mut sums = vec![];
        for (s, t) in made {
            sums.push(s);
            if !t.is_empty() {
                tree = t;
            }
        }
        debug_assert_eq!(sums.len(), LAYERS);
        drop(cover);

        // Canopy height in meters; 255 = no data. Without tree heights WorldCover applies with 20 m per tree cell.
        let chm = data.join("chm");
        let crowns = |g: &Grid| -> Res<Vec<f32>> {
            let (v, all) = if chm.is_dir() { (g.load(&chm, false)?, false) } else { (g.load(&data.join("wc"), false)?, true) };
            Ok(v.into_par_iter().map(|h| if all { (h == 10.0) as u8 as f32 * 20.0 } else if h > 200.0 { 0.0 } else { h }).collect())
        };
        // Crowns below 2.5 m throw no shade at head height.
        let canopy: Vec<f32> = crowns(&g)?.into_par_iter().map(|h| ((h - 2.5) / 4.0).clamp(0.0, 1.0)).collect();
        let shade = (0..canopy.len())
            .into_par_iter()
            .map(|i| {
                let (x, y) = (i % g.w, i / g.w);
                let (mut s, mut n) = (0.0, 0.0);
                for y in y.saturating_sub(1)..(y + 2).min(g.h) {
                    for x in x.saturating_sub(1)..(x + 2).min(g.w) {
                        s += canopy[y * g.w + x];
                        n += 1.0;
                    }
                }
                (255.0 * (0.5 * canopy[i] + 0.5 * s / n)) as u8
            })
            .collect();

        let surface = c.load(&data.join("dem"), true)?;
        let thirds = c.finer(3);
        let ground = bare_ground(&c, &surface, &sea, &crowns(&thirds)?, &thirds.load(&data.join("wc"), false)?);
        Ok(Env { g, sums, mask, fine, height, tree, shade, c, surface, ground, sea })
    }

    fn built(&self, x: f32, y: f32) -> bool {
        self.fine.index(x, y).is_some_and(|_| {
            let (x, y) = (x as usize, y as usize);
            self.mask[y * self.fine.w.div_ceil(64) + x / 64] >> (x % 64) & 1 == 1
        })
    }

    /// Is there a building at this spot?
    pub fn building(&self, p: Node) -> bool {
        let (x, y) = self.fine.xy(p);
        self.built(x, y)
    }

    /// Smoothed ground height in meters.
    pub fn ground(&self, p: Node) -> f32 {
        let (x, y) = self.c.xy(p);
        self.c.sample(&self.ground, x, y)
    }

    pub fn at(&self, p: Node) -> Sample {
        let (fx, fy) = self.g.xy(p);
        let (cx, cy) = ((fx.max(0.0) as usize).min(self.g.w - 1), (fy.max(0.0) as usize).min(self.g.h - 1));
        let mean = |l: L, r: usize| self.sums[l as usize].mean(cx, cy, r) / 100.0;
        // Point masses: share of a saturated neighborhood.
        let mass = |l: L, r: usize, full: f32| 1.0 - (-(self.sums[l as usize].sum(cx, cy, r) as f32) / full).exp();
        let (r50, r150, r300, r600) = (4, 15, 30, 60);

        let noise = 10.0 * self.noise(cx, cy).max(0.01).log10();
        let view = self.look(p);
        let near = |l: L, max: usize| self.sums[l as usize].nearest(cx, cy, max) as f32 * CELL;
        let building = near(L::Built, 100);
        let sea_dist = near(L::Sea, 100);
        let hist = |r| mass(L::Historic, r, 1500.0);

        let x = [
            mean(L::Water, r150), mean(L::Water, r600), mean(L::Green, r150), mean(L::Green, r600),
            mean(L::Open, r150), mean(L::Open, r600), mean(L::Wild, r150), mean(L::Wild, r600), mean(L::Crop, r150), mean(L::Crop, r600),
            mean(L::Tree, r50), mean(L::Tree, r150), mean(L::Tree, r600), mean(L::Beach, r150),
            mean(L::Beach, r600), mean(L::Ugly, r150), mean(L::Ugly, r600), mean(L::Built, r50),
            mean(L::Built, r150), mean(L::Built, r600), mean(L::Ped, r150), hist(r150),
            mass(L::Historic, r600, 15_000.0), mass(L::Lively, r150, 1000.0), mass(L::Lively, r600, 10_000.0),
            mean(L::Cliff, r600), mass(L::Viewpoint, r300, 200.0), mass(L::Power, r300, 3000.0), noise,
            building, view.sea, sea_dist, mean(L::Sea, r600), view.open, view.far, view.relief, view.drop,
            view.range[0], view.range[1], view.range[2], view.above, view.slope,
        ];

        let tree50 = mean(L::Tree, r50);
        let ped = mean(L::Ped, 2);
        let mut f = [0u8; feat::COUNT];
        let mut set = |i: usize, v: f32| f[i] = (v.clamp(0.0, 1.0) * 255.0).round() as u8;
        set(feat::SEA, view.sea);
        set(feat::WATER, 2.0 * mean(L::Water, 3) + 2.5 * mean(L::Water, 10));
        set(feat::GREEN, 1.2 * mean(L::Green, 3) + 0.6 * (mean(L::Open, 3) + mean(L::Wild, 3)) + 0.8 * tree50 + 0.3 * mean(L::Crop, 3));
        set(feat::FOREST, (0.5 * tree50 + 0.5 * mean(L::Tree, 10) - 0.35) * 2.0);
        set(feat::HISTORIC, mass(L::Historic, 5, 800.0) * 0.8 + ped * 1.2 * hist(r300));
        // A free view to one side (shore, hillside path) should already make up most of it.
        set(feat::VIEW, 0.7 * view.open + 0.5 * view.far + 0.5 * (view.relief / 5.0 + view.drop / 60.0).min(1.0));
        set(feat::QUIET, 1.0 - (noise + 8.0) / 24.0);
        set(feat::TREE_SHADE, self.shade[cy * self.g.w + cx] as f32 / 255.0);
        set(feat::CANYON, self.canyon(p) * 128.0 / 255.0);
        set(feat::LIVELY, mass(L::Lively, 5, 400.0));
        set(feat::REMOTE, building / 1000.0);
        set(feat::UGLY, 0.7 * mean(L::Ugly, 3) + 0.6 * mean(L::Ugly, 12));
        Sample { feat: f, x }
    }

    /// Sound energy of all sources within 650 m: 1/r² per ring, ground attenuation, dense
    /// buildings in between shield. A residential street yields about 1 at its middle.
    fn noise(&self, x: usize, y: usize) -> f32 {
        let (mut e, mut inner) = (0.0, 0);
        for (r, m) in [(1, 10.0), (2, 22.0), (4, 35.0), (8, 63.0), (16, 125.0), (32, 245.0), (64, 490.0)] {
            let s = self.sums[L::Noise as usize].sum(x, y, r);
            let built = self.sums[L::Built as usize].mean(x, y, r) / 100.0;
            let shield = if r > 2 { (-6.0 * built).exp() } else { 1.0 };
            e += s.wrapping_sub(inner) as f32 / (m * m) / (1.0 + m / 150.0) * shield;
            inner = s;
        }
        e
    }

    /// Ratio of building height to street width, 1 = equal, largest value over eight axes.
    fn canyon(&self, p: Node) -> f32 {
        const MAX: f32 = 40.0;
        let (x, y) = self.fine.xy(p);
        let hit = |a: f32| {
            let (s, c) = a.sin_cos();
            for i in 1..=(MAX / 1.25) as usize {
                let (px, py) = (x + c * i as f32 * 0.5, y + s * i as f32 * 0.5);
                if self.built(px, py) {
                    return (i as f32 * 1.25, self.height[py as usize / MASK * self.g.w + px as usize / MASK] as f32);
                }
            }
            (MAX, 0.0)
        };
        (0..8)
            .map(|i| {
                let a = i as f32 * std::f32::consts::PI / 8.0;
                let ((d1, h1), (d2, h2)) = (hit(a), hit(a + std::f32::consts::PI));
                (h1 + h2) / 2.0 / (d1 + d2).max(3.0)
            })
            .fold(0.0, f32::max)
    }

    /// Lines of sight all around: how far can you see, how much sea, how much relief?
    fn look(&self, p: Node) -> View {
        let c = &self.c;
        let (x, y) = c.xy(p);
        // In open terrain the unsmoothed height: smoothing takes up to 20 m off peaks and cliffs.
        let (gx, gy) = self.g.xy(p);
        let clear = |l: L| self.sums[l as usize].mean(gx.max(0.0) as usize, gy.max(0.0) as usize, 4) < 5.0;
        let here = c.sample(if clear(L::Built) && clear(L::Tree) { &self.surface } else { &self.ground }, x, y);
        let eye = here + EYE;
        let fine = self.fine.xy(p);
        let k = MASK as f32 / CELL;
        let near = self.g.xy(p);
        let mut v = View::default();
        let mut ranges = [(here, here); 3];
        let mut around = (0.0f32, 0.0f32);
        for ray in 0..RAYS {
            let (s, co) = (ray as f32 / RAYS as f32 * std::f32::consts::TAU).sin_cos();
            let (mut d, mut top, mut wood) = (0.0f32, f32::MIN, 0.0);
            let (mut far, mut sea, mut horizon, mut drop) = (10.0f32, 0.0f32, 0.0f32, 0.0f32);
            loop {
                let step = if d < 60.0 { 5.0 } else { (d * 0.05).max(10.0) };
                d += step;
                if d > SIGHT_M as f32 {
                    break;
                }
                let Some(i) = c.index(x + co * d / COARSE as f32, y + s * d / COARSE as f32) else { break };
                let is_sea = self.sea[i];
                let mut z = if is_sea { 0.0 } else if d < 300.0 { self.ground[i] } else { self.surface[i] };
                for (r, max) in ranges.iter_mut().zip([300.0, 1000.0, 3000.0]) {
                    if d <= max && !is_sea {
                        *r = (r.0.min(self.ground[i]), r.1.max(self.ground[i]));
                    }
                }
                if (900.0..1100.0).contains(&d) {
                    around = (around.0 + if is_sea { 0.0 } else { self.ground[i] }, around.1 + 1.0);
                }
                let mut block = false;
                if d < 300.0 && !is_sea {
                    if let Some(j) = self.g.index(near.0 + co * d / CELL, near.1 + s * d / CELL) {
                        let house = if d < 60.0 { self.built(fine.0 + co * d * k, fine.1 + s * d * k) } else { self.height[j] > 0 };
                        if house {
                            z += self.height[j].max(3) as f32;
                            block = true;
                        } else if self.tree[j] {
                            // You can see through under a single row of trees.
                            wood += step;
                            if wood > 25.0 {
                                z += 10.0;
                                block = true;
                            }
                        }
                    }
                }
                let angle = (z - d * d * 6.8e-8 - eye) / d;
                if angle >= top {
                    top = angle;
                    if !block {
                        far = d;
                    }
                    if is_sea && sea == 0.0 {
                        sea = 1.0 / (1.0 + (d / 1000.0).powi(2));
                    }
                    if d > 500.0 {
                        horizon = horizon.max(angle);
                    }
                    if d > 200.0 {
                        drop = drop.max(eye - z);
                    }
                }
            }
            let n = RAYS as f32;
            v.sea += sea * 2.5 / n;
            v.open += ((far / 30.0).ln() / (SIGHT_M as f32 / 30.0).ln()).clamp(0.0, 1.0) / n;
            v.far += (far > 2000.0) as u8 as f32 / n;
            v.relief += horizon.atan().to_degrees() / n;
            v.drop += drop / n;
        }
        v.sea = v.sea.min(1.0);
        v.range = ranges.map(|r| r.1 - r.0);
        v.above = here - around.0 / around.1.max(1.0);
        let g = |dx: f32, dy: f32| c.sample(&self.ground, x + dx, y + dy);
        v.slope = (g(1.0, 0.0) - g(-1.0, 0.0)).hypot(g(0.0, 1.0) - g(0.0, -1.0)) / (2.0 * COARSE as f32);
        v
    }
}

#[derive(Default)]
struct View {
    sea: f32,
    /// Mean free sight distance, logarithmic 0..1 (30 m to 10 km).
    open: f32,
    /// Share of directions with more than 2 km of view.
    far: f32,
    /// Mean height of the visible horizon beyond 500 m, degrees.
    relief: f32,
    /// Mean height difference down to the visible terrain, meters.
    drop: f32,
    /// Height range within 300, 1000, 3000 m.
    range: [f32; 3],
    /// Height above the mean at 1 km distance.
    above: f32,
    slope: f32,
}

/// Ground from the surface model: subtract the tree and building share, then smooth. Factors and number of
/// passes are measured against OSM height tags and street grades.
/// `trees` and `cover` are on the three times finer grid, `trees` in meters of canopy height.
fn bare_ground(c: &Grid, surface: &[f32], sea: &[bool], trees: &[f32], cover: &[f32]) -> Vec<f32> {
    let (w, h) = (c.w, c.h);
    let cells = |i: usize| (0..9).map(move |k| (i / w * 3 + k / 3) * w * 3 + i % w * 3 + k % 3);
    let mut z: Vec<f32> = (0..w * h)
        .into_par_iter()
        .map(|i| {
            if sea[i] {
                return 0.0;
            }
            let crown = cells(i).map(|k| trees[k]).sum::<f32>() / 9.0;
            let built = cells(i).filter(|&k| cover[k] == 50.0).count() as f32 / 9.0;
            surface[i] - 0.4 * crown - 2.0 * built
        })
        .collect();
    for _ in 0..4 {
        z = (0..w * h)
            .into_par_iter()
            .map(|i| {
                let (x, y) = (i % w, i / w);
                let (mut s, mut n) = (0.0, 0.0);
                for (dy, wy) in [(0, 1.0), (1, 2.0), (2, 1.0)] {
                    for (dx, wx) in [(0, 1.0), (1, 2.0), (2, 1.0)] {
                        let (u, v) = (x + dx, y + dy);
                        if u >= 1 && v >= 1 && u <= w && v <= h {
                            s += z[(v - 1) * w + u - 1] * wx * wy;
                            n += wx * wy;
                        }
                    }
                }
                s / n
            })
            .collect();
    }
    z
}

/// Rating from `ml/model.json`: rule plus trees, then the curve to 0..=255.
#[derive(serde::Deserialize)]
pub struct Model {
    names: Vec<String>,
    /// Weight per feature (order of `feat`) and base value.
    rule: [f32; feat::COUNT],
    rule_base: f32,
    /// Prediction of the trees → contribution: `(sum − middle) · weight`.
    tree_mid: f32,
    tree_weight: f32,
    /// Root per tree; then per node feature (−1 = leaf), threshold or leaf value, and children.
    roots: Vec<u32>,
    feature: Vec<i16>,
    value: Vec<f32>,
    left: Vec<u32>,
    right: Vec<u32>,
    /// Support points (raw value, output), ascending.
    curve: Vec<(f32, f32)>,
}

impl Model {
    pub fn load(path: &Path) -> Res<Model> {
        let m: Model = serde_json::from_slice(&std::fs::read(path)?)?;
        if m.names != X_NAMES || m.curve.len() < 2 {
            return Err(format!("{} does not match the features, retrain", path.display()).into());
        }
        Ok(m)
    }

    /// Finished beauty.
    pub fn beauty(&self, s: &Sample) -> u8 {
        let raw = self.raw(s);
        let i = self.curve.partition_point(|c| c.0 <= raw).clamp(1, self.curve.len() - 1);
        let ((x0, y0), (x1, y1)) = (self.curve[i - 1], self.curve[i]);
        (y0 + (raw - x0) / (x1 - x0) * (y1 - y0)).clamp(0.0, 255.0).round() as u8
    }

    /// Raw value before the curve.
    pub fn raw(&self, s: &Sample) -> f32 {
        let rule: f32 = s.feat.iter().zip(&self.rule).map(|(&f, w)| f as f32 / 255.0 * w).sum();
        let trees: f32 = self.roots.iter().map(|&r| {
            let mut i = r as usize;
            while self.feature[i] >= 0 {
                i = if s.x[self.feature[i] as usize] <= self.value[i] { self.left[i] } else { self.right[i] } as usize;
            }
            self.value[i]
        }).sum();
        self.rule_base + rule + (trees - self.tree_mid) * self.tree_weight
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn tags(t: &[(&str, &str)]) -> Tags {
        t.iter().map(|&(k, v)| (k.into(), v.into())).collect()
    }

    #[test]
    fn tags_paint_the_right_layers() {
        let of = |t: &[(&str, &str)]| classify(&tags(t));
        assert_eq!(of(&[("natural", "water")]), [(How::Area(L::Water), 100)]);
        assert_eq!(of(&[("building", "yes"), ("building:levels", "4")]), [(How::Building, 13)]);
        assert_eq!(of(&[("highway", "primary"), ("maxspeed", "50")]), [(How::Noise, 1000)]);
        assert_eq!(of(&[("highway", "primary"), ("maxspeed", "30 mph")]), [(How::Noise, 921)]);
        assert!(of(&[("highway", "primary"), ("tunnel", "yes")]).is_empty());
        assert!(of(&[("historic", "memorial"), ("memorial", "stolperstein")]).is_empty());
    }

    /// The same points as evaluated in Python (`ml/train.py --final` writes both files).
    #[test]
    fn matches_python() {
        let dir = Path::new(env!("CARGO_MANIFEST_DIR")).join("../ml");
        let m = Model::load(&dir.join("model.json")).unwrap();
        type Row = (Vec<f32>, Vec<u8>, f32, u8);
        let rows: Vec<Row> = serde_json::from_slice(&std::fs::read(dir.join("points.json")).unwrap()).unwrap();
        assert!(rows.len() >= 20);
        for (x, f, raw, out) in rows {
            let s = Sample { x: x.try_into().unwrap(), feat: f.try_into().unwrap() };
            assert!((m.raw(&s) - raw).abs() < 2e-4, "{} {raw}", m.raw(&s));
            assert!(m.beauty(&s).abs_diff(out) <= 1);
        }
    }
}
