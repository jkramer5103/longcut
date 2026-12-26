//! Build, query and rate the search index.
//!   search build <S,W,N,E> <out> <pbf>… [<addresses.tsv>]
//!   search query <search.bin> <lat,lon> <text>
//!   search eval <hamburg|denia> <search.bin>   check list, automatic typos, response times
//!   search call <regions dir> <json>           request to the engine the way the app makes it

use std::{error::Error, path::Path, time::Instant};
use longcut_core::api::{Hit, LatLon, Open, PlacesReq, SearchReq};
use longcut_core::search::Search;

fn numbers<const N: usize>(s: &str) -> Result<[f64; N], Box<dyn Error>> {
    let v: Vec<f64> = s.split(',').map(str::parse).collect::<Result<_, _>>()?;
    v.try_into().map_err(|_| format!("expected {N} numbers: {s}").into())
}

fn show(h: &Hit) -> String {
    format!("{} [{}] {} ({:.5}, {:.5}) {:.0} m", h.name, h.kind, h.area, h.at[0], h.at[1], h.dist_m.unwrap_or(-1.0))
}

/// Rank (from 1) of the expected hit among the first 10.
fn check_list(s: &Search, near: LatLon, list: &str) {
    let norm = |t: &str| longcut_core::search::words(t).join(" ");
    let (mut n, mut first, mut third) = (0, 0, 0);
    for line in list.lines().map(str::trim).filter(|l| !l.is_empty()) {
        let [q, kind, name, area] = line.split('|').map(str::trim).collect::<Vec<_>>()[..] else { panic!("line: {line}") };
        let hits = s.find(&SearchReq { q: q.into(), near: Some(near), limit: 10 });
        let ok = |h: &Hit| {
            (kind.is_empty() || kind.split(',').any(|k| k == h.kind))
                && norm(&h.name).contains(&norm(name))
                && norm(&h.area).contains(&norm(area))
        };
        let rank = hits.iter().position(ok).map(|r| r + 1);
        n += 1;
        first += (rank == Some(1)) as u32;
        third += rank.is_some_and(|r| r <= 3) as u32;
        if rank.is_none_or(|r| r > 3) {
            println!("rank {rank:?}: {line}");
            hits.iter().take(3).for_each(|h| println!("      {}", show(h)));
        }
    }
    println!("check list: {n} requests, rank 1: {first}, among the first 3: {third}");
}

/// How many of the real opening hours the evaluator understands (on a Monday without a holiday).
fn check_hours(s: &Search) {
    let all: Vec<_> = (0..s.entries().len()).filter_map(|i| s.place(i, Some(1_797_249_600), 3600, "DE")).collect();
    let with: Vec<_> = all.iter().filter(|p| !p.opening_hours.is_empty()).collect();
    let mut unknown: std::collections::HashMap<&str, u32> = Default::default();
    for p in with.iter().filter(|p| p.open == Some(Open::Unknown)) {
        *unknown.entry(&p.opening_hours).or_default() += 1;
    }
    println!(
        "{} places, {} with opening hours, of those unknown {}",
        all.len(), with.len(), unknown.values().sum::<u32>()
    );
    let mut top: Vec<_> = unknown.into_iter().collect();
    top.sort_by(|a, b| b.1.cmp(&a.1).then(a.0.cmp(b.0)));
    top.iter().take(15).for_each(|(spec, n)| println!("   {n} × {spec}"));
}

