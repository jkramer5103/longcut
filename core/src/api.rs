//! Eine Schnittstelle für Handy (JNI) und Server (HTTP): JSON rein, JSON raus.
//! Antworten sind `{"ok": …}` oder `{"err": "<code>"}`; Texte entstehen erst in der App.

use serde::{Deserialize, Serialize};

/// [Breite, Länge] in Grad.
pub type LatLon = [f64; 2];

#[derive(Serialize, Deserialize, Clone, Copy, Debug, PartialEq, Eq, Default)]
#[serde(rename_all = "snake_case")]
pub enum Profile {
    #[default]
    Foot,
    Bike,
    Scooter,
    Car,
}

/// Persönliche Gewichte, −1..=1 je Merkmal (Index wie `format::feat`), 0 = neutral.
#[derive(Serialize, Deserialize, Clone, Copy, Debug, PartialEq, Default)]
#[serde(default)]
pub struct Taste(pub [f32; crate::format::feat::COUNT]);

#[derive(Serialize, Deserialize, Clone, Debug, Default)]
#[serde(default)]
pub struct RouteReq {
    pub from: LatLon,
    pub to: LatLon,
    /// Zwischenziele in dieser Reihenfolge, höchstens 10.
    pub via: Vec<LatLon>,
    pub profile: Profile,
    pub taste: Taste,
    /// Startzeit in Unix-Sekunden; bestimmt Schatten, Sonnenuntergang und Nachtregeln.
    pub time: i64,
    /// Zeit bis zur gewünschten Ankunft in Sekunden (Obergrenze für alle Routen außer `direct`).
    pub max_s: Option<f64>,
    /// Bei Neuberechnung unterwegs: nur diese Art liefern.
    pub only: Option<Kind>,
    /// Fahrt-/Gehrichtung in Grad, vermeidet Kehrtwenden bei Neuberechnung.
    pub heading: Option<f64>,
    /// Aktuelle Verkehrslage, wirkt nur aufs Auto.
    pub live: Vec<Live>,
}

/// Stau oder Sperrung: eine Linie in Fahrtrichtung.
#[derive(Serialize, Deserialize, Clone, Debug, Default)]
#[serde(default)]
pub struct Live {
    pub line: Vec<LatLon>,
    pub closed: bool,
    /// Zeitverlust über die ganze Linie in Sekunden.
    pub delay_s: f64,
}

#[derive(Serialize, Deserialize, Clone, Debug, Default)]
#[serde(default)]
pub struct RoundReq {
    pub from: LatLon,
    pub profile: Profile,
    pub taste: Taste,
    pub time: i64,
    /// Gewünschte Dauer in Sekunden.
    pub dur_s: f64,
    /// Andere Zahl = anderer Vorschlag.
    pub seed: u32,
    pub live: Vec<Live>,
}

/// Blitzer in einem Ausschnitt `[Süd, West, Nord, Ost]` oder entlang einer Route.
#[derive(Serialize, Deserialize, Clone, Debug, Default)]
#[serde(default)]
pub struct CameraReq {
    pub bbox: Option<[f64; 4]>,
    pub route: Option<Line>,
}

/// Von einer `Route` zählt hier nur die Linie.
#[derive(Serialize, Deserialize, Clone, Debug, Default)]
pub struct Line {
    pub line: Vec<LatLon>,
}

#[derive(Serialize, Deserialize, Clone, Debug, PartialEq)]
pub struct Camera {
    pub at: LatLon,
    /// Überwachtes Tempo in km/h, 0 = unbekannt.
    pub kmh: u8,
    pub kind: CameraKind,
    /// Überwachte Fahrtrichtung in Grad, `None` = unbekannt.
    pub dir: Option<u16>,
    /// Meter ab Start, nur bei Anfrage mit Route.
    pub m: Option<f64>,
}

#[derive(Serialize, Deserialize, Clone, Copy, Debug, PartialEq, Eq)]
#[serde(rename_all = "snake_case")]
pub enum CameraKind {
    Fixed,
    RedLight,
    Section,
}

