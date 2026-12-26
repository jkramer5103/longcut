//! Builds `search.bin` from OSM: places, streets with house numbers, squares and points by category.
//! House numbers may also come from a `.tsv` address list (`tools/addresses.py`), more places from a
//! `.places.tsv` list (`tools/places.py`); where both know a place, OSM wins.

use crate::osm::{Bbox, Osm, Tags, tag};
use rayon::prelude::*;
use std::collections::{BTreeMap, HashMap, HashSet};
use std::path::PathBuf;
use std::sync::LazyLock;
use longcut_core::format::{self, Node};
use longcut_core::search::{Entry, House, Info, NONE, Raw, WHEELCHAIR, house_number, index_words, is_core, kind, words};

/// Municipalities at the edge reach beyond the extract; their boundaries must be closed.
const PAD: f64 = 0.12;
const NAMES: &[&str] = &[
    "name", "name:de", "name:en", "name:es", "name:ca", "name:val", "official_name", "alt_name", "old_name",
    "short_name", "loc_name",
];
const ROADS: &[&str] = &[
    "motorway", "trunk", "primary", "secondary", "tertiary", "unclassified", "residential", "living_street",
    "pedestrian", "service", "track", "path", "footway", "cycleway", "bridleway", "steps", "road", "busway",
];

/// Category, base importance and whether the point is useful even without a name.
fn classify(t: &Tags) -> Option<(&'static str, u8, bool)> {
    let is = |k: &str, v: &str| tag(t, k).is_some_and(|x| x.split(';').any(|x| x == v));
    let any = |k: &str, vs: &[&str]| vs.iter().any(|v| is(k, v));
    if tag(t, "access").is_some_and(|a| a == "private") && !any("leisure", &["marina", "golf_course"]) {
        return None;
    }
    // Unnamed parking lots only if anyone may use them; bays at the curb are no destinations.
    let parking = is("amenity", "parking");
    if parking && tag(t, "name").is_none()
        && (any("access", &["no", "permit", "residents", "customers", "delivery"]) || any("parking", &["street_side", "lane"]))
    {
        return None;
    }
    let gone = ["disused", "abandoned", "demolished", "removed"];
    if gone.iter().any(|k| tag(t, k) == Some("yes")) {
        return None;
    }
    Some(match () {
        _ if any("place", &["island", "islet"]) => ("island", 90, false),
        _ if is("place", "square") => ("square", 95, false),
        _ if any("railway", &["station", "halt"]) && !is("station", "miniature") => {
            let main = tag(t, "name").is_some_and(|n| n.contains("Hbf") || n.contains("Hauptbahnhof"));
            ("station", if main { 210 } else { 130 }, false)
        }
        _ if is("amenity", "bus_station") => ("station", 110, false),
        _ if is("public_transport", "station") && !is("amenity", "ferry_terminal") => ("station", 100, false),
        _ if is("railway", "tram_stop") || is("highway", "bus_stop") => ("stop", 40, false),
        _ if is("amenity", "ferry_terminal") => ("ferry", 80, true),
        _ if is("aeroway", "aerodrome") => ("airport", 110, false),
        _ if is("leisure", "bathing_place") || any("natural", &["beach"]) || is("leisure", "beach_resort") => ("beach", 100, true),
        _ if any("natural", &["bay"]) => ("bay", 80, false),
        _ if is("tourism", "viewpoint") => ("viewpoint", 70, true),
        _ if any("natural", &["peak", "hill"]) => ("peak", 80, false),
        _ if any("leisure", &["marina"]) || is("harbour", "yes") || any("industrial", &["port"]) || is("landuse", "harbour") => ("harbour", 100, false),
        _ if any("tourism", &["museum"]) => ("museum", 110, false),
        _ if is("tourism", "gallery") => ("gallery", 60, false),
        _ if any("tourism", &["zoo", "aquarium"]) => ("zoo", 120, false),
        _ if is("tourism", "theme_park") || is("leisure", "water_park") => ("theme_park", 110, false),
        _ if any("historic", &["castle", "fort", "fortress", "citywalls", "manor"]) => ("castle", 100, false),
        _ if is("man_made", "lighthouse") => ("lighthouse", 100, true),
        _ if any("amenity", &["place_of_worship"]) || any("building", &["church", "chapel", "cathedral"]) => {
            if is("religion", "muslim") { ("mosque", 60, false) }
            else if is("religion", "jewish") { ("synagogue", 70, false) }
            else { ("church", 70, false) }
        }
        _ if is("amenity", "townhall") => ("townhall", 130, false),
        _ if is("amenity", "hospital") || is("healthcare", "hospital") => ("hospital", 130, false),
        _ if is("amenity", "pharmacy") => ("pharmacy", 50, true),
        _ if any("amenity", &["doctors", "dentist", "clinic"]) => ("doctor", 40, false),
        _ if any("amenity", &["cafe"]) => ("cafe", 50, false),
        _ if is("amenity", "ice_cream") || is("shop", "ice_cream") => ("ice_cream", 45, false),
        _ if any("amenity", &["restaurant", "food_court"]) => ("restaurant", 50, false),
        _ if is("amenity", "fast_food") => ("fast_food", 40, false),
        _ if any("amenity", &["bar", "pub", "biergarten", "nightclub"]) => ("bar", 45, false),
        _ if is("amenity", "toilets") => ("toilets", 30, true),
        _ if any("amenity", &["drinking_water", "water_point"]) || (is("amenity", "fountain") && is("drinking_water", "yes")) => ("drinking_water", 30, true),
        _ if is("amenity", "fountain") => ("fountain", 40, false),
        _ if any("amenity", &["theatre", "arts_centre", "concert_hall"]) => ("theatre", 100, false),
        _ if is("amenity", "cinema") => ("cinema", 70, false),
        _ if is("amenity", "library") => ("library", 60, false),
        _ if is("amenity", "marketplace") => ("market", 70, false),
        _ if is("amenity", "police") => ("police", 60, false),
        _ if is("amenity", "post_office") => ("post", 45, true),
        _ if any("amenity", &["bank", "atm", "bureau_de_change"]) => ("bank", 30, true),
        _ if is("amenity", "fuel") => ("fuel", 40, true),
        _ if is("amenity", "charging_station") => ("charging", 25, true),
        _ if parking => ("parking", 20, true),
        _ if any("amenity", &["school", "language_school", "music_school"]) => ("school", 50, false),
        _ if any("amenity", &["university", "college"]) => ("university", 90, false),
        _ if is("amenity", "kindergarten") => ("kindergarten", 30, false),
        _ if any("diplomatic", &["embassy", "consulate"]) || is("office", "diplomatic") => ("embassy", 50, false),
        _ if is("amenity", "bicycle_rental") => ("bike_rental", 35, true),
        _ if any("shop", &["supermarket"]) => ("supermarket", 55, true),
        _ if any("shop", &["bakery", "pastry"]) => ("bakery", 45, true),
        _ if is("shop", "bicycle") => ("bike_shop", 45, false),
        _ if is("shop", "mall") => ("mall", 110, false),
        _ if is("tourism", "hostel") => ("hostel", 50, false),
        _ if any("tourism", &["hotel", "guest_house", "motel", "apartment"]) => ("hotel", 50, false),
        _ if any("tourism", &["camp_site", "caravan_site"]) => ("campsite", 60, false),
        _ if is("tourism", "information") && any("information", &["office", "visitor_centre"]) => ("tourist_info", 80, true),
        _ if any("tourism", &["picnic_site"]) => ("picnic", 40, true),
        _ if any("man_made", &["tower", "communications_tower"]) => ("tower", 70, false),
        _ if any("historic", &["ruins", "archaeological_site"]) => ("ruins", 60, false),
        _ if any("historic", &["monument", "memorial"]) => ("monument", if is("historic", "monument") { 70 } else { 25 }, false),
        _ if is("tourism", "artwork") => ("art", 25, false),
        _ if any("natural", &["cave_entrance"]) => ("cave", 70, false),
        _ if any("natural", &["cape"]) => ("cape", 80, false),
        _ if any("natural", &["spring"]) => ("spring", 45, false),
        _ if is("waterway", "waterfall") => ("waterfall", 70, false),
        _ if any("leisure", &["nature_reserve"]) || is("boundary", "national_park") || is("boundary", "protected_area") => ("nature_reserve", 90, false),
        _ if any("leisure", &["park", "garden"]) => ("park", 70, false),
        _ if any("leisure", &["playground"]) => ("playground", 25, true),
        _ if any("leisure", &["swimming_pool", "swimming_area"]) || is("amenity", "public_bath") => ("swimming", 60, false),
        _ if any("leisure", &["stadium"]) => ("sports", 100, false),
        _ if any("leisure", &["sports_centre", "pitch", "fitness_centre", "sports_hall"]) => ("sports", 45, false),
        _ if is("leisure", "golf_course") => ("golf", 60, false),
        _ if is("landuse", "cemetery") || is("amenity", "grave_yard") => ("cemetery", 65, false),
        _ if any("natural", &["water"]) || is("landuse", "reservoir") => ("water", 70, false),
        _ if is("man_made", "bridge") => ("bridge", 60, false),
        _ if tag(t, "shop").is_some_and(|v| !["vacant", "no"].contains(&v)) => ("shop", 30, false),
        _ if is("tourism", "attraction") => ("attraction", 90, false),
        _ if any("natural", &["wood", "cliff", "heath", "arch", "valley", "rock", "stone", "wetland", "dune"])
            || tag(t, "historic").is_some_and(|v| v != "no")
            || any("landuse", &["forest", "allotments", "recreation_ground"])
            || any("leisure", &["common", "dog_park", "slipway"]) => ("poi", 40, false),
        _ if tag(t, "amenity").is_some_and(|v| !["parking_space", "bench", "waste_basket", "recycling", "bicycle_parking", "vending_machine", "post_box", "hunting_stand", "parking_entrance", "telephone"].contains(&v))
            || ["office", "craft", "healthcare"].iter().any(|k| tag(t, k).is_some())
            || tag(t, "tourism").is_some_and(|v| v != "information" || tag(t, "name").is_some())
            || tag(t, "leisure").is_some() => ("poi", 25, false),
        _ => return None,
    })
}