/// Random entries of the file itself, searched by their name, with a typo or half typed.
fn check_random(s: &Search, near: LatLon) {
    let mut seed = 1u64;
    let mut rnd = |n: usize| {
        seed = seed.wrapping_mul(6364136223846793005).wrapping_add(1442695040888963407);
        (seed >> 33) as usize % n
    };
    let all: Vec<Hit> = (0..s.entries().len()).map(|i| s.entry(i)).filter(|h| h.name.chars().count() >= 5).collect();
    for mode in ["exact", "typo", "three quarters typed"] {
        let (mut ok, mut ms) = (0, vec![]);
        const N: usize = 500;
        for _ in 0..N {
            let want = &all[rnd(all.len())];
            let mut c: Vec<char> = want.name.chars().collect();
            match mode {
                "exact" => {}
                "typo" => {
                    let i = 1 + rnd(c.len() - 2);
                    match rnd(4) {
                        0 => c.swap(i, i + 1),
                        1 => drop(c.remove(i)),
                        2 => c.insert(i, c[i]),
                        _ => c[i] = (b'a' + rnd(26) as u8) as char,
                    }
                }
                _ => c.truncate(c.len() * 3 / 4),
            }
            let town = want.area.rsplit(", ").next().unwrap_or("");
            let q = if mode == "three quarters typed" { c.iter().collect() } else { format!("{} {town}", c.iter().collect::<String>()) };
            let t = Instant::now();
            let hits = s.find(&SearchReq { q, near: Some(near), limit: 10 });
            ms.push(t.elapsed().as_secs_f64() * 1e3);
            // Entries of the same name (branches, stops) count as found.
            let found = hits.iter().take(3).any(|h| h.name == want.name);
            ok += found as usize;
            if !found && mode != "three quarters typed" && ok % 5 == 0 {
                println!("   missing: {} … {} | instead {:?}", c.iter().collect::<String>(), show(want), hits.first().map(show));
            }
        }
        println!("{mode}: {ok} of {N} among the first 3; {}", times(ms));
    }
    let mut ms = vec![];
    for q in ["Jungfernstieg 7", "Carrer Marqués de Campo 12", "Rathausmarkt Hamburg", "playa de la marineta", "supermakt"] {
        for n in 1..=q.chars().count() {
            let q: String = q.chars().take(n).collect();
            let t = Instant::now();
            std::hint::black_box(s.find(&SearchReq { q, near: Some(near), limit: 10 }));
            ms.push(t.elapsed().as_secs_f64() * 1e3);
        }
    }
    println!("per keystroke: {}", times(ms));
    // Places: without filter, one category, "open now" and the worst case (open, but nothing fits).
    for (what, cat, open_at) in [("all", "", None), ("cafe", "cafe", None), ("open now", "", Some(1_797_249_600)), ("open at night", "", Some(1_797_213_600))] {
        let ms = (0..20).map(|i| {
            let req = PlacesReq { at: [near[0] + i as f64 * 1e-3, near[1]], cat: cat.into(), open_at, tz_s: 3600, ..PlacesReq::default() };
            let t = Instant::now();
            std::hint::black_box(s.places(&req, "DE"));
            t.elapsed().as_secs_f64() * 1e3
        }).collect();
        println!("places ({what}): {}", times(ms));
    }
    let t = Instant::now();
    (0..50).for_each(|i| drop(std::hint::black_box(s.reverse([near[0] + i as f64 * 1e-4, near[1]]))));
    println!("reverse: {:.1} ms on average", t.elapsed().as_secs_f64() * 20.0);
}

fn times(mut ms: Vec<f64>) -> String {
    ms.sort_by(f64::total_cmp);
    format!("median {:.1} ms, 95 % {:.1} ms, at most {:.1} ms", ms[ms.len() / 2], ms[ms.len() * 95 / 100], ms[ms.len() - 1])
}

