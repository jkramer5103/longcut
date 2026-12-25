# Architektur

## Entscheidungen
| Thema | Entscheidung | Grund |
|---|---|---|
| Routing | Eigener Rust-Kern (`core/`), derselbe auf dem Handy (JNI) und im Browser (WASM) | Schönheit je Kante, persönlicher Geschmack, Tageszeit und ein hartes Zeitbudget gleichzeitig; Belege in `research/routing.md` |
| Verfahren | Unlust `Σ t·(1−Schönheit+λ)` minimieren unter `Σ t ≤ Budget`; Lagrange, dann exakte Label-Suche | Auf kleinen Graphen beweisbar optimal, auf großen wird die Restlücke gemeldet |
| Karte | MapLibre Native (OpenGL), Protomaps-Auszug und Mapterhorn-Relief als PMTiles | Fertig schneidbar, offline, freie Lizenz; `research/karte.md` |
| Schnittstelle | JSON rein, JSON raus (`core/src/api.rs`) | Ein Vertrag für JNI und WASM |
| Daten | Code MITNC-1.0; Regionspakete ODbL 1.0 mit `NOTICE` | Share-Alike der OSM-Daten |

## Ordner
- `core/` Format, Kosten, Suche, Führung, Beschreibung. Keine Netz- oder Android-Abhängigkeit.
- `packer/` baut Regionen aus OSM und Rastern. Ein Programm mit Unterbefehlen.
- `ml/` Training und Prüfung des Schönheitsmodells (Python), Ergebnis `ml/model.json`.
- `jni/`, `wasm/` dünne Hüllen um `core::Engine`.
- `web/` Website mit dem Kern im Browser.
- `app/` Android (Kotlin, Compose).
- Rohdaten `~/build/umweg/data`, Kartenkacheln `~/build/umweg/maps`, fertige Regionen `~/build/umweg/regions/<id>/`.

## Region
`<id>/`: `graph.bin` (`core/src/format.rs`), `search.bin` (`core/src/search.rs`), `map-<datum>.pmtiles`, `relief-<datum>.pmtiles`, `region.json` (Name, Stand, Größen, SHA-256), `NOTICE`.
Ausschnitte (Süd, West, Nord, Ost) stehen in `packer/regions.json`.

## Ablauf im Packer
1. `osm.rs` liest die Auszüge, auf den Ausschnitt begrenzt.
2. `access.rs` leitet aus Tags die Zugangs-Bits je Profil ab (Regeln in `research/regeln.md`).
3. `graph.rs` zerlegt Wege an Kreuzungen, entfernt abgehängte Inseln je Profil, sortiert räumlich.
4. `features.rs`: `Env::new(bbox, …)` lädt Raster und OSM-Flächen; `Env::at(punkt)` liefert Merkmale für Kante (u8) und Modell (f32); `Model` wertet `ml/model.json` aus. Dieselbe Funktion erzeugt die Trainingsdaten für Großbritannien.
5. `search.rs` sammelt Orte, Straßen, Hausnummern, Kategorien.

## Kosten (`core/src/cost.rs`)
Zeit, Sicherheitszeit (gilt auch für „Direkt“) und Unlust. Gefährliche Straßen, unbeleuchtete abgelegene Wege nachts und Schieben haben feste Aufschläge, die Schönheit nicht ausgleichen kann. Der E-Scooter wird geschoben, wo Fahren verboten und Gehen erlaubt ist. `sac_scale` ab Stufe 3 ist gesperrt.

## Regeln für alle
- Kommentare und Texte deutsch, Bezeichner englisch, so wenig Code wie nötig.
- Keine Zahl in Doku oder App ohne Messung.
- Befehle kurz halten: Langes teilen und parallel oder im Hintergrund, höchstens ein schwerer Build gleichzeitig.

## Vertrag App ↔ Kern
Kotlin-Klasse `io.github.norobb.longcut.core.Native` (Bibliothek `liblongcut.so`, Crate `jni/`):
```kotlin
object Native {
    external fun open(root: String): Long          // Ordner mit <id>/graph.bin usw.; 0 = Fehler
    external fun call(handle: Long, req: ByteArray): ByteArray   // UTF-8-JSON, von jedem Thread
    external fun close(handle: Long)
}
```
Anfrage `{"m":"<Methode>","p":{…}}`, Antwort `{"ok":…}` oder `{"err":"<Err>"}`. Typen: `core/src/api.rs`.

| Methode | Eingabe | Ausgabe |
|---|---|---|
| `regions` | `{}` | `[Meta]` geladener Regionen |
| `reload` | `{}` | wie `regions`, nach Laden/Löschen eines Pakets |
| `route` | `RouteReq`, `via`: bis 10 Zwischenziele `[lat,lon]` in Reihenfolge | `Routes`; eine durchgehende Route, `skipped_via`: ausgelassene Nummern (>500 m vom Weg oder nicht erreichbar) |
| `round` | `RoundReq` | `Routes` (bis zu 3 Vorschläge, `kind` = `round`) |
| `search` | `SearchReq`; `q` darf auch Koordinaten sein (dezimal oder Grad/Minuten/Sekunden, `O` = Ost) | `[Hit]`; `kind` = `coordinate` auch ohne Region; `missing`: gefragte Hausnummer, die der Straße fehlt |
| `reverse` | `{"at":[lat,lon]}` | `Hit` oder `null` |
| `sun` | `{"at":[lat,lon],"time":unix}` | `{"az":…,"alt":…,"sunset":unix oder null}` |
| `nav_start` | `{"route":Route,"profile":…,"state":NavState?}` | `NavView` oder `null` |
| `nav_fix` | `Fix` | `NavView` |
| `nav_stop` | `{}` | `null` |

`route` und `round` rechnen 0,1–2 s: nie im Main-Thread, jeweils nur die neueste Anfrage zählt.

## App
- Paket `io.github.norobb.longcut`, minSdk 29, targetSdk 37, nur `arm64-v8a` (Release) und zusätzlich `x86_64` (Debug, Emulator).
- Regionspakete unter `filesDir/regions/<id>/`. Karte und Relief per `pmtiles://file://…`.