/// Importance of a place from type and population.
fn place_rank(t: &Tags) -> Option<u8> {
    let base = match tag(t, "place")? {
        "city" => 245,
        "town" => 205,
        "village" => 175,
        "suburb" => 170,
        "borough" => 165,
        "quarter" => 140,
        "hamlet" => 120,
        "neighbourhood" => 115,
        "isolated_dwelling" | "locality" | "farm" => 60,
        _ => return None,
    };
    let people: f64 = tag(t, "population").and_then(|p| p.parse().ok()).unwrap_or(0.0);
    Some(base + (people.max(1.0).log10() * 1.6) as u8)
}

/// OSM keys whose value serves as the type of a place, in this order.
const SUBS: &[&str] = &[
    "amenity", "shop", "tourism", "leisure", "office", "craft", "healthcare", "historic", "natural", "man_made",
    "railway", "public_transport", "highway", "aeroway", "waterway", "boundary", "landuse", "place",
];

#[derive(Default, Clone, PartialEq, Debug)]
struct Detail {
    sub: String,
    addr: String,
    brand: String,
    hours: String,
    phone: String,
    web: String,
    wheelchair: u8,
}
impl Detail {
    fn of(t: &Tags) -> Detail {
        let first = |keys: &[&str]| {
            keys.iter().filter_map(|k| tag(t, k)).map(str::trim).find(|v| !v.is_empty()).unwrap_or("")
        };
        // Several numbers or addresses: the first is enough.
        let one = |keys: &[&str]| first(keys).split(';').next().unwrap_or("").trim().to_string();
        let short = |s: &str, max: usize| if s.len() > max { String::new() } else { s.to_string() };
        let sub = SUBS.iter().find_map(|k| tag(t, k).map(|v| format!("{k}={}", v.split(';').next().unwrap_or(v))));
        let street = first(&["addr:street", "addr:place"]);
        let mut addr = format!("{street} {}", first(&["addr:housenumber"])).trim().to_string();
        let town = format!("{} {}", first(&["addr:postcode"]), first(&["addr:city"])).trim().to_string();
        if street.is_empty() {
            addr.clear();
        } else if !town.is_empty() {
            addr = format!("{addr}, {town}");
        }
        let web = one(&["website", "contact:website", "url"]);
        let web = if web.starts_with("https://") || web.starts_with("http://") { short(&web, 300) } else { String::new() };
        Detail {
            sub: sub.unwrap_or_default(),
            addr: short(&addr, 200),
            brand: short(first(&["brand"]), 100),
            // Truncated would be wrong, so rather none.
            hours: short(first(&["opening_hours"]), 255),
            phone: short(&one(&["phone", "contact:phone"]), 40),
            web,
            wheelchair: WHEELCHAIR.iter().position(|w| *w == first(&["wheelchair"])).unwrap_or(0) as u8,
        }
    }
    /// Fills gaps from the duplicate (point and building of the same shop).
    fn fill(&mut self, other: &Detail) {
        if self.sub != other.sub {
            return;
        }
        for (a, b) in [
            (&mut self.addr, &other.addr), (&mut self.brand, &other.brand), (&mut self.hours, &other.hours),
            (&mut self.phone, &other.phone), (&mut self.web, &other.web),
        ] {
            if a.is_empty() {
                a.clone_from(b);
            }
        }
        if self.wheelchair == 0 {
            self.wheelchair = other.wheelchair;
        }
    }
}