#[derive(Serialize, Deserialize, Clone, Copy, Debug, PartialEq, Eq)]
#[serde(rename_all = "snake_case")]
pub enum Kind {
    Scenic,
    Balanced,
    Direct,
    Round,
}

#[derive(Serialize, Deserialize, Clone, Debug, PartialEq)]
pub struct Route {
    pub kind: Kind,
    pub dur_s: f64,
    pub len_m: f64,
    pub up_m: f64,
    pub down_m: f64,
    /// Zeitgewichtete Schönheit 0..=100 (nach persönlichem Geschmack).
    pub beauty: f64,
    pub line: Vec<LatLon>,
    /// Abschnitte gleicher Eigenschaften, lückenlos über `line`.
    pub segs: Vec<Seg>,
    /// Belegbare Gründe, wichtigste zuerst.
    pub why: Vec<Why>,
    pub pois: Vec<RoutePoi>,
    pub steps: Vec<Step>,
    /// Hinweise, die der Nutzer vor dem Start kennen muss.
    pub warn: Vec<Warn>,
}

#[derive(Serialize, Deserialize, Clone, Debug, PartialEq)]
pub struct Seg {
    /// Index des ersten Punkts in `line`; das Ende ist der Anfang des nächsten Abschnitts.
    pub i: u32,
    /// 0..=100
    pub beauty: u8,
    pub len_m: f32,
    pub dur_s: f32,
    /// Rad/E-Scooter: hier schieben.
    pub push: bool,
    pub steps: bool,
    /// Merkmale 0..=255 wie in der Kante (für Lernen und Anzeige).
    pub f: [u8; crate::format::feat::COUNT],
}

/// Strecke, auf der ein Merkmal deutlich vorhanden ist.
#[derive(Serialize, Deserialize, Clone, Debug, PartialEq)]
pub struct Why {
    /// `sea`, `promenade`, `water`, `forest`, `green`, `historic`, `view`, `quiet`, `shade`, `lit`
    pub k: String,
    pub m: f64,
}

#[derive(Serialize, Deserialize, Clone, Debug, PartialEq)]
pub struct RoutePoi {
    pub at: LatLon,
    /// Meter ab Start, an denen die Route am nächsten ist.
    pub m: f64,
    /// Abstand zur Route in Metern.
    pub off_m: f64,
    /// `format::PoiKind` in snake_case.
    pub kind: String,
    pub name: String,
    pub rank: u8,
}

#[derive(Serialize, Deserialize, Clone, Copy, Debug, PartialEq, Eq)]
#[serde(rename_all = "snake_case")]
pub enum Turn {
    Depart,
    Straight,
    SlightLeft,
    Left,
    SharpLeft,
    SlightRight,
    Right,
    SharpRight,
    UTurn,
    Roundabout,
    /// Treppe beginnt.
    StepsUp,
    StepsDown,
    /// Ab hier schieben bzw. wieder fahren.
    Push,
    Ride,
    Ferry,
    Arrive,
}

#[derive(Serialize, Deserialize, Clone, Debug, PartialEq)]
pub struct Step {
    /// Punkt in `line`, an dem gehandelt wird.
    pub i: u32,
    pub m: f64,
    pub turn: Turn,
    /// Name des Wegs danach, sonst leer.
    pub name: String,
    /// Wegklasse danach (`format::Class` als Zahl), für Ansagen ohne Namen.
    pub class: u8,
    /// Ausfahrt im Kreisverkehr, 0 = keiner.
    pub exit: u8,
    /// Nummer der Ausfahrt (`junction:ref`), sonst leer.
    #[serde(default, skip_serializing_if = "String::is_empty")]
    pub exit_ref: String,
    /// Wegweiser, sonst leer.
    #[serde(default, skip_serializing_if = "String::is_empty")]
    pub destination: String,
    /// Nur Auto: Tempolimits bis zum nächsten Schritt.
    #[serde(default, skip_serializing_if = "Vec::is_empty")]
    pub speeds: Vec<Speed>,
}