fn main() -> Result<(), Box<dyn Error>> {
    let a: Vec<String> = std::env::args().skip(1).collect();
    match a.iter().map(String::as_str).collect::<Vec<_>>()[..] {
        ["build", bbox, out, ref files @ ..] if !files.is_empty() => {
            let t = Instant::now();
            let files: Vec<_> = files.iter().map(Into::into).collect();
            let bytes = longcut_packer::search::build(&files, numbers(bbox)?)?;
            std::fs::write(format!("{out}.tmp"), &bytes)?;
            std::fs::rename(format!("{out}.tmp"), out)?;
            println!("{out}: {} bytes in {:.1} s", bytes.len(), t.elapsed().as_secs_f64());
        }
        ["query", file, near, ref text @ ..] => {
            let s = Search::open(Path::new(file))?;
            let near: LatLon = numbers(near)?;
            let req = SearchReq { q: text.join(" "), near: Some(near), limit: 10 };
            let t = Instant::now();
            let hits = s.find(&req);
            println!("{:.1} ms", t.elapsed().as_secs_f64() * 1e3);
            hits.iter().for_each(|h| println!("  {}", show(h)));
            println!("reverse: {:?}", s.reverse(near).as_ref().map(show));
        }
        ["eval", region, file] => {
            let s = Search::open(Path::new(file))?;
            let (near, list, fresh, second) = match region {
                "hamburg" => ([53.5511, 9.9937], HAMBURG, HAMBURG_FRESH, HAMBURG_CHECK),
                "denia" => ([38.8408, 0.1057], DENIA, DENIA_FRESH, DENIA_CHECK),
                _ => return Err("unknown region".into()),
            };
            let streets: Vec<bool> = s.entries().windows(2).filter(|e| e[0].kind == 1).map(|e| e[1].houses > e[0].houses).collect();
            println!("{} of {} streets have house numbers", streets.iter().filter(|h| **h).count(), streets.len());
            check_hours(&s);
            check_list(&s, near, list);
            println!("fresh requests:");
            check_list(&s, near, fresh);
            println!("second round:");
            check_list(&s, near, second);
            check_random(&s, near);
        }
        ["call", root, ref requests @ ..] => {
            let engine = longcut_core::engine::Engine::open(root.into(), 1);
            for r in requests {
                let t = Instant::now();
                let answer = engine.call(r.as_bytes());
                println!("{:.1} ms {}", t.elapsed().as_secs_f64() * 1e3, String::from_utf8_lossy(&answer));
            }
        }
        _ => return Err("search build|query|eval|call …, see the source".into()),
    }
    Ok(())
}