fn names(t: &Tags) -> Vec<&str> {
    let mut v: Vec<&str> = NAMES.iter().filter_map(|k| tag(t, k)).flat_map(|n| n.split(';')).map(str::trim).collect();
    v.retain(|n| !n.is_empty());
    v
}

struct Area {
    level: u8,
    entry: u32,
    /// South, west, north, east.
    bbox: [i32; 4],
    edges: Vec<(Node, Node)>,
}
impl Area {
    /// Even-odd rule; the order of the boundary pieces does not matter here.
    fn contains(&self, p: Node) -> bool {
        let [s, w, n, e] = self.bbox;
        if p.lat < s || p.lat > n || p.lon < w || p.lon > e {
            return false;
        }
        self.edges.iter().filter(|(a, b)| {
            (a.lat > p.lat) != (b.lat > p.lat)
                && (p.lon as f64)
                    < a.lon as f64
                        + (b.lon - a.lon) as f64 * (p.lat as i64 - a.lat as i64) as f64 / (b.lat as i64 - a.lat as i64) as f64
        }).count() % 2 == 1
    }
}

fn metres(a: Node, b: Node) -> f64 {
    let k = 0.011_119_5;
    let x = (a.lon as f64 - b.lon as f64) * k * (a.lat as f64 / 1e7).to_radians().cos();
    x.hypot((a.lat as f64 - b.lat as f64) * k)
}
/// Grid cell of about 220 × 130–170 m for the neighborhood search.
fn cell(p: Node) -> (i32, i32) {
    (p.lat.div_euclid(20_000), p.lon.div_euclid(20_000))
}
fn around(c: (i32, i32)) -> impl Iterator<Item = (i32, i32)> {
    (-1..=1).flat_map(move |y| (-1..=1).map(move |x| (c.0 + y, c.1 + x)))
}

/// Unites everything that has points in neighboring cells; returns the group number per part.
fn cluster(parts: &[&[Node]]) -> Vec<usize> {
    let mut root: Vec<usize> = (0..parts.len()).collect();
    fn find(r: &mut [usize], mut i: usize) -> usize {
        while r[i] != i {
            r[i] = r[r[i]];
            i = r[i];
        }
        i
    }
    let mut cells: HashMap<(i32, i32), usize> = HashMap::new();
    for (i, p) in parts.iter().enumerate() {
        for &q in *p {
            cells.entry(cell(q)).or_insert(i);
            for c in around(cell(q)) {
                if let Some(&j) = cells.get(&c) {
                    let (a, b) = (find(&mut root, i), find(&mut root, j));
                    root[a.max(b)] = a.min(b);
                }
            }
        }
    }
    (0..parts.len()).map(|i| find(&mut root, i)).collect()
}

/// Name without generic and filler words: "Calle del Mar" = "Carrer de la Mar".
fn key(name: &str) -> String {
    let all = words(name);
    let core: Vec<&str> = all.iter().filter(|w| is_core(w)).map(|w| &**w).collect();
    if core.is_empty() { all.join(" ") } else { core.join(" ") }
}

fn house_numbers(s: &str) -> Vec<(u16, u8)> {
    // "12-14", "12;14", "7 A"
    let s: String = s.to_lowercase().chars().filter(|c| !c.is_whitespace()).collect();
    s.split([';', ',', '-', '/', '+', '–']).filter_map(house_number).filter(|n| n.0 > 0).collect()
}

/// One line of an address list: `lat lon number unit street`, separated by tabs; the unit may be empty.
fn listed(line: &str) -> Option<(Node, &str, (u16, u8))> {
    let mut f = line.split('\t');
    let mut coord = || f.next()?.parse::<f64>().ok().filter(|v| v.abs() <= 180.0).map(|v| (v * 1e7).round() as i32);
    let at = Node { lat: coord()?, lon: coord()? };
    let num = house_number(&format!("{}{}", f.next()?, f.next()?)).filter(|n| n.0 > 0)?;
    let street = f.next().filter(|s| !s.is_empty())?;
    Some((at, street, num))
}

/// One line of a place list: `lat lon key=value name phone website address brand`, separated by tabs; the last
/// four may be empty. Comes back as the tags OSM would use.
fn listed_place(line: &str) -> Option<(Node, Tags)> {
    let f: Vec<&str> = line.split('\t').collect();
    let [lat, lon, kind, name, phone, web, address, brand] = f[..] else { return None };
    let coord = |v: &str| v.parse::<f64>().ok().filter(|v| v.abs() <= 180.0).map(|v| (v * 1e7).round() as i32);
    let at = Node { lat: coord(lat)?, lon: coord(lon)? };
    let kind = kind.split_once('=')?;
    let tags = [kind, ("name", name), ("phone", phone), ("website", web), ("addr:street", address), ("brand", brand)];
    (!name.is_empty()).then(|| (at, tags.iter().filter(|t| !t.1.is_empty()).map(|&(k, v)| (k.into(), v.into())).collect()))
}

/// A category or named point before merging.
struct Spot<'a> {
    at: Node,
    kind: u8,
    rank: u8,
    names: Vec<&'a str>,
    place: u32,
    detail: Detail,
}

/// Words that say what a business is, not which one.
static GENERIC: LazyLock<HashSet<String>> = LazyLock::new(|| {
    words(
        "restaurante restaurant ristorante bar cafe cafeteria cerveceria pizzeria gastrobar tapas grill bistro farmacia \
        pharmacy apotheke peluqueria perruqueria friseur salon supermercado supermercados supermarket hotel hostal tienda \
        shop store taller talleres panaderia bakery estacion servicio gasolinera tankstelle station clinica centro the and",
    )
    .into_iter()
    .collect()
});

/// The words that tell one business from another, in one spelling: without generic words and the town's name.
fn core_name(name: &str, town: &HashSet<String>) -> Vec<String> {
    // The first of the equivalent spellings stands for all of them.
    let all: Vec<String> = words(name).iter().filter_map(|w| index_words(w).into_iter().next()).collect();
    let mut core: Vec<String> = all.iter().filter(|w| is_core(w) && !GENERIC.contains(*w) && !town.contains(*w)).cloned().collect();
    if core.is_empty() {
        core = all;
    }
    core.sort();
    core.dedup();
    core
}

/// Kinds under which the two sources may file the same business.
fn same_trade(a: &str, b: &str) -> bool {
    let family = |k| match k {
        "restaurant" | "cafe" | "bar" | "fast_food" | "ice_cream" => "food",
        "shop" | "supermarket" | "bakery" | "mall" | "market" | "bike_shop" | "poi" => "shop",
        k => k,
    };
    family(a) == family(b) || (a == "bakery" && family(b) == "food") || (b == "bakery" && family(a) == "food")
}

