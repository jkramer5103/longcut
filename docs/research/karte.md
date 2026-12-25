# Offline-Karte: Recherche

Alle Quellen abgerufen am **2026-12-25**, sofern nicht anders vermerkt (Kürzel „Abr. 25.12." = 2026-12-25).
„Selbst geprüft" = lokal ausgeführt/gemessen; „Schluss" = eigene Folgerung aus der Quelle; „nicht belegt" = keine Quelle gefunden.
Es wurde **nichts auf einem Android-Gerät getestet** und **kein Planetiler-Lauf** ausgeführt (Download > 50 MB).

## Empfehlung (Schluss aus dem Folgenden)

1. Renderer: `org.maplibre.gl:android-sdk-opengl:13.8.1`, per `AndroidView` eingebunden. Nicht `maplibre-compose` 0.22.0.
2. Karte: fertiger Protomaps-Build, per `pmtiles extract` auf die Bounding-Box geschnitten. Kein eigener Kachelbau nötig, solange das Schema reicht. Planetiler erst, wenn eigene Attribute in die Karte müssen.
3. Relief: Mapterhorn-Auszug z0-12 als zweite PMTiles, `raster-dem` im Style-JSON.
4. Schrift: Noto Sans aus `protomaps/basemaps-assets`, nur die benötigten Bereiche in `assets/`.

## 1. MapLibre Native Android

### Version, Artefakte, Lizenz
- Neueste stabile Version: **13.8.1** vom 2026-12-22. Die höher sortierten `2026.10.19-globe` / `2026.11.2-globe` sind Vorabversionen; deshalb **Version fest pinnen**, kein `+`/`latest`. (https://repo1.maven.org/maven2/org/maplibre/gl/android-sdk/maven-metadata.xml, https://github.com/maplibre/maplibre-native/releases, Abr. 25.12.)
- Artefakte: `android-sdk` = Vulkan (Standard seit 13.0.0), `android-sdk-opengl`, `android-sdk-vulkan`, `android-sdk-vulkan-opengl` (beides, Wahl zur Laufzeit), dazu `-debug` und `-with-plugin-api`. (https://github.com/maplibre/maplibre-native/blob/android-v13.8.1/platform/android/docs/artifacts.md, Abr. 25.12.)
- Die Doku empfiehlt den Vulkan-Standard, nennt OpenGL aber „longest track record" und Vulkan „newer, some open issues remain"; OpenGL läuft auf jedem Gerät, Vulkan ab API 24. (gleiche Quelle, Abr. 25.12.)
- AAR-Größe 13.8.1: opengl 16,0 MB, vulkan 18,8 MB, vulkan-opengl 33,9 MB; je vier ABIs. `libmaplibre.so` arm64 (opengl): 11,1 MB entpackt. (selbst geprüft, https://repo1.maven.org/maven2/org/maplibre/gl/android-sdk-opengl/13.8.1/, Abr. 25.12.)
- Lizenz BSD-2-Clause. (POM: https://repo1.maven.org/maven2/org/maplibre/gl/android-sdk/13.8.1/android-sdk-13.8.1.pom, Abr. 25.12.)
- **minSdk 23** (seit 12.0.0). Das Manifest bringt INTERNET, ACCESS_NETWORK_STATE, ACCESS_WIFI_STATE, COARSE/FINE_LOCATION mit; für eine reine Offline-App INTERNET ggf. mit `tools:node="remove"` entfernen (Schluss, ungetestet). (Manifest im AAR 13.8.1, selbst geprüft; https://github.com/maplibre/maplibre-native/blob/android-v13.8.1/platform/android/CHANGELOG.md, Abr. 25.12.)

### 16-KB-Seiten, Android 17
- 16 KB unterstützt seit 11.5.0. In 13.8.1 (opengl) haben alle LOAD-Segmente von arm64 und x86_64 Ausrichtung `0x4000`. (Changelog wie oben; `readelf` selbst geprüft, Abr. 25.12.)
- Android 17 (API 37): einziger Treffer mit „Android 17" im Titel ist #4331, Vulkan-Startabsturz im Emulator. Am 2026-10-25 meldet ein Nutzer: mit dem finalen API-37-Image nicht mehr reproduzierbar; das Issue ist noch offen. (https://github.com/maplibre/maplibre-native/issues/4331, Abr. 25.12.)
- Offizielle Zusage „unterstützt Android 17": nicht belegt. Die Test-App baut noch mit compile/targetSdk 35. (https://github.com/maplibre/maplibre-native/blob/android-v13.8.1/platform/android/MapLibreAndroidTestApp/build.gradle.kts, Abr. 25.12.)

### PMTiles lokal
- Syntax: `pmtiles://file://` + **absoluter Pfad**, also drei Schrägstriche: `pmtiles://file:///data/user/0/<paket>/files/hamburg-20261225.pmtiles`. Relative Pfade gehen nicht. Gilt für `vector`, `raster`, `raster-dem`. (https://github.com/maplibre/maplibre-native/blob/android-v13.8.1/platform/android/docs/data/PMTiles.md, Abr. 25.12.)
- Aus dem APK: `pmtiles://asset://name.pmtiles` oder `pmtiles://file:///android_asset/name.pmtiles`, mit Teilbereichs-Lesen **erst seit 13.7.1** (#4602). (Changelog, Abr. 25.12.)
- Seit wann: Changelog sagt **11.8.0** (#2882), die Doku-Seite sagt 11.7.0 (Widerspruch). Lokale Dateien praktisch erst ab **11.8.8**, vorher wurde der Bytebereich ignoriert und es kam zum Absturz (#3304). (Changelog; https://github.com/maplibre/maplibre-native/issues/3304, Abr. 25.12.)
- Kompression: nur `none` oder `gzip`; brotli/zstd wird abgelehnt. (https://github.com/maplibre/maplibre-native/blob/android-v13.8.1/platform/default/src/mln/storage/pmtiles_file_source.cpp, Abr. 25.12.)
- `pmtiles extract`-Dateien funktionieren auf Android. #4398 behauptete das Gegenteil und wurde vom Melder zurückgezogen (Kamera lag außerhalb des Ausschnitts). (https://github.com/maplibre/maplibre-native/issues/4398, Abr. 25.12.)
- `file://` läuft an der Ambient-Cache-Datenbank vorbei (Schluss aus https://github.com/maplibre/maplibre-native/blob/android-v13.8.1/platform/default/src/mln/storage/main_resource_loader.cpp, Abr. 25.12.).

### Offene Issues, die uns treffen
| Issue | Wirkung | Umgang |
|---|---|---|
| [#4852](https://github.com/maplibre/maplibre-native/issues/4852) | PMTiles-Quelle gibt Anfragen nie frei; berichtet: nativer Heap 138 auf 215 MB in 2 h bei mitlaufender Karte (gemessen mit maplibre-compose 0.20.0). Fix-PR [#4832](https://github.com/maplibre/maplibre-native/pull/4832) am 2026-10-27 **ohne Merge geschlossen**. Nachfolger [#4858](https://github.com/maplibre/maplibre-native/pull/4858) und [#5192](https://github.com/maplibre/maplibre-native/pull/5192) sind **offen**; Datei auf `main` identisch mit 13.8.1. #5192 misst auf iPhone 12: Zuwachs ca. 76 statt 10 MiB über 20 Schritte | Trifft lange Navigation direkt. Auf dem Gerät messen; Version beobachten |
| [#4421](https://github.com/maplibre/maplibre-native/issues/4421) | Verzeichnis-Cache wirft bei vielen gleichzeitigen Anfragen (Liste > 100 Einträge) noch benutzte Verzeichnisse weg; Meldung `Error parsing PMTiles directory: map::at: key not found`, Kacheln bleiben bis zur Neuanforderung leer. Auch mit regionalen Offline-Archiven auf Android berichtet (220 MB, zwei Quellen auf derselben Datei). Fix-PR [#4629](https://github.com/maplibre/maplibre-native/pull/4629) offen, in 13.8.1 nicht enthalten | Je Datei nur **eine** Quelle im Style; Log auf diese Meldung prüfen |
| [#4786](https://github.com/maplibre/maplibre-native/issues/4786) | Header/Verzeichnis je URL werden nie erneuert | Kartendatei **nie am selben Pfad ersetzen**, Datum in den Dateinamen |
| [#4462](https://github.com/maplibre/maplibre-native/issues/4462) | iOS 6.28: Archiv mit gzip-Verzeichnis lädt nicht. Ursache offen, Beispieldatei fehlt. Protomaps-Auszüge sind gzip/gzip (selbst geprüft) und laufen laut #4398 auf Android | Früh einmal auf dem Gerät prüfen |
| [#5191](https://github.com/maplibre/maplibre-native/issues/5191) | Vulkan 13.8.0, Mali: Hillshade ruckelt (60,4 auf 52,5 fps, 117 Aussetzer > 50 ms in 60 s) | spricht für OpenGL-Artefakt |
| [#5095](https://github.com/maplibre/maplibre-native/issues/5095) | Adreno: Hillshade falsch bei `hillshade-exaggeration` knapp unter 0,5 | Werte dort meiden |
| [#4279](https://github.com/maplibre/maplibre-native/issues/4279), [#4281](https://github.com/maplibre/maplibre-native/issues/4281) | Nähte zwischen Hillshade-Kacheln (Neuladen bzw. Überzoom) | Hillshade ab etwa z14 ausblenden |
| [#4357](https://github.com/maplibre/maplibre-native/issues/4357) | `RasterDemSource` in Kotlin kennt kein `encoding` | Quelle im Style-JSON definieren |
| [#4471](https://github.com/maplibre/maplibre-native/issues/4471) | Bei künstlich gesetztem `pixelRatio(3f)` verschwinden GeoJSON-Ebenen ab z16 | `pixelRatio` nicht überschreiben, Route bei z16+ prüfen |
| [#5037](https://github.com/maplibre/maplibre-native/issues/5037), [#5114](https://github.com/maplibre/maplibre-native/issues/5114) | Abstürze/verlorene Frames mit spezialisierter Location-Ebene | Position ggf. als eigene GeoJSON-Ebene |
| [#4771](https://github.com/maplibre/maplibre-native/issues/4771) | `vulkan-opengl` wählt auf manchen Geräten/Custom-ROMs fälschlich Vulkan und stürzt ab | reines OpenGL-Artefakt |

(alle Abr. 25.12.) Bereits behoben, Issue teils noch offen: `raster-dem` ignorierte Inline-`minzoom/maxzoom` (13.8.0, Fix-PR #4557, Issue #4885); Vulkan-Hillshade unsichtbar über Flächen (13.8.0, #4149). (Changelog, Abr. 25.12.)

### Glyphs und Sprites offline
- `asset://` und `file://` werden vom selben Lader bedient wie andere Ressourcen, also `"glyphs": "asset://fonts/{fontstack}/{range}.pbf"` und `"sprite": "asset://sprites/light"`. Prozentkodierung wird dekodiert, Ordnernamen mit Leerzeichen gehen. (https://github.com/maplibre/maplibre-native/blob/android-v13.8.1/platform/android/MapLibreAndroid/src/cpp/asset_manager_file_source.cpp, Abr. 25.12.; Beispiel selbst nicht auf Gerät getestet)
- **Falle:** `{fontstack}` ist die kommagetrennte Liste aller Schriften. `["Noto Sans Medium","Noto Sans Regular"]` sucht einen Ordner mit genau diesem Doppelnamen. Offline daher je Ebene nur **eine** Schrift in `text-font`. (https://github.com/maplibre/maplibre-native/blob/android-v13.8.1/src/mln/storage/resource.cpp, https://maplibre.org/maplibre-style-spec/glyphs/, Abr. 25.12.)
- Fehlende Glyph-Bereiche blockieren die Kachel seit 13.8.0 nicht mehr, die Zeichen fehlen einfach. (Changelog #4837, Abr. 25.12.)
- Android kann `glyphs` nicht weglassen und Systemschriften nutzen (#165 offen). Alternative `font-faces` (Schriftdateien direkt) gibt es ab 11.13.0. (https://github.com/maplibre/maplibre-style-spec/blob/main/src/reference/v8.json, Abr. 25.12.)

### Routenlinie einfärben
- `line-gradient` ist **nicht datengetrieben**: nur `line-progress`, nur GeoJSON-Quelle mit `lineMetrics: true`. Offener Wunsch: #4067. (https://github.com/maplibre/maplibre-style-spec/blob/main/src/reference/v8.json, https://github.com/maplibre/maplibre-native/issues/4067, Abr. 25.12.)
- `line-color` und `line-width` sind datengetrieben (`feature`, `feature-state`). (gleiche Spec-Quelle, Abr. 25.12.)
- Folgerung: „Schönheit" je Abschnitt = ein GeoJSON-Feature pro Abschnitt mit Attribut, gefärbt über `line-color`. Weiche Übergänge für **eine** Route: `line-gradient` mit aus den Messwerten erzeugten Stützstellen (Schluss).
- `line-gradient` zusammen mit `line-dasharray` geht ab 13.8.0. (Changelog #4725, Abr. 25.12.)

### Compose
- `maplibre-compose` **0.22.0** (2026-12-17) hat den C++-Kern durch `mln-rs` ersetzt, laut Release-Notes „an experimental Rust map rendering engine", rund 300k neue Zeilen, „bugs are still likely lurking". (https://github.com/maplibre/maplibre-compose/releases/tag/v0.22.0, Abr. 25.12.)
- Letzte Version mit C++-Kern: 0.21.0 (2026-12-03, über `maplibre-native-ffi`, nicht über `android-sdk`). Android-Status „Beta", Minor-Versionen dürfen brechen; 0.20 und 0.21 taten das. Lizenz BSD-3-Clause. (https://github.com/maplibre/maplibre-compose, Release-Notes v0.20.0/v0.21.0, POMs auf repo1.maven.org, Abr. 25.12.)
- `AndroidView` + `MapView`: offizielle API; `MapLibre.getInstance(context)` vor dem Erzeugen, Lifecycle-Aufrufe (onStart/onResume/onPause/onStop/onDestroy, onSaveInstanceState, onLowMemory) selbst weiterreichen. (https://github.com/maplibre/maplibre-native/blob/android-v13.8.1/platform/android/docs/getting-started.md, Abr. 25.12.)

## 2. Kartenpaket

### Weg A: fertigen Protomaps-Build schneiden (kleinster Aufwand)
- Tagesbuilds unter `https://build.protomaps.com/<JJJJMMTT>.pmtiles`; der Build vom 2026-12-25 hat 140,6 GB, Schema 4.15.2, z0-15. Vorgehalten werden die Builds der letzten Woche und der letzte je Patch-Version. Einmaliges Schneiden ist der dokumentierte Weg, Hotlinking ist unerwünscht. (https://build-metadata.protomaps.dev/builds.json, https://docs.protomaps.com/basemaps/downloads, Abr. 25.12.)
- Werkzeug `pmtiles` (go-pmtiles) **1.31.2** (2026-07-22), BSD-3-Clause, fertiges Linux-ARM64-Binary; auf diesem aarch64-Server lauffähig (selbst geprüft). (https://github.com/protomaps/go-pmtiles/releases, Abr. 25.12.)

```
pmtiles extract https://build.protomaps.com/20261225.pmtiles hamburg-20261225.pmtiles \
  --bbox=9.70,53.38,10.35,53.75 --maxzoom=14   # --dry-run zeigt nur die Größe
```
Die Datums-URL verschwindet nach etwa einer Woche; vor dem Schneiden das neueste `key` aus `builds.json` nehmen, nicht fest eintragen.

- **Gemessen** (Dry-Run, 2026-12-25, diese Box um Hamburg): **z14 = 28 MB** (1 301 Kacheln), **z15 = 64 MB** (4 839 Kacheln), je unter 5 s Ermittlung. Alternativ `--region=<GeoJSON-Polygon>`.
- Ein kleiner echter Auszug (2,5 MB) bestand `pmtiles verify`; Verzeichnis und Kacheln sind gzip, Inhalt MVT (selbst geprüft).

### Weg B: Planetiler
- Neueste Version **0.11.2** (2026-12-08), Apache-2.0. (https://github.com/onthegomap/planetiler/releases, Abr. 25.12.)
- **Java 25+** seit 0.11.0. Alternativ Einzelprogramm mit eingebautem Java, auch `planetiler_linux_arm64.tar.gz` (111 MB). ARM64 also offiziell. Hier ist OpenJDK 25.0.2 vorhanden, die jar (91 MB) reicht. (Release-Seite; https://github.com/onthegomap/planetiler/blob/v0.11.2/README.md; `java -version` selbst geprüft, Abr. 25.12.)
- Begrenzen: `--bounds=minLon,minLat,maxLon,maxLat` oder `--polygon=datei.poly`; `--maxzoom` Standard 14, höchstens 16; Ausgabeformat folgt der Endung `.pmtiles`. (https://github.com/onthegomap/planetiler/blob/v0.11.2/planetiler-core/src/main/java/com/onthegomap/planetiler/config/PlanetilerConfig.java, Abr. 25.12.)

```
java -Xmx1g -jar planetiler.jar --area=hamburg --bounds=9.70,53.38,10.35,53.75 \
  --maxzoom=14 --output=hamburg.pmtiles          # OpenMapTiles
java -Xmx1g -jar planetiler.jar shortbread --shortbread_version=1.1 --area=hamburg --output=hamburg.pmtiles
```
(aus der Doku zusammengesetzt, nicht ausgeführt. Der Geofabrik-Auszug Hamburg endet an der Landesgrenze; für das Umland zusätzlich Schleswig-Holstein/Niedersachsen nötig.)

- Seit 0.11.0 werden aus Parquet-Dateien nur die Teile im Kartenausschnitt geladen: Monaco-Erstlauf 42 MB statt 1,45 GB, Heap 64 MB statt 1 GB. Wert für Hamburg: nicht belegt. (https://github.com/onthegomap/planetiler/releases/tag/v0.11.0, Abr. 25.12.)
- Bedarf: Heap etwa 0,5x PBF, Platte 1 GB + 5-10x PBF. (README, Abr. 25.12.)

| Eingabe | volle Größe (HTTP HEAD, 2026-12-25) |
|---|---|
| Wasserflächen Parquet, https://planetiler.onthegomap.com/water_polygons.parquet | 793 MB (nur Ausschnitt nötig) |
| Wasserflächen Shapefile, https://osmdata.openstreetmap.de/download/water-polygons-split-3857.zip | 938 MB |
| Seemittellinien, https://planetiler.onthegomap.com/lake_centerline.parquet | 68 MB (OpenMapTiles) |
| Natural Earth, https://naciscdn.org/naturalearth/packages/natural_earth_vector.zip | 587 MB voll |
| Natural Earth SQLite, https://naciscdn.org/naturalearth/packages/natural_earth_vector.sqlite.zip | 434 MB (ab 0.11 für OpenMapTiles nicht mehr nutzbar) |
| OSM Hamburg / Schleswig-Holstein / Niedersachsen, https://download.geofabrik.de/europe/germany/ | 54 / 160 / 513 MB |

Shortbread braucht nur OSM und Wasserflächen. (README, Abr. 25.12.)

### Schema-Vergleich
| | OpenMapTiles | Protomaps Basemap | Shortbread |
|---|---|---|---|
| Schema-Lizenz | CC-BY 4.0 (Code BSD-3) | Code BSD-3, Design CC0, Schema-Herkunft Tilezen (MIT) | CC0 |
| Pflichtangabe am Kartenrand | **© OpenMapTiles + © OpenStreetMap contributors** | **© OpenStreetMap**; Protomaps-Nennung erbeten, nicht Pflicht | **© OpenStreetMap** |
| Weitere Daten | Natural Earth (gemeinfrei) | Natural Earth; bei Ebene `landcover` ESA WorldCover (CC-BY 4.0) | keine Pflichtquelle |
| Fertige Kacheln zum Schneiden | nicht geprüft | ja, täglich | nicht geprüft |
| Fertige Styles | nicht geprüft | `@protomaps/basemaps` 5.7.2, BSD-3 | `versatiles-style` 9.1.3, MIT |
| Besonderheit | größtes Ökosystem (nicht belegt) | bis z15 | 1.1 (2026-08-17) hat `foot`/`bicycle` als yes/limited/no an Straßen ab z13 |

Quellen (Abr. 25.12.): https://github.com/openmaptiles/openmaptiles/blob/master/LICENSE.md · https://github.com/protomaps/basemaps/blob/main/README.md · https://github.com/protomaps/basemaps/blob/main/LICENSE_DATA.md · https://github.com/shortbread-tiles/shortbread-docs · https://github.com/versatiles-org/planetiler-shortbread · https://github.com/versatiles-org/versatiles-style · https://registry.npmjs.org/@protomaps/basemaps/latest

- OSM-Nennung in Apps: Kartenecke üblich; auch Startbildschirm oder einklappbar (nach 5 s oder Interaktion) erlaubt, wenn die Lizenzangabe über „(i)" oder „Über" auffindbar bleibt. (https://osmfoundation.org/wiki/Licence/Attribution_Guidelines, Abr. 25.12.)
- Die Protomaps-Styles sind für MapLibre GL JS erzeugt; ob jeder Ausdruck in Native läuft, ist nicht belegt. Einmal laden und Log prüfen.

## 3. Schrift-Glyphs
- **`protomaps/basemaps-assets`**: Noto Sans Regular, Medium, Italic (je 256 Bereiche: 6,2 / 3,6 / 1,2 MB) und `Noto Sans Devanagari Regular v1` (0,4 MB; vom Protomaps-Style 5.7.2 für Devanagari-Namen angefordert, sonst unnötig), **OFL 1.1**; Sprites v4 dazu MIT-abgeleitet, 6-29 KB je Bogen. (https://github.com/protomaps/basemaps-assets, Abr. 25.12.)
- Für Deutsch und westliche Namen reichen die Bereiche 0-255, 256-511, 7680-7935, 8192-8447: zusammen rund **0,4 MB je Schnitt** (Regular: 76+128+135+64 KB). (Größen aus der GitHub-Tree-API, Abr. 25.12.; Auswahl = Schluss)
- **`versatiles-fonts` 3.2.0** (2026-12-08): u. a. `roboto.tar.gz` 2,0 MB, Fira Sans, Lato, Open Sans, Source Sans 3; Repo MIT, Schriften OFL (Roboto dort als Apache 2.0 geführt). Ordnernamen in der Form `noto_sans_regular`. (https://github.com/versatiles-org/versatiles-fonts, Abr. 25.12.)
- **Roboto Flex** und **Google Sans Flex**: beide in Google Fonts unter **OFL**, als variable TTF (`RobotoFlex[GRAD,opsz,slnt,wdth,wght].ttf` u. a.; `GoogleSansFlex[ROND,opsz,slnt,wdth,wght].ttf`). (https://github.com/google/fonts/tree/main/ofl/robotoflex, https://github.com/google/fonts/tree/main/ofl/googlesansflex, Abr. 25.12.) Fertige PBF-Glyphs davon: in den geprüften Sammlungen nicht enthalten.
- Selbst erzeugen: `versatiles_glyphs` 0.13.0 (2026-12-18, Rust, Linux-ARM64-Binary). Variable Schriften werden nur in der Standardinstanz gerendert, daher vorher mit `fonttools varLib.instancer` feste Schnitte erzeugen. (https://github.com/versatiles-org/versatiles-glyphs-rs, Abr. 25.12.) Alternative `maplibre/font-maker` (BSD-3, Web-Oberfläche oder selbst kompiliertes CLI). (https://github.com/maplibre/font-maker, Abr. 25.12.)
- OFL-Text der Schrift in die App aufnehmen; bei Nutzung der Protomaps-Sprites auch den MIT-Hinweis von Tangram Icons (Mapzen, Linux Foundation). (https://github.com/protomaps/basemaps/blob/main/LICENSE_DATA.md, Abr. 25.12.)
- Jede Symbol-Ebene braucht ein ausdrückliches `text-font`: Der Standard ist `Open Sans Regular, Arial Unicode MS Regular` und fehlt offline. (Style-Spec v8.json, Abr. 25.12.)

## 4. Relief / Hillshade
- **Mapterhorn** 0.0.13 (2026-09-11): Terrarium-kodierte WebP-Kacheln, verlustfrei, **512 px**, als PMTiles. `planet.pmtiles` z0-12 (356 GB), z13-17 je Regionsdatei; Hamburg liegt in `6-33-20.pmtiles` (62 GB). (https://mapterhorn.com/data-access/, https://download.mapterhorn.com/download_urls.json, Abr. 25.12.)
- **Gemessen** (Dry-Run, gleiche Hamburg-Box): z0-11 = 2,9 MB, **z0-12 = 6,8 MB**, z13 zusätzlich 16 MB, z13-14 zusätzlich 75 MB.

```
pmtiles extract https://download.mapterhorn.com/planet.pmtiles relief-hamburg.pmtiles --bbox=9.70,53.38,10.35,53.75
```
```json
"relief": { "type": "raster-dem", "url": "pmtiles://file:///…/relief-hamburg.pmtiles", "tileSize": 512, "encoding": "terrarium" }
```
- `encoding` **muss** im Style stehen, sonst gilt Mapbox-Kodierung (falsche Höhen). `tileSize` ist entbehrlich, der Standard ist in Spec und Native bereits 512; Native liest beide Angaben auch bei `url`-Quellen. (https://github.com/maplibre/maplibre-native/blob/android-v13.8.1/src/mln/style/conversion/source.cpp, Style-Spec v8.json, Abr. 25.12.)
- Lizenz: Code BSD-3; Daten je Quelle, keine eigene Mapterhorn-Lizenz. Laut FAQ ist „CC-BY-artig, ohne NC/SA“ das **Ziel** („we aim“), **Offline-Speicherung erlaubt** „to the best of our knowledge“, also keine Zusage; Verweis auf https://mapterhorn.com/attribution genügt. Hier relevant: Hamburg DGM1 (dl-de/by-2-0, LGV), Schleswig-Holstein (CC BY 4.0, GeoBasis-DE/LVermGeo SH), Niedersachsen (CC BY 4.0, LGLN), Copernicus GLO-30. (https://mapterhorn.com/faq/, https://download.mapterhorn.com/attribution.json, Abr. 25.12.) Offline: Quellen als Text in „Über" ablegen, nicht nur verlinken (Schluss).
- **AWS Terrain Tiles / Terrarium (Tilezen Joerd)**: PNG, meist 256 px, lange Pflichtliste von Quellenangaben, für Europa EU-DEM. Mapterhorn dokumentiert den Umstieg davon. (https://github.com/tilezen/joerd/blob/master/docs/attribution.md, https://github.com/mapterhorn/mapterhorn, Abr. 25.12.)
- Selbst erzeugen: `rio-pmtiles` 1.2.2 (2026-09-14, MIT) schreibt Raster als PMTiles, `rio-rgbify` 0.4.0 (2022, BSD) kodiert Höhen als RGB. Für uns unnötig. (https://pypi.org/project/rio-pmtiles/, https://pypi.org/project/rio-rgbify/, Abr. 25.12.)
- Höhenwerte fürs Routing (Steigung) können aus denselben Terrarium-Kacheln kommen: Höhe = R*256 + G + B/256 - 32768 (https://github.com/tilezen/joerd/blob/master/docs/formats.md, Abr. 25.12.).

## Offen / zu prüfen
1. Speicherwachstum (#4852) und leere Kacheln (#4421) auf echtem Gerät bei 1-2 h Navigation.
2. Laden von Karte + Relief per `pmtiles://file://` mit OpenGL auf Android 17.
3. Protomaps-Style in Native ohne Fehler im Log.
4. Ob INTERNET-Berechtigung ohne Nebenwirkung entfernt werden kann.

## Gegenprüfung 2026-12-25
Jeweils an der Primärquelle geprüft (Maven Central, GitHub-Quelltext/Issues, Hersteller-Doku), Abruf 2026-12-25.

**Geprüft, nicht widerlegt**
1. MapLibre 13.8.1 (2026-12-22) ist die neueste stabile Version; Maven-`latest`/`release` zeigt auf die Vorabversion `2026.11.2-globe`, also fest pinnen. BSD-2-Clause laut POM.
2. AAR `android-sdk-opengl:13.8.1`: minSdk 23, 15 975 688 Byte, LOAD-Ausrichtung `0x4000` bei arm64 und x86_64 (AAR geladen, `readelf`); verlangt compileSdk ≥ 34.
3. `android-sdk` = Vulkan seit 13.0.0; OpenGL nur als `-opengl` bzw. `-vulkan-opengl`.
4. `pmtiles://file://` + absoluter Pfad, `pmtiles://asset://` mit Teilbereichs-Lesen ab 13.7.1, nur none/gzip (Doku, Changelog, Quelltext).
5. `file://`-Anfragen gehen im Quelltext nicht durch die Ambient-Cache-Datenbank.
6. `line-gradient` nur mit `line-progress` und `lineMetrics`; `line-color` datengetrieben (Spec).
7. `maplibre-compose` 0.22.0 nutzt `mln-rs` („experimental“), 0.21.0 noch MapLibre Native.
8. Protomaps: Build 20261225 abrufbar (HTTP 200, 140,57 GB, 4.15.2); Code BSD-3, Design CC0, Kacheln ODbL, „© OpenStreetMap“ Pflicht, Protomaps-Nennung freiwillig.
9. Dry-Runs wiederholt: Karte z14 28 MB / z15 64 MB, Relief z0-11 2,9 MB / z0-12 6,8 MB, identisch.
10. OpenMapTiles verlangt sichtbare Nennung (CC-BY 4.0), Shortbread ist CC0; Shortbread 1.1 hat `foot`/`bicycle` als yes/limited/no ab z13.
11. Planetiler 0.11.2, go-pmtiles 1.31.2 jeweils mit Linux-ARM64-Paket; Planetiler-jar braucht Java 25+; `planetiler shortbread` ist dokumentiert.
12. Mapterhorn 0.0.13, 512 px WebP Terrarium, Hamburg in `6-33-20.pmtiles` (62,1 GB); Landesquellen und Lizenzen laut `attribution.json`.

**Korrigiert / ergänzt**
- #4852: Es gibt zwei offene Nachfolge-PRs (#4858, #5192); bisher las es sich, als sei die Behebung aufgegeben.
- Neu: #4421 (leere Kacheln durch Verzeichnis-Cache), betrifft auch regionale Offline-Archive.
- `raster-dem`-Fix in 13.8.0 ist PR #4557, #4885 ist nur das Issue.
- `tileSize: 512` ist Standard und keine Pflichtangabe; Pflicht ist nur `encoding`.
- Mapterhorn-FAQ nennt ein Ziel, keine Lizenzgarantie.
- `basemaps-assets` enthält zusätzlich eine Devanagari-Schrift, die der Protomaps-Style anspricht; MIT-Hinweis für Sprites; `text-font`-Standard; Datums-URL läuft ab.

**Nicht belegbar**
- Zusage für Android 17 (API 37): keine. In #4331 läuft nur die **Vulkan**-Test-App auf dem API-37-Emulator; für das OpenGL-Artefakt fand sich kein Beleg.
- Speicherwachstum #4852 mit dem Android-SDK 13.8.1 selbst: keine Messung gefunden (Messungen: maplibre-compose 0.20.0, iOS 7.0.0).
- Fehlerfreier Lauf des Protomaps-Styles in Native und Entfernen der INTERNET-Berechtigung: weiterhin nur am Gerät zu klären.
- Nicht erneut geprüft: Planetiler-Eingabegrößen (außer Wasserflächen), `rio-*`, Joerd, `versatiles_glyphs`-Verhalten bei variablen Schriften, fps-Zahlen aus #5191.