/// Request | allowed kinds | name contains | place contains. Public places only.
const HAMBURG: &str = "
    Jungfernstieg | street,station,stop | Jungfernstieg | Hamburg
    Jungfernstieg 7 | address | Jungfernstieg 7 | Hamburg
    jungfernsteig | street,station | Jungfernstieg |
    jungf | street,station | Jungfernstieg |
    Rathausmarkt Hamburg | street,square | Rathausmarkt | Hamburg
    rathaus markt | street,square | Rathausmarkt |
    Rathaus | townhall,station | Rathaus |
    town hall | townhall | |
    Elbphilharmonie | | Elbphilharmonie |
    elbphilarmonie | | Elbphilharmonie |
    elb philharmonie | | Elbphilharmonie |
    Hauptbahnhof | station | Hauptbahnhof |
    hbf hamburg | station | Hauptbahnhof |
    Hamburg Hbf | station | Hauptbahnhof |
    central station | station | |
    Landungsbrücken | | Landungsbrücken |
    landungsbruecken | | Landungsbrücken |
    landungsbrucken | | Landungsbrücken |
    Planten un Blomen | park | Planten un Blomen |
    planten blomen | park | Planten un Blomen |
    Stadtpark | park | Stadtpark |
    Hamburger Stadtpark | park | Stadtpark |
    Mönckebergstraße 7 | address | Mönckebergstraße 7 |
    moenckebergstr | street,station | Mönckebergstraße |
    Mönckebergstr. | street,station | Mönckebergstraße |
    monckebergstrase | street,station | Mönckebergstraße |
    Reeperbahn | street,station | Reeperbahn |
    reperbahn | street,station | Reeperbahn |
    Reeperbahn 1 | address | Reeperbahn 1 |
    Speicherstadt | | Speicherstadt |
    HafenCity | place | HafenCity |
    hafencity universität | | HafenCity Universität |
    Miniatur Wunderland | | Miniatur Wunderland |
    minatur wunderland | | Miniatur Wunderland |
    Michel | church | Michaelis |
    St. Michaelis | church | Michaelis |
    sankt michaelis | church | Michaelis |
    Alter Elbtunnel | | Elbtunnel |
    Fischmarkt | street,square,stop | Fischmarkt |
    fisch markt | street,square,stop | Fischmarkt |
    Övelgönne | | Övelgönne |
    ovelgonne | | Övelgönne |
    oevelgoenne | | Övelgönne |
    Elbstrand | beach | |
    strand | beach | |
    beach | beach | |
    Blankenese | place | Blankenese | Hamburg
    blankeneze | place | Blankenese |
    Treppenviertel Blankenese | | Treppenviertel |
    Süllberg | | Süllberg |
    Ottensen | place | Ottensen |
    otensen | place | Ottensen |
    Altona | place | Altona |
    bahnhof altona | station | Altona |
    altona station | station | Altona |
    Café Ottensen | cafe | | Ottensen
    cafe | cafe | |
    Kaffee | cafe | |
    supermarkt eppendorf | supermarket | | Eppendorf
    supermakt | supermarket | |
    groceries | supermarket | |
    apotheke | pharmacy | |
    Apoteke in der Nähe | pharmacy | |
    pharmacy near me | pharmacy | |
    farmacia | pharmacy | |
    toilette | toilets | |
    wc | toilets | |
    trinkwasser | drinking_water | |
    trinkbrunnen altona | drinking_water | | Altona
    Krankenhaus | hospital | |
    UKE | hospital,stop,poi,university | |
    universitätsklinikum eppendorf | hospital,university,stop | Eppendorf |
    Museum | museum | |
    Kunsthalle | museum,gallery | Kunsthalle |
    museum für kunst und gewerbe | museum | Kunst und Gewerbe |
    Internationales Maritimes Museum | museum | Maritimes Museum |
    aussichtspunkt | viewpoint | |
    viewpoint | viewpoint | |
    mirador | viewpoint | |
    Flughafen | airport,station | |
    airport | airport,station | |
    Schanzenviertel | | Schanz |
    Sternschanze | place,station | Sternschanze |
    Schulterblatt 1 | address | Schulterblatt 1 |
    Schulterblat | street | Schulterblatt |
    Elbchaussee 96 | address | Elbchaussee 96 |
    elbchausee | street | Elbchaussee |
    Große Freiheit 36 | address | Große Freiheit 36 |
    grosse freiheit | street | Große Freiheit |
    Lange Reihe | street | Lange Reihe | St. Georg
    Hauptkirche St. Petri | church | Petri |
    Binnenalster | water,poi,place | Binnenalster |
    aussenalster | water,poi,place | Außenalster |
    Alster | | Alster |
    Hagenbecks Tierpark | zoo,station | Hagenbeck |
    hagenbeck | zoo,station | Hagenbeck |
    zoo | zoo | |
    Ohlsdorfer Friedhof | cemetery | Ohlsdorf |
    Friedhof Ohlsdorf | cemetery | Ohlsdorf |
    Bergedorf | place | Bergedorf |
    schloss bergedorf | castle,museum | Bergedorf |
    Harburg | place | Harburg |
    Schloss Ahrensburg | castle,museum | Ahrensburg |
    Wedel | place | Wedel |
    Willkomm-Höft | | Willkomm |
    Norderstedt | place | Norderstedt |
    stadtpark norderstedt | park | Stadtpark | Norderstedt
    Pinneberg bahnhof | station | Pinneberg |
    Rathausmarkt 1, 20095 Hamburg | address | Rathausmarkt 1 |
    Spitalerstr 10 | address | Spitalerstraße 10 |
    Dammtor | station,street | Dammtor |
    Dom Hamburg | | |
    Millerntor stadion | sports | Millerntor |
    Volksparkstadion | sports | Volksparkstadion |
    fähre finkenwerder | ferry | Finkenwerder |
    Teufelsbrück | | Teufelsbrück |
    Jenischpark | park | Jenisch |
    jenisch park | park | Jenisch |
    Wilhelmsburg inselpark | park | Inselpark |
    Jugendherberge | hostel | Jugendherberge |
    ayuntamiento | townhall | |
    colonnaden 5 | address | Colonnaden 5 |
    museum der arbeit | museum | Museum der Arbeit |
    eisdiele eimsbüttel | ice_cream | | Eimsbüttel
    haltestelle gänsemarkt | station,stop | Gänsemarkt |
    osterstr | station,street | Osterstraße |
    niendorfer gehege | | Niendorfer Gehege |
    boberger dünen | | Boberger Düne |
    u bahn baumwall | station | Baumwall |
    botanischer garten | park | Botanischer Garten |
    park fiction | | Park Fiction |
    bus stop | stop | |