/// Adds the listed places that are not there yet. A duplicate only fills an empty phone, website and address.
fn merge<'a>(kept: &mut Vec<(&'a Spot<'a>, Detail)>, rows: &'a [Spot<'a>], town: impl Fn(u32) -> HashSet<String>) {
    // Cells of at least 260 m × 440 m.
    let grid = |p: Node| (p.lat.div_euclid(40_000), p.lon.div_euclid(40_000));
    let mut cells: HashMap<(i32, i32), Vec<usize>> = HashMap::new();
    for (i, (s, _)) in kept.iter().enumerate() {
        cells.entry(grid(s.at)).or_default().push(i);
    }
    let digits = |p: &str| {
        let d: Vec<char> = p.chars().filter(char::is_ascii_digit).collect();
        d[d.len().saturating_sub(9)..].iter().collect::<String>()
    };
    // The row that says most comes first and stays.
    let mut order: Vec<&Spot> = rows.iter().collect();
    order.sort_by_key(|s| {
        let d = &s.detail;
        let said = [&d.phone, &d.web, &d.addr].iter().filter(|v| !v.is_empty()).count();
        (std::cmp::Reverse(said), s.at.lat, s.at.lon, s.names.first().copied())
    });
    for row in order {
        let kind = longcut_core::search::KINDS[row.kind as usize].0;
        let ignore = town(row.place);
        let own = core_name(row.names.first().unwrap_or(&""), &ignore);
        let phone = digits(&row.detail.phone);
        // Some(true): surely the same, so its contact details may be taken over.
        let twin = |i: usize| -> Option<(usize, bool)> {
            let (other, detail) = &kept[i];
            let theirs = longcut_core::search::KINDS[other.kind as usize].0;
            let far = metres(other.at, row.at);
            let near = far < if matches!(kind, "hotel" | "campsite" | "mall" | "supermarket") { 300.0 } else { 150.0 };
            // A hotel or a mall has no second branch round the corner, and their points are often a kilometre off.
            let alone = matches!(kind, "hotel" | "campsite" | "mall");
            if !(near || alone && far < 1500.0) || !same_trade(kind, theirs) {
                return None;
            }
            if near && phone.len() >= 7 && phone == digits(&detail.phone) {
                return Some((i, true));
            }
            let mut sure = None;
            for name in &other.names {
                let name = core_name(name, &ignore);
                if !near && name.len().min(own.len()) < 2 {
                    continue;
                }
                if name == own || name.concat() == own.concat() {
                    return Some((i, true));
                }
                if !name.is_empty() && (name.iter().all(|w| own.contains(w)) || own.iter().all(|w| name.contains(w))) {
                    sure = Some((i, false));
                }
            }
            // Two filling stations side by side are one; so is an unnamed point right there.
            sure.or_else(|| (kind == theirs && (kind == "fuel" && far < 100.0 || other.names.is_empty() && far < 50.0)).then_some((i, false)))
        };
        // As many rings of cells as the reach above needs.
        let (y, x) = grid(row.at);
        let r = if matches!(kind, "hotel" | "campsite" | "mall") { 6 } else { 2 };
        let found = (y - r..=y + r)
            .flat_map(|y| (x - r..=x + r).map(move |x| (y, x)))
            .filter_map(|c| cells.get(&c))
            .flatten()
            .filter_map(|&i| twin(i))
            .max_by_key(|t| t.1);
        match found {
            Some((i, true)) => {
                let d = &mut kept[i].1;
                for (a, b) in [(&mut d.phone, &row.detail.phone), (&mut d.web, &row.detail.web), (&mut d.addr, &row.detail.addr)] {
                    if a.is_empty() {
                        a.clone_from(b);
                    }
                }
            }
            Some(_) => {}
            None => {
                cells.entry(grid(row.at)).or_default().push(kept.len());
                kept.push((row, row.detail.clone()));
            }
        }
    }
}

struct Place {
    at: Node,
    entry: u32,
    rank: u8,
    municipality: u32,
}

#[derive(Default)]
struct Builder {
    raw: format::Raw,
    out: Raw,
    known: HashMap<String, u32>,
}
impl Builder {
    fn string(&mut self, s: &str) -> u32 {
        if let Some(&at) = self.known.get(s) {
            return at;
        }
        let at = self.raw.add_string(s);
        self.known.insert(s.into(), at);
        at
    }
    fn push(&mut self, kind: u8, rank: u8, at: Node, names: &[&str]) -> u32 {
        let id = self.out.entries.len() as u32;
        let need = |n: &&str| words(n).iter().filter(|w| is_core(w)).count().clamp(1, 255) as u8;
        let name = self.string(names.first().unwrap_or(&""));
        self.out.entries.push(Entry {
            lat: at.lat,
            lon: at.lon,
            name,
            place: NONE,
            points: self.out.points.len() as u32,
            houses: self.out.houses.len() as u32,
            kind,
            rank,
            words: names.iter().map(need).min().unwrap_or(1),
            ..Entry::default()
        });
        for n in names {
            for w in index_words(n) {
                self.out.words.entry(w).or_default().push(id);
            }
        }
        id
    }
}