#[derive(Serialize, Deserialize, Clone, Copy, Debug, PartialEq)]
pub struct Speed {
    /// Meter ab Start, ab denen das gilt.
    pub m: f64,
    /// km/h, 255 = ohne Begrenzung, 0 = keine Angabe (Fähre).
    pub kmh: u8,
    /// Landesvorgabe, kein eingetragenes Limit.
    pub assumed: bool,
}

#[derive(Serialize, Deserialize, Clone, Copy, Debug, PartialEq, Eq)]
#[serde(rename_all = "snake_case")]
pub enum Warn {
    /// Abschnitt an einer Straße ohne Geh-/Radweg war nicht vermeidbar.
    Danger,
    /// Nachts teils unbeleuchtet.
    Dark,
    Stairs,
    Push,
    Ferry,
    /// Bergweg (sac_scale 2 oder höher).
    Mountain,
    /// Start oder Ziel liegt mehr als 50 m vom nächsten Weg.
    FarSnap,
    /// Obergrenze `max_s` ist selbst direkt nicht zu schaffen.
    Late,
}

#[derive(Serialize, Deserialize, Clone, Debug, Default)]
pub struct Routes {
    /// Ohne Doppelte: sind zwei Arten gleich, entfällt die spätere.
    pub routes: Vec<Route>,
    /// Bewiesene Obergrenze der Abweichung vom Optimum, 0.02 = 2 %.
    pub gap: f64,
    pub ms: f64,
    /// Region, die gerechnet hat.
    pub region: String,
    /// Zwischenziele (Index in `via`), die ausgelassen wurden: kein Weg näher als 500 m oder nicht erreichbar.
    #[serde(default, skip_serializing_if = "Vec::is_empty")]
    pub skipped_via: Vec<u32>,
}

#[derive(Serialize, Deserialize, Clone, Copy, Debug, PartialEq, Eq)]
#[serde(rename_all = "snake_case")]
pub enum Err {
    /// Start oder Ziel liegt außerhalb aller geladenen Regionen.
    OutsideRegion,
    /// Kein Weg in der Nähe von Start bzw. Ziel.
    NoWayStart,
    NoWayEnd,
    NoRoute,
    /// Start und Ziel sind praktisch derselbe Punkt.
    TooClose,
    /// Für dieses Gerät zu lang; der Server kann helfen.
    TooFar,
    BadRequest,
    /// Interner Fehler.
    Internal,
}

#[derive(Serialize, Deserialize, Clone, Debug, Default)]
#[serde(default)]
pub struct SearchReq {
    pub q: String,
    /// Bezugspunkt für Nähe.
    pub near: Option<LatLon>,
    pub limit: u32,
}

#[derive(Serialize, Deserialize, Clone, Debug, PartialEq)]
pub struct Hit {
    /// Kennung für `place`; nur bei Einträgen mit Einzelheiten.
    pub id: Option<String>,
    pub name: String,
    /// Ort oder Stadtteil, sonst leer.
    pub area: String,
    /// `address`, `street`, `place`, `coordinate` oder Kategorie wie `beach`, `cafe`, `station`.
    pub kind: String,
    pub at: LatLon,
    pub dist_m: Option<f64>,
    /// Gefragte Hausnummer, die diese Straße in der Karte nicht hat; die App kann online nachfragen.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub missing: Option<String>,
    /// An essential query word matches nothing here ("Hamburg" for a town hall in Dénia).
    #[serde(default, skip_serializing_if = "std::ops::Not::not")]
    pub partial: bool,
}

// ---- Orte ----

#[derive(Serialize, Deserialize, Clone, Debug, Default)]
#[serde(default)]
pub struct PlacesReq {
    /// Die nächsten zuerst.
    pub at: LatLon,
    /// Süd, West, Nord, Ost.
    pub bbox: Option<[f64; 4]>,
    /// Kategorie (`cafe`, `fuel`, `shop`) oder OSM-Wert (`books`, `shop=books`), leer = alle.
    pub cat: String,
    /// Nur, was zu dieser Unix-Zeit sicher offen ist.
    pub open_at: Option<i64>,
    /// Zeit, für die `open` berechnet wird; ohne sie gilt `open_at`.
    pub time: Option<i64>,
    /// Versatz der Ortszeit zu UTC in Sekunden.
    pub tz_s: i32,
    pub limit: u32,
}