";

/// Reference point is the old town of Dénia.
const DENIA: &str = "
    Dénia | place,station | Dénia |
    denia | place,station | Dénia |
    Carrer Marqués de Campo 12 | address | Marqués de Campo 12 | Dénia
    Calle Marques de Campo | street | Marqués de Campo | Dénia
    marques campo | street | Marqués de Campo | Dénia
    c/ marqués de campo, 12 | address | Marqués de Campo 12 | Dénia
    marqes de campo | street | Marqués de Campo | Dénia
    carrer loreto | street | Loreto | Dénia
    Calle Loreto 5 | address | Loreto 5 | Dénia
    Castillo de Denia | castle | Castell | Dénia
    Castell de Dénia | castle | Castell | Dénia
    burg | castle | Castell |
    castle | castle | Castell |
    schloss denia | castle | Castell |
    playa | beach | |
    platja | beach | |
    strand | beach | |
    beach | beach | |
    playa de les marines | beach | Marines |
    playa las marinas | beach,place | Marines |
    Les Marines | place,beach | les Marines |
    Les Rotes | place | Rotes | Dénia
    Las Rotas | place | Rotes | Dénia
    les rottes | place | Rotes | Dénia
    Marineta Cassiana | beach | Marineta |
    marineta casiana | beach | Marineta |
    platja del raset | beach | Raset |
    Punta del Raset | | Raset |
    Montgó | place,peak,nature_reserve | Montgó |
    montgo | place,peak,nature_reserve | Montgó |
    parque natural del montgó | nature_reserve | Montgó |
    berggipfel | peak | |
    pico | peak | |
    Cova Tallada | cave | Cova Tallada |
    cueva tallada | cave | Cova Tallada |
    höhle | cave | |
    Torre del Gerro | | Torre del Gerro |
    Cap de Sant Antoni | | Sant Antoni |
    cabo de san antonio | | Sant Antoni |
    faro | lighthouse | |
    leuchtturm | lighthouse | |
    lighthouse javea | lighthouse | |
    Jávea | place | Xàbia |
    Xabia | place | Xàbia |
    xabia puerto | harbour,place,poi | |
    playa del arenal javea | beach | Arenal | Xàbia
    Arenal | | Arenal |
    Cala Granadella | beach,bay | Granadella |
    granadella | beach,bay,place | Granadella |
    la granadela | beach,bay,place | Granadella |
    Cala Ambolo | beach,bay | Ambolo |
    Cap de la Nau | | la Nau |
    cabo de la nao | | la Nau |
    Moraira | place | Moraira |
    castillo de moraira | castle | Moraira |
    Calpe | place | Calp |
    Calp | place | Calp |
    Peñón de Ifach | | Ifac |
    Penyal d'Ifac | | Ifac |
    penon ifach | | Ifac |
    Altea | place | Altea |
    iglesia altea | church | | Altea
    Benidorm | place | Benidorm |
    playa de levante benidorm | beach | Llevant | Benidorm
    Gandia | place | Gandia |
    Gandía playa | | | Gandia
    Marina Gandia | harbour,street | | Gandia
    palacio ducal gandia | castle,museum,poi,attraction | Ducal | Gandia
    Oliva | place | Oliva |
    Pego | place | Pego |
    Ondara | place | Ondara |
    centro comercial ondara | mall | | Ondara
    portal de la marina | mall | Portal de la Marina |
    La Xara | place | Xara |
    Jesús Pobre | place | Jesús Pobre |
    jesus pobre riurau | | Riurau | Jesús Pobre
    Els Poblets | place | Poblets |
    El Verger | place | Verger |
    Beniarbeig | place | Beniarbeig |
    hospital de denia | hospital | Dénia |
    krankenhaus | hospital | |
    hospital marina salud | hospital | |
    farmacia | pharmacy | | Dénia
    apotheke | pharmacy | |
    farmcia | pharmacy | |
    farmàcia | pharmacy | |
    supermercado | supermarket | |
    supermercat | supermarket | |
    Mercadona | supermarket | Mercadona |
    mercadonna | supermarket | Mercadona |
    lidl | supermarket | Lidl |
    supermarkt javea | supermarket | | Xàbia
    estación de tren | station | |
    train station denia | station | Dénia |
    estación de autobuses | station,stop | Autobusos |
    parada de autobus | stop | |
    puerto de denia | harbour,ferry | |
    hafen | harbour | |
    marina de denia | harbour | Marina de Dénia |
    ferry | ferry | |
    fähre ibiza | ferry | |
    Baleària | | Balearia |
    mercado municipal | market | | Dénia
    mercat municipal denia | market | Mercat | Dénia
    ajuntament de dénia | townhall | Ajuntament | Dénia
    ayuntamiento | townhall | | Dénia
    rathaus | townhall | | Dénia
    museo del juguete | museum | Joguet |
    museu dels joguets | museum | Joguet |
    museo | museum | |
    biblioteca | library | |
    baño público | toilets | |
    toilette | toilets | |
    agua potable | drinking_water | |
    trinkwasser | drinking_water | |
    mirador | viewpoint | |
    aussichtspunkt javea | viewpoint | | Xàbia
    plaza del ayuntamiento denia | street,square | Constitució |
    plaça de la constitució | street,square | Constitució | Dénia
    calle la mar denia | street | la Mar | Dénia
    carrer la mar 20 | address | Mar 20 | Dénia
    avenida del cid | street | Cid | Dénia
    ronda murallas | street | Muralles | Dénia
    restaurante | restaurant | |
    restaurant les rotes | restaurant | | Rotes
    heladería | ice_cream | |
    panaderia | bakery | |
    parque infantil | playground | |
    camping denia | campsite | | Dénia
    urbanizacion la sella | | Sella |
    golf la sella | golf | |
    fonts de l'algar | | Algar |
    fuentes del algar | | Algar |
    castell de guadalest | place,castle | Guadalest |
    parc de torrecremada | park | Torrecremada |
    calle diana 3 | address,street | Diana | Dénia
    avda valencia | street | València | Dénia
    plaza jaume I | square,street | Jaume I | Dénia
    faro cabo san antonio | lighthouse | Sant Antoni |
    cala sardinera | beach,bay | Sardinera |
    parque chabas | park | Chabàs | Dénia
    hotel los angeles | hotel | Los Ángeles | Dénia
    bus station denia | station | Autobusos | Dénia
    bus station | station | Autobusos | Dénia
    comisaria | police | |
    tourist info | tourist_info | | Dénia