pub fn build(files: &[PathBuf], bbox: Bbox) -> Result<Vec<u8>, Box<dyn std::error::Error>> {
    let admin = |t: &Tags| {
        tag(t, "boundary") == Some("administrative")
            && tag(t, "admin_level").is_some_and(|l| ["4", "8", "9", "10", "11"].contains(&l))
    };
    let useful = |t: &Tags| {
        tag(t, "addr:housenumber").is_some() || (tag(t, "place").is_some() && tag(t, "name").is_some()) || classify(t).is_some()
    };
    let wide = [bbox[0] - PAD, bbox[1] - PAD, bbox[2] + PAD, bbox[3] + PAD];
    let (lists, files): (Vec<PathBuf>, Vec<PathBuf>) = files.iter().cloned().partition(|f| f.extension().is_some_and(|x| x == "tsv"));
    let (place_lists, lists): (Vec<PathBuf>, Vec<PathBuf>) =
        lists.into_iter().partition(|f| f.to_string_lossy().ends_with(".places.tsv"));
    let osm = Osm::read(
        &files,
        wide,
        useful,
        |t| (tag(t, "highway").is_some() && tag(t, "name").is_some()) || tag(t, "addr:interpolation").is_some() || useful(t),
        |t| admin(t) || (tag(t, "type").is_some_and(|v| v == "multipolygon" || v == "boundary") && useful(t)),
    )?;
    let [s, w, n, e] = bbox.map(|v| (v * 1e7) as i32);
    let inside = |p: Node| p.lat >= s && p.lat <= n && p.lon >= w && p.lon <= e;
    let mut b = Builder::default();

    // 1. Places: nodes, then boundaries they are assigned to.
    let mut places: Vec<Place> = vec![];
    for (_, at, t) in &osm.nodes {
        if let (Some(rank), true) = (place_rank(t), inside(*at)) {
            let entry = b.push(kind("place"), rank, *at, &names(t));
            places.push(Place { at: *at, entry, rank, municipality: NONE });
        }
    }
    let mut areas: Vec<Area> = vec![];
    for r in osm.rels.iter().filter(|r| admin(&r.tags)) {
        let mut edges = vec![];
        let mut whole = true;
        for (id, role) in &r.ways {
            if !["outer", "inner", ""].contains(&&**role) {
                continue;
            }
            let Some(way) = osm.way(*id) else { whole = false; continue };
            let line: Vec<_> = way.refs.iter().filter_map(|r| osm.coord(*r)).collect();
            whole &= line.len() == way.refs.len();
            edges.extend(line.windows(2).map(|p| (p[0], p[1])));
        }
        let level: u8 = tag(&r.tags, "admin_level").and_then(|l| l.parse().ok()).unwrap_or(0);
        let own = names(&r.tags);
        // Hamburg is also a state (4); Neuwerk lies outside, so tolerate open edges there.
        if edges.is_empty() || own.is_empty() || (!whole && !(level == 4 && own[0] == "Hamburg")) || (level == 4 && own[0] != "Hamburg") {
            continue;
        }
        let bbox = edges.iter().fold([i32::MAX, i32::MAX, i32::MIN, i32::MIN], |[s, w, n, e], (p, _)| {
            [s.min(p.lat), w.min(p.lon), n.max(p.lat), e.max(p.lon)]
        });
        let mut a = Area { level, entry: NONE, bbox, edges };
        let mid = Node { lat: ((bbox[0] as i64 + bbox[2] as i64) / 2) as i32, lon: ((bbox[1] as i64 + bbox[3] as i64) / 2) as i32 };
        let keys: Vec<String> = own.iter().map(|n| words(n).join(" ")).collect();
        let node = places
            .iter()
            .filter(|p| p.rank >= 100 && a.contains(p.at) && keys.contains(&words(b.raw_name(p.entry)).join(" ")))
            .max_by_key(|p| p.rank);
        a.entry = match node {
            Some(p) => p.entry,
            None if inside(mid) => b.push(kind("place"), if level == 8 { 180 } else { 150 }, mid, &own),
            None => {
                // Only needed as an addition ("… municipality"), the center lies outside.
                b.push(kind("place"), 100, mid, &own)
            }
        };
        areas.push(a);
    }
    areas.sort_by_key(|a| a.level);
    let municipality = |p: Node| areas.iter().filter(|a| a.level <= 8 && a.contains(p)).map(|a| a.entry).next_back().unwrap_or(NONE);
    for a in &areas {
        let at = { let e = &b.out.entries[a.entry as usize]; Node { lat: e.lat, lon: e.lon } };
        let up = areas.iter().filter(|o| o.level < a.level && o.entry != a.entry && o.contains(at)).map(|o| o.entry).next_back();
        b.out.entries[a.entry as usize].place = up.unwrap_or(NONE);
    }
    for p in &mut places {
        p.municipality = municipality(p.at);
        if b.out.entries[p.entry as usize].place == NONE && p.municipality != p.entry {
            b.out.entries[p.entry as usize].place = p.municipality;
        }
    }
    let mut place_cells: HashMap<(i32, i32), Vec<usize>> = HashMap::new();
    let big = |p: Node| (p.lat.div_euclid(200_000), p.lon.div_euclid(200_000));
    for (i, p) in places.iter().enumerate().filter(|(_, p)| p.rank >= 100) {
        place_cells.entry(big(p.at)).or_default().push(i);
    }
    // Finest place: quarter boundary, else the nearest district node of the same municipality.
    let place_of = |p: Node| -> u32 {
        let within = areas.iter().filter(|a| a.contains(p)).max_by_key(|a| a.level);
        if let Some(a) = within.filter(|a| a.level > 8) {
            return a.entry;
        }
        let town = within.map_or(NONE, |a| a.entry);
        around(big(p))
            .filter_map(|c| place_cells.get(&c))
            .flatten()
            .map(|&i| &places[i])
            .filter(|q| q.municipality == town || town == NONE)
            // Larger places reach farther: core of a municipality up to about 2.5 km, settlement 700 m.
            .map(|q| (metres(p, q.at) / if q.rank >= 175 { 2500.0 } else if q.rank >= 135 { 1200.0 } else { 700.0 }, q.entry))
            .filter(|(d, _)| *d <= 1.0)
            .min_by(|a, b| a.0.total_cmp(&b.0))
            .map_or(town, |(_, e)| e)
    };

    // 2. Streets: pieces of the same name in the same municipality that come close become one.
    struct Piece<'a> { names: Vec<&'a str>, line: Vec<Node>, class: usize, town: u32 }
    let pieces: Vec<Piece> = osm
        .ways
        .par_iter()
        .filter_map(|way| {
            let class = ROADS.iter().position(|r| tag(&way.tags, "highway").is_some_and(|h| h.trim_end_matches("_link") == *r))?;
            let line: Vec<Node> = way.refs.iter().filter_map(|r| osm.coord(*r)).filter(|p| inside(*p)).collect();
            let names = names(&way.tags);
            (!line.is_empty() && tag(&way.tags, "name").is_some()).then(|| Piece { names, town: municipality(line[line.len() / 2]), line, class })
        })
        .collect();
    let mut groups: BTreeMap<(u32, String), Vec<usize>> = BTreeMap::new();
    for (i, p) in pieces.iter().enumerate() {
        groups.entry((p.town, key(p.names[0]))).or_default().push(i);
    }
    // Who wins for the same street and number: 0 = mapped in OSM, 1 = address list, 2 = interpolated in OSM.
    struct Address { at: Node, street: String, num: (u16, u8), from: u8 }
    let point = |refs: &[i64]| -> Option<Node> {
        let line: Vec<Node> = refs.iter().filter_map(|r| osm.coord(*r)).collect();
        middle(&line)
    };
    let mut addresses: Vec<Address> = vec![];
    let mut address = |at: Node, t: &Tags| {
        let street = tag(t, "addr:street").or(tag(t, "addr:place")).or(tag(t, "addr:suburb"));
        if let (Some(h), Some(street), true) = (tag(t, "addr:housenumber"), street, inside(at)) {
            addresses.extend(house_numbers(h).into_iter().map(|num| Address { at, street: street.into(), num, from: 0 }));
        }
    };
    let rel_point = |r: &crate::osm::Rel| {
        let line: Vec<Node> = r.ways.iter().filter(|w| &*w.1 != "inner").filter_map(|w| osm.way(w.0)).flat_map(|w| &w.refs).filter_map(|i| osm.coord(*i)).collect();
        middle(&line)
    };
    for (_, at, t) in &osm.nodes {
        address(*at, t);
    }
    for way in &osm.ways {
        if let Some(at) = point(&way.refs) {
            address(at, &way.tags);
        }
    }
    for r in &osm.rels {
        if let Some(at) = rel_point(r) {
            address(at, &r.tags);
        }
    }
    let ends: HashMap<i64, (&Tags, Node)> = osm.nodes.iter().filter(|n| tag(&n.2, "addr:housenumber").is_some()).map(|n| (n.0, (&n.2, n.1))).collect();
    let mut guessed = 0;
    for way in &osm.ways {
        let step = match tag(&way.tags, "addr:interpolation") {
            Some("odd" | "even") => 2,
            Some("all") => 1,
            _ => continue,
        };
        let known: Vec<_> = way.refs.iter().filter_map(|r| ends.get(r)).collect();
        for p in known.windows(2) {
            let num = |t| tag(t, "addr:housenumber").and_then(|h| house_numbers(h).first().copied());
            let (Some(a), Some(z), Some(street)) = (num(p[0].0), num(p[1].0), tag(p[0].0, "addr:street")) else { continue };
            let (lo, hi, from, to) = if a.0 < z.0 { (a.0, z.0, p[0].1, p[1].1) } else { (z.0, a.0, p[1].1, p[0].1) };
            for n in (lo + step..hi).step_by(step as usize) {
                let f = (n - lo) as f64 / (hi - lo) as f64;
                let at = Node { lat: from.lat + ((to.lat - from.lat) as f64 * f) as i32, lon: from.lon + ((to.lon - from.lon) as f64 * f) as i32 };
                if inside(at) {
                    addresses.push(Address { at, street: street.into(), num: (n, 0), from: 2 });
                    guessed += 1;
                }
            }
        }
    }

    // After OSM, so that a street known to both is named as in OSM.
    let mapped = addresses.len();
    for file in &lists {
        for (i, line) in std::fs::read_to_string(file)?.lines().enumerate() {
            let (at, street, num) = listed(line).ok_or_else(|| format!("{}:{}: not an address: {line}", file.display(), i + 1))?;
            if inside(at) {
                addresses.push(Address { at, street: street.into(), num, from: 1 });
            }
        }
    }

    struct Street { names: Vec<String>, points: Vec<Node>, class: usize, len: f64, houses: Vec<(Node, (u16, u8), u8)> }
    let mut streets: Vec<Street> = vec![];
    for list in groups.values() {
        let lines: Vec<&[Node]> = list.iter().map(|&i| &*pieces[i].line).collect();
        let mut merged: BTreeMap<usize, Street> = BTreeMap::new();
        for (root, &i) in cluster(&lines).into_iter().zip(list) {
            let p = &pieces[i];
            let s = merged.entry(root).or_insert(Street { names: vec![], points: vec![], class: p.class, len: 0.0, houses: vec![] });
            for n in &p.names {
                if !s.names.iter().any(|o| o == n) {
                    s.names.push((*n).into());
                }
            }
            s.class = s.class.min(p.class);
            s.len += p.line.windows(2).map(|w| metres(w[0], w[1])).sum::<f64>();
            sample(&p.line, &mut s.points);
        }
        streets.extend(merged.into_values());
    }
    // 3. House numbers to the nearest street of the same name; else it arises from the addresses themselves.
    let mut by_key: HashMap<String, Vec<usize>> = HashMap::new();
    for (i, s) in streets.iter().enumerate() {
        let mut keys: Vec<String> = s.names.iter().map(|n| key(n)).collect();
        keys.sort();
        keys.dedup();
        for k in keys {
            by_key.entry(k).or_default().push(i);
        }
    }
    let owners: Vec<Option<usize>> = addresses
        .par_iter()
        .map(|a| {
            let list = by_key.get(&key(&a.street))?;
            list.iter()
                .map(|&i| (streets[i].points.iter().map(|p| metres(*p, a.at)).fold(f64::MAX, f64::min), i))
                .min_by(|a, b| a.0.total_cmp(&b.0))
                .filter(|(d, _)| *d < 1000.0)
                .map(|(_, i)| i)
        })
        .collect();
    let mut lost: BTreeMap<String, Vec<usize>> = BTreeMap::new();
    for (i, o) in owners.iter().enumerate() {
        match o {
            Some(s) => streets[*s].houses.push((addresses[i].at, addresses[i].num, addresses[i].from)),
            None => lost.entry(key(&addresses[i].street)).or_default().push(i),
        }
    }
    let orphans: usize = lost.values().map(Vec::len).sum();
    for list in lost.values() {
        let points: Vec<[Node; 1]> = list.iter().map(|&i| [addresses[i].at]).collect();
        let parts: Vec<&[Node]> = points.iter().map(|p| &p[..]).collect();
        let roots = cluster(&parts);
        let mapped: HashSet<usize> = roots.iter().zip(list).filter(|(_, i)| addresses[**i].from != 1).map(|(r, _)| *r).collect();
        let mut merged: BTreeMap<(u32, usize), Street> = BTreeMap::new();
        for (root, &i) in roots.into_iter().zip(list) {
            let a = &addresses[i];
            // A list-only street is one per municipality: its houses lie scattered and would flood the results.
            let town = if mapped.contains(&root) { NONE } else { municipality(a.at) };
            let group = if town == NONE { (NONE, root) } else { (town, 0) };
            let s = merged.entry(group).or_insert(Street { names: vec![a.street.clone()], points: vec![], class: ROADS.len(), len: 0.0, houses: vec![] });
            s.points.push(a.at);
            s.houses.push((a.at, a.num, a.from));
        }
        streets.extend(merged.into_values());
    }
    eprintln!(
        "{} streets from {} pieces, {} addresses ({guessed} interpolated, {} listed, {orphans} without a matching street)",
        streets.len(), pieces.len(), addresses.len(), addresses.len() - mapped
    );

    let spots: Vec<(Node, u32)> = streets.par_iter().map(|s| {
        let at = middle_of_street(&s.points);
        (at, place_of(at))
    }).collect();
    for (s, (at, place)) in streets.iter_mut().zip(spots) {
        let class = [90, 90, 85, 75, 65, 50, 50, 55, 70, 30, 30, 25, 30, 40, 25, 35, 40, 30, 30][s.class];
        let rank = class + ((s.len / 50.0).max(1.0).log2() * 5.0).min(40.0) as u8;
        let names: Vec<&str> = s.names.iter().map(|n| &**n).collect();
        let id = b.push(kind("street"), rank, at, &names);
        b.out.entries[id as usize].place = place;
        b.out.points.extend(&s.points);
        s.houses.sort_by_key(|h| (h.1, h.2, h.0.lat, h.0.lon));
        s.houses.dedup_by_key(|h| h.1);
        b.out.houses.extend(s.houses.iter().map(|(p, (num, sfx), _)| House { lat: p.lat, lon: p.lon, num: *num, sfx: *sfx, _pad: 0 }));
    }

    // 4. Categories and named points.
    let spot = |at: Node, t: &'_ Tags, size: f64| -> Option<(Node, u8, u8)> {
        let (k, base, unnamed) = classify(t).filter(|_| inside(at))?;
        if !unnamed && tag(t, "name").is_none() && tag(t, "brand").is_none() {
            return None;
        }
        let fame = if tag(t, "wikipedia").is_some() { 60 } else if tag(t, "wikidata").is_some() { 30 } else { 0 };
        let named = if tag(t, "name").is_some() { 10 } else { 0 };
        let big = ((size / 100.0).max(1.0).log2() * 8.0).min(40.0) as u16;
        // Branches have Wikidata through the brand, not through the location.
        let fame = if tag(t, "brand").is_some() { 0 } else { fame };
        Some((at, kind(k), (base as u16 + fame + named + big).min(230) as u8))
    };
    fn all_names(t: &Tags) -> Vec<&str> {
        let mut v = if tag(t, "name").is_some() { names(t) } else { vec![] };
        v.extend(tag(t, "brand").filter(|b| !v.contains(b)));
        if tag(t, "railway") == Some("station") && v.iter().any(|n| n.contains("Hbf") || n.contains("Hauptbahnhof")) {
            v.extend(["Central Station", "Main Station", "Estación Central"]);
        }
        if tag(t, "amenity") == Some("bus_station") && !v.is_empty() {
            v.extend(["Bus Station", "Busbahnhof", "Estación de Autobuses", "Estació d'Autobusos"]);
        }
        v
    }
    let extent = |line: &[Node]| line.iter().map(|p| metres(line[0], *p)).fold(0.0, f64::max);
    let mut found: Vec<Spot> = osm.nodes.par_iter().filter_map(|(_, at, t)| {
        let (at, kind, rank) = spot(*at, t, 0.0)?;
        Some(Spot { at, kind, rank, names: all_names(t), place: place_of(at), detail: Detail::of(t) })
    }).collect();
    found.par_extend(osm.ways.par_iter().filter(|w| tag(&w.tags, "highway").is_none() || tag(&w.tags, "place").is_some()).filter_map(|w| {
        let line: Vec<Node> = w.refs.iter().filter_map(|r| osm.coord(*r)).collect();
        let (at, kind, rank) = spot(middle(&line)?, &w.tags, extent(&line))?;
        Some(Spot { at, kind, rank, names: all_names(&w.tags), place: place_of(at), detail: Detail::of(&w.tags) })
    }));
    found.par_extend(osm.rels.par_iter().filter(|r| !admin(&r.tags)).filter_map(|r| {
        let line: Vec<Node> = r.ways.iter().filter_map(|w| osm.way(w.0)).flat_map(|w| &w.refs).filter_map(|i| osm.coord(*i)).collect();
        let (at, kind, rank) = spot(rel_point(r)?, &r.tags, extent(&line))?;
        Some(Spot { at, kind, rank, names: all_names(&r.tags), place: place_of(at), detail: Detail::of(&r.tags) })
    }));
    // Most important first; the same thing as point and area, or per platform, only once.
    found.sort_by(|a, b| b.rank.cmp(&a.rank).then((a.at.lat, a.at.lon, a.kind).cmp(&(b.at.lat, b.at.lon, b.kind))));
    let mut seen: HashMap<(u8, String), Vec<(Node, usize)>> = HashMap::new();
    let mut kept: Vec<(&Spot, Detail)> = vec![];
    let total = found.len();
    for f in &found {
        let name = f.names.first().unwrap_or(&"");
        let near = match longcut_core::search::KINDS[f.kind as usize].0 {
            "station" | "stop" | "beach" | "park" | "water" | "harbour" => 400.0,
            _ => 100.0,
        };
        let at = seen.entry((f.kind, words(name).join(" "))).or_default();
        if let Some(&(_, first)) = at.iter().find(|p| metres(p.0, f.at) < near) {
            // Unnamed neighbors are more likely two things than one.
            if !name.is_empty() {
                kept[first].1.fill(&f.detail);
            }
            continue;
        }
        at.push((f.at, kept.len()));
        kept.push((f, f.detail.clone()));
    }
    let mut rows: Vec<(Node, Tags)> = vec![];
    for file in &place_lists {
        for (i, line) in std::fs::read_to_string(file)?.lines().enumerate() {
            rows.push(listed_place(line).ok_or_else(|| format!("{}:{}: not a place: {line}", file.display(), i + 1))?);
        }
    }
    let rows: Vec<Spot> = rows.par_iter().filter_map(|(at, t)| {
        let (at, kind, rank) = spot(*at, t, 0.0)?;
        // Below the same place from OSM.
        Some(Spot { at, kind, rank: rank.saturating_sub(20), names: all_names(t), place: place_of(at), detail: Detail::of(t) })
    }).collect();
    let mapped = kept.len();
    merge(&mut kept, &rows, |mut p| {
        let mut town = HashSet::new();
        for _ in 0..4 {
            if p == NONE {
                break;
            }
            town.extend(index_words(b.raw_name(p)));
            p = b.out.entries[p as usize].place;
        }
        town
    });
    eprintln!("{} of {} listed places are new", kept.len() - mapped, rows.len());
    for (f, d) in kept {
        let id = b.push(f.kind, f.rank, f.at, &f.names);
        b.out.entries[id as usize].place = f.place;
        let info = Info {
            entry: id,
            sub: b.string(&d.sub),
            addr: b.string(&d.addr),
            brand: b.string(&d.brand),
            hours: b.string(&d.hours),
            phone: b.string(&d.phone),
            web: b.string(&d.web),
            wheelchair: d.wheelchair,
            _pad: [0; 3],
        };
        b.out.infos.push(info);
    }

    // 5. Display of the place: "Ottensen, Hamburg".
    for i in 0..b.out.entries.len() {
        let e = b.out.entries[i];
        let own = b.raw_name(i as u32).to_string();
        let mut chain: Vec<String> = vec![];
        let mut p = e.place;
        while p != NONE && chain.len() < 4 {
            chain.push(b.raw_name(p).into());
            p = b.out.entries[p as usize].place;
        }
        // Leave out boroughs between quarter and city.
        if chain.len() > 2 {
            chain.drain(1..chain.len() - 1);
        }
        chain.dedup();
        chain.retain(|c| *c != own);
        b.out.entries[i].area = b.string(&chain.join(", "));
    }
    eprintln!("{} places, {} boundaries, {total} points (before merging), {} entries, {} words",
        places.len(), areas.len(), b.out.entries.len(), b.out.words.len());
    b.out.strings = std::mem::take(&mut b.raw.strings);
    Ok(b.out.to_bytes())
}