#[derive(Serialize, Deserialize, Clone, Debug, Default)]
#[serde(default)]
pub struct PlaceReq {
    pub id: String,
    pub time: Option<i64>,
    pub tz_s: i32,
}

#[derive(Serialize, Deserialize, Clone, Copy, Debug, PartialEq, Eq)]
#[serde(rename_all = "snake_case")]
pub enum Open {
    Open,
    Closed,
    Unknown,
}

/// Leere Texte: in OSM nicht angegeben.
#[derive(Serialize, Deserialize, Clone, Debug, PartialEq)]
pub struct Place {
    pub id: String,
    pub name: String,
    pub kind: String,
    /// OSM-Art, etwa `shop=books`.
    pub sub: String,
    pub area: String,
    pub at: LatLon,
    pub dist_m: Option<f64>,
    pub addr: String,
    pub brand: String,
    pub opening_hours: String,
    pub phone: String,
    /// Beginnt immer mit `http://` oder `https://`.
    pub website: String,
    /// `yes`, `limited`, `no` oder leer.
    pub wheelchair: String,
    /// Nur, wenn die Anfrage eine Zeit nennt.
    pub open: Option<Open>,
    /// Nächster Wechsel offen/zu in Ortszeit, `JJJJ-MM-TTThh:mm`.
    pub next: Option<String>,
}

// ---- Führung ----

#[derive(Serialize, Deserialize, Clone, Copy, Debug, Default)]
#[serde(default)]
pub struct Fix {
    pub at: LatLon,
    /// Genauigkeit in Metern (68 %).
    pub acc: f64,
    /// Unix-Zeit in Millisekunden.
    pub t: i64,
    pub speed: Option<f64>,
    pub bearing: Option<f64>,
}

/// Alles, was nach einem Prozess-Ende zum Weitermachen nötig ist (neben der Route selbst).
#[derive(Serialize, Deserialize, Clone, Debug, Default, PartialEq)]
#[serde(default)]
pub struct NavState {
    pub m: f64,
    pub off_since: Option<i64>,
    pub last_t: i64,
    /// Zuletzt angesagter Schritt und Stufe, damit nichts doppelt kommt.
    pub said_step: u32,
    pub said_stage: u8,
    pub said_poi: u32,
    pub walked_m: f64,
    pub started: i64,
    pub arrived: bool,
    /// Gemessenes Tempo relativ zur Planung, 1 = wie geplant.
    pub pace: f64,
    /// Marke der letzten echten Bewegung: Ort, Zeit und Fortschritt.
    pub last_at: Option<LatLon>,
    pub mark_t: i64,
    pub mark_m: f64,
    /// Weitester Fortschritt seit dem letzten Sprung.
    pub peak_m: f64,
    /// `WeakGps` wurde gemeldet.
    pub weak: bool,
    /// Geglättetes GPS-Tempo in m/s, falls das Gerät eines liefert.
    pub speed: Option<f64>,
}

#[derive(Serialize, Deserialize, Clone, Debug, PartialEq)]
#[serde(tag = "e", rename_all = "snake_case")]
pub enum NavEvent {
    /// `stage` 1 = Vorankündigung, 2 = jetzt.
    Turn { step: u32, stage: u8, dist_m: f64 },
    /// Schöner Punkt gleich voraus.
    Poi { idx: u32, dist_m: f64 },
    OffRoute,
    BackOnRoute,
    WeakGps,
    Arrived,
}

#[derive(Serialize, Deserialize, Clone, Debug, PartialEq)]
pub struct NavView {
    pub at: LatLon,
    /// Blickrichtung entlang der Route in Grad.
    pub bearing: f64,
    pub off_route: bool,
    pub off_m: f64,
    /// Index des nächsten Schritts.
    pub step: u32,
    pub step_dist_m: f64,
    pub left_m: f64,
    pub left_s: f64,
    pub events: Vec<NavEvent>,
    pub state: NavState,
}