";

/// Written down before the first run, not changed since.
const HAMBURG_FRESH: &str = "
    Rindermarkthalle | market,shop,mall | Rindermarkthalle |
    tankstelle altona | fuel | | Altona
    ladesäule winterhude | charging | | Winterhude
    parking jungfernstieg | parking | |
    geldautomat st pauli | bank | | St. Pauli
    boulangerie ottensen | bakery | | Ottensen
    farmacia eppendorf | pharmacy | | Eppendorf
    ristorante hafencity | restaurant | | HafenCity
    buchhandlung eimsbüttel | shop | | Eimsbüttel
    friseur barmbek | shop | | Barmbek
    Alsterhaus | mall,shop | Alsterhaus |
    Europa Passage | mall | Europa Passage |
    Chilehaus | | Chilehaus |
    Planetarium Hamburg | | Planetarium |
    Isemarkt | market,street | Isemarkt |
    Deichtorhallen | | Deichtorhallen |
    Holstenwall 24 | address | Holstenwall 24 |
    eppendorfer baum | station,street | Eppendorfer Baum |
    kawiarnia sternschanze | cafe | | Sternschanze
    fahrradverleih hafencity | bike_rental | | HafenCity
";

const DENIA_FRESH: &str = "
    Consum | supermarket | Consum |
    gasolinera denia | fuel | | Dénia
    cargador coche electrico | charging | |
    aparcamiento puerto denia | parking | |
    cajero denia | bank | | Dénia
    boulangerie les rotes | bakery | | Rotes
    ferretería denia | shop | | Dénia
    peluquería denia | shop | | Dénia
    veterinario denia | doctor,poi,shop | | Dénia
    estanco denia | shop | | Dénia
    Teatre Auditori Dénia | theatre | |
    Museu del Mar | museum | Mar |
    Hospital Dénia Marina Salud | hospital | |
    Carrer Sandunga | street | Sandunga | Dénia
    Plaza del Consell 1 | address | Consell 1 | Dénia
    Playa de la Marineta Cassiana | beach | Marineta |
    Camino de la Bota | street | Bota |
    spiaggia javea | beach | | Xàbia
    lody denia | ice_cream | | Dénia
    oficina de correos | post | |