impl Builder {
    fn raw_name(&self, entry: u32) -> &str {
        let (s, at) = (&self.raw.strings, self.out.entries[entry as usize].name as usize);
        let len = u16::from_le_bytes([s[at], s[at + 1]]) as usize;
        std::str::from_utf8(&s[at + 2..at + 2 + len]).expect("made from &str")
    }
}

/// Center of the envelope; if it lies outside the area, the nearest edge point.
fn middle(line: &[Node]) -> Option<Node> {
    let first = *line.first()?;
    let (mut lo, mut hi) = (first, first);
    for p in line {
        lo = Node { lat: lo.lat.min(p.lat), lon: lo.lon.min(p.lon) };
        hi = Node { lat: hi.lat.max(p.lat), lon: hi.lon.max(p.lon) };
    }
    let mid = Node { lat: ((lo.lat as i64 + hi.lat as i64) / 2) as i32, lon: ((lo.lon as i64 + hi.lon as i64) / 2) as i32 };
    let ring = Area { level: 0, entry: NONE, bbox: [lo.lat, lo.lon, hi.lat, hi.lon], edges: line.windows(2).map(|w| (w[0], w[1])).collect() };
    if ring.contains(mid) { Some(mid) } else { line.iter().copied().min_by(|a, b| metres(*a, mid).total_cmp(&metres(*b, mid))) }
}

fn middle_of_street(points: &[Node]) -> Node {
    let n = points.len() as i64;
    let mid = Node {
        lat: (points.iter().map(|p| p.lat as i64).sum::<i64>() / n) as i32,
        lon: (points.iter().map(|p| p.lon as i64).sum::<i64>() / n) as i32,
    };
    *points.iter().min_by(|a, b| metres(**a, mid).total_cmp(&metres(**b, mid))).expect("streets have points")
}

/// Points at most 30 m apart, for "nearest street".
fn sample(line: &[Node], out: &mut Vec<Node>) {
    out.push(line[0]);
    let mut rest = 0.0;
    for w in line.windows(2) {
        let len = metres(w[0], w[1]);
        let mut at = 30.0 - rest;
        while at <= len {
            let f = at / len;
            out.push(Node { lat: w[0].lat + ((w[1].lat - w[0].lat) as f64 * f) as i32, lon: w[0].lon + ((w[1].lon - w[0].lon) as f64 * f) as i32 });
            at += 30.0;
        }
        rest = len - (at - 30.0);
    }
    if rest > 10.0 {
        out.push(line[line.len() - 1]);
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn n(lat: i32, lon: i32) -> Node {
        Node { lat, lon }
    }

    #[test]
    fn numbers_and_keys() {
        assert_eq!(house_numbers("12 A"), [(12, b'a')]);
        assert_eq!(house_numbers("12-14; 16b"), [(12, 0), (14, 0), (16, b'b')]);
        assert!(house_numbers("s/n").is_empty());
        assert_eq!(listed("38.5\t-0.25\t10\td\tCalle Mar"), Some((n(385_000_000, -2_500_000), "Calle Mar", (10, b'd'))));
        assert_eq!(listed("38.5\t-0.25\t7\t\tCalle Mar").map(|a| a.2), Some((7, 0)));
        assert_eq!(listed("38.5\t-0.25\tS-N\t\tCalle Mar"), None);
        assert_eq!(key("Calle del Mar"), key("Carrer de la Mar"));
        assert_eq!(key("Avenida"), "avenida");
    }

    #[test]
    fn listed_places_merge() {
        let line = "38.5\t0.1\tamenity=restaurant\tCasa Pepe\t965 123 456\thttps://pepe.example/\tCalle Mar 1\t";
        let (at, t) = listed_place(line).unwrap();
        assert_eq!((at, tag(&t, "amenity"), tag(&t, "brand")), (n(385_000_000, 1_000_000), Some("restaurant"), None));
        assert!(listed_place("38.5\t0.1\tamenity=bar\t\t\t\t\t").is_none() && listed_place("38.5\t0.1\tbar").is_none());

        // About 11 m per 1000 units of latitude.
        let spot = |lat: i32, k: &str, name: &'static str, phone: &str| Spot {
            at: n(385_000_000 + lat, 1_000_000),
            kind: kind(k),
            rank: 50,
            names: if name.is_empty() { vec![] } else { vec![name] },
            place: NONE,
            detail: Detail { phone: phone.into(), ..Detail::default() },
        };
        let osm = [
            spot(0, "restaurant", "Restaurante Casa Pepe", ""),
            spot(200_000, "pharmacy", "", ""),
            spot(400_000, "cafe", "Sol", "+34 965 00 00 01"),
            spot(800_000, "hotel", "Hotel Marriott La Sella", ""),
        ];
        let rows = [
            spot(9000, "bar", "Casa Pepe Dénia", "965 123 456"),
            spot(9000, "shop", "Casa Pepe", ""),
            spot(20_000, "restaurant", "Casa Pepe", ""),
            spot(200_100, "pharmacy", "Farmacia Tomás", "1"),
            spot(400_100, "restaurant", "Otro Nombre", "965000001"),
            spot(600_000, "restaurant", "Nuevo", ""),
            spot(600_100, "bar", "Bar Nuevo", "965 77 77 77"),
            // 1.1 km off: still the same hotel, but a second bar of that name would be another one.
            spot(900_000, "hotel", "Marriott La Sella Golf Resort", ""),
        ];
        let mut kept: Vec<(&Spot, Detail)> = osm.iter().map(|s| (s, s.detail.clone())).collect();
        merge(&mut kept, &rows, |_| index_words("Dénia").into_iter().collect());
        let new: Vec<(u8, &str)> = kept[osm.len()..].iter().map(|k| (k.0.kind, k.0.names[0])).collect();
        // The shop next door, the namesake 220 m away and one of the two "Nuevo".
        assert_eq!(new, [(kind("bar"), "Bar Nuevo"), (kind("shop"), "Casa Pepe"), (kind("restaurant"), "Casa Pepe")]);
        assert_eq!(kept[0].1.phone, "965 123 456");
        // An unnamed OSM point swallows the row but takes nothing from it.
        assert_eq!(kept[1].1.phone, "");
    }

    #[test]
    fn same_name_far_apart_stays_two_streets() {
        // Chain of three pieces, then one 5 km farther on.
        let lines = [vec![n(0, 0), n(0, 9000)], vec![n(0, 40_000), n(0, 50_000)], vec![n(0, 9000), n(0, 40_000)], vec![n(500_000, 0)]];
        let parts: Vec<&[Node]> = lines.iter().map(|l| &l[..]).collect();
        let c = cluster(&parts);
        assert!(c[0] == c[1] && c[1] == c[2] && c[2] != c[3], "{c:?}");
    }

    #[test]
    fn areas_and_points() {
        let square = [n(0, 0), n(0, 100), n(100, 100), n(100, 0), n(0, 0)];
        let a = Area { level: 8, entry: 0, bbox: [0, 0, 100, 100], edges: square.windows(2).map(|w| (w[0], w[1])).collect() };
        assert!(a.contains(n(50, 50)) && !a.contains(n(50, 150)) && !a.contains(n(-1, 50)));
        let mut out = vec![];
        sample(&[n(0, 0), n(9000, 0), n(18_000, 0)], &mut out);
        assert!(out.windows(2).all(|w| metres(w[0], w[1]) <= 30.5) && out.len() >= 7, "{out:?}");
    }
}