";

/// Second round after the improvements, also written down before its first run.
const HAMBURG_CHECK: &str = "
    optiker wandsbek | shop | | Wandsbek
    blumenladen altona | shop | | Altona
    tierarzt winterhude | doctor,poi,shop | | Winterhude
    drogerie ottensen | shop,pharmacy | | Ottensen
    kiosk st pauli | shop | | St. Pauli
    librairie altstadt | shop | | Altstadt
    peluqueria eimsbüttel | shop | | Eimsbüttel
    stazione di ricarica altona | charging | | Altona
    station service wandsbek | fuel | | Wandsbek
    gare routiere | station | |
    point de vue blankenese | viewpoint | | Blankenese
    apteka barmbek | pharmacy | | Barmbek
    Rote Flora | | Rote Flora |
    Zeise Kinos | cinema,poi,theatre,shop | Zeise |
    Markthalle Harburg | market,poi,mall,shop | Markthalle |
    Wandsbek Markt | station,street,square,stop | Wandsbek Markt |
    Eppendorfer Landstraße 46 | address | Eppendorfer Landstraße 46 |
    Museumsschiff Cap San Diego | museum,attraction,poi | Cap San Diego |
    kinderspielplatz stadtpark | playground | |
    waschsalon altona | shop | | Altona
";

const DENIA_CHECK: &str = "
    óptica denia | shop | | Dénia
    floristería denia | shop | | Dénia
    carnicería denia | shop | | Dénia
    tabac denia | shop | | Dénia
    zapatería denia | shop | | Dénia
    libreria denia | shop,library | | Dénia
    colmado les marines | supermarket,shop | | Marines
    borne de recharge javea | charging | | Xàbia
    station service denia | fuel | | Dénia
    belvedere javea | viewpoint | | Xàbia
    pharmacie moraira | pharmacy | | Moraira
    apteka calpe | pharmacy | | Calp
    Masymas | supermarket | Masymas |
    Portal de la Marina | mall | Portal de la Marina |
    Calle Patricio Ferrándiz 20 | address | Patricio Ferr |
    Carrer Sant Josep | street | Sant Josep | Dénia
    Parque Torrecremada | park | Torrecremada |
    Muelle Balearia | ferry,harbour,poi,street,stop | |
    lavandería denia | shop | | Dénia
    ferretería javea | shop | | Xàbia
";
