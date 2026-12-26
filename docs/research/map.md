# Offline map: research

All sources accessed on **2026-12-25**, unless noted otherwise (abbreviation “acc. 25.12.” = 2026-12-25).
“Self-checked” = run/measured locally; “inference” = own conclusion from the source; “not verified” = no source found.
**Nothing was tested on an Android device** and **no Planetiler run** was carried out (download > 50 MB).

## Recommendation (inference from what follows)

1. Renderer: `org.maplibre.gl:android-sdk-opengl:13.8.1`, embedded via `AndroidView`. Not `maplibre-compose` 0.22.0.
2. Map: ready-made Protomaps build, cut to the bounding box with `pmtiles extract`. No own tile build needed as long as the schema is sufficient. Planetiler only once own attributes have to go into the map.
3. Relief: Mapterhorn extract z0-12 as a second PMTiles, `raster-dem` in the style JSON.
4. Font: Noto Sans from `protomaps/basemaps-assets`, only the required ranges in `assets/`.

## 1. MapLibre Native Android

### Version, artifacts, licence
- Latest stable version: **13.8.1** of 2026-12-22. The higher-sorting `2026.10.19-globe` / `2026.11.2-globe` are pre-releases; therefore **pin the version**, no `+`/`latest`. (https://repo1.maven.org/maven2/org/maplibre/gl/android-sdk/maven-metadata.xml, https://github.com/maplibre/maplibre-native/releases, acc. 25.12.)
- Artifacts: `android-sdk` = Vulkan (default since 13.0.0), `android-sdk-opengl`, `android-sdk-vulkan`, `android-sdk-vulkan-opengl` (both, chosen at runtime), plus `-debug` and `-with-plugin-api`. (https://github.com/maplibre/maplibre-native/blob/android-v13.8.1/platform/android/docs/artifacts.md, acc. 25.12.)
- The docs recommend the Vulkan default, but say OpenGL has the “longest track record” and Vulkan is “newer, some open issues remain”; OpenGL runs on every device, Vulkan from API 24. (same source, acc. 25.12.)
- AAR size 13.8.1: opengl 16.0 MB, vulkan 18.8 MB, vulkan-opengl 33.9 MB; four ABIs each. `libmaplibre.so` arm64 (opengl): 11.1 MB unpacked. (self-checked, https://repo1.maven.org/maven2/org/maplibre/gl/android-sdk-opengl/13.8.1/, acc. 25.12.)
- Licence BSD-2-Clause. (POM: https://repo1.maven.org/maven2/org/maplibre/gl/android-sdk/13.8.1/android-sdk-13.8.1.pom, acc. 25.12.)
- **minSdk 23** (since 12.0.0). The manifest brings INTERNET, ACCESS_NETWORK_STATE, ACCESS_WIFI_STATE, COARSE/FINE_LOCATION; for a purely offline app, possibly remove INTERNET with `tools:node="remove"` (inference, untested). (manifest in the AAR 13.8.1, self-checked; https://github.com/maplibre/maplibre-native/blob/android-v13.8.1/platform/android/CHANGELOG.md, acc. 25.12.)

### 16 KB pages, Android 17
- 16 KB supported since 11.5.0. In 13.8.1 (opengl) all LOAD segments of arm64 and x86_64 have alignment `0x4000`. (changelog as above; `readelf` self-checked, acc. 25.12.)
- Android 17 (API 37): the only hit with “Android 17” in the title is #4331, a Vulkan startup crash in the emulator. On 2026-10-25 a user reports: no longer reproducible with the final API 37 image; the issue is still open. (https://github.com/maplibre/maplibre-native/issues/4331, acc. 25.12.)
- Official statement “supports Android 17”: not verified. The test app still builds with compile/targetSdk 35. (https://github.com/maplibre/maplibre-native/blob/android-v13.8.1/platform/android/MapLibreAndroidTestApp/build.gradle.kts, acc. 25.12.)

### Local PMTiles
- Syntax: `pmtiles://file://` + **absolute path**, i.e. three slashes: `pmtiles://file:///data/user/0/<package>/files/hamburg-20261225.pmtiles`. Relative paths do not work. Applies to `vector`, `raster`, `raster-dem`. (https://github.com/maplibre/maplibre-native/blob/android-v13.8.1/platform/android/docs/data/PMTiles.md, acc. 25.12.)
- From the APK: `pmtiles://asset://name.pmtiles` or `pmtiles://file:///android_asset/name.pmtiles`, with range reads **only since 13.7.1** (#4602). (changelog, acc. 25.12.)
- Since when: the changelog says **11.8.0** (#2882), the docs page says 11.7.0 (contradiction). Local files practically only from **11.8.8**; before that the byte range was ignored and it crashed (#3304). (changelog; https://github.com/maplibre/maplibre-native/issues/3304, acc. 25.12.)
- Compression: only `none` or `gzip`; brotli/zstd is rejected. (https://github.com/maplibre/maplibre-native/blob/android-v13.8.1/platform/default/src/mln/storage/pmtiles_file_source.cpp, acc. 25.12.)
- `pmtiles extract` files work on Android. #4398 claimed otherwise and was withdrawn by the reporter (the camera was outside the extract). (https://github.com/maplibre/maplibre-native/issues/4398, acc. 25.12.)
- `file://` bypasses the ambient cache database (inference from https://github.com/maplibre/maplibre-native/blob/android-v13.8.1/platform/default/src/mln/storage/main_resource_loader.cpp, acc. 25.12.).

### Open issues that affect us
| Issue | Effect | Handling |
|---|---|---|
| [#4852](https://github.com/maplibre/maplibre-native/issues/4852) | PMTiles source never releases requests; reported: native heap 138 to 215 MB in 2 h with the map following along (measured with maplibre-compose 0.20.0). Fix PR [#4832](https://github.com/maplibre/maplibre-native/pull/4832) **closed without merge** on 2026-10-27. Successors [#4858](https://github.com/maplibre/maplibre-native/pull/4858) and [#5192](https://github.com/maplibre/maplibre-native/pull/5192) are **open**; the file on `main` is identical to 13.8.1. #5192 measures on an iPhone 12: growth about 76 instead of 10 MiB over 20 steps | Directly affects long navigation. Measure on the device; watch the version |
| [#4421](https://github.com/maplibre/maplibre-native/issues/4421) | With many simultaneous requests (list > 100 entries) the directory cache throws away directories still in use; message `Error parsing PMTiles directory: map::at: key not found`, tiles stay empty until requested again. Also reported with regional offline archives on Android (220 MB, two sources on the same file). Fix PR [#4629](https://github.com/maplibre/maplibre-native/pull/4629) open, not included in 13.8.1 | Only **one** source per file in the style; check the log for this message |
| [#4786](https://github.com/maplibre/maplibre-native/issues/4786) | Header/directory per URL are never refreshed | **Never replace a map file at the same path**, put the date in the file name |
| [#4462](https://github.com/maplibre/maplibre-native/issues/4462) | iOS 6.28: archive with gzip directory does not load. Cause open, sample file missing. Protomaps extracts are gzip/gzip (self-checked) and work on Android according to #4398 | Check once on the device early |
| [#5191](https://github.com/maplibre/maplibre-native/issues/5191) | Vulkan 13.8.0, Mali: hillshade stutters (60.4 to 52.5 fps, 117 dropouts > 50 ms in 60 s) | argues for the OpenGL artifact |
| [#5095](https://github.com/maplibre/maplibre-native/issues/5095) | Adreno: hillshade wrong with `hillshade-exaggeration` just below 0.5 | Avoid values there |
| [#4279](https://github.com/maplibre/maplibre-native/issues/4279), [#4281](https://github.com/maplibre/maplibre-native/issues/4281) | Seams between hillshade tiles (on reload or overzoom) | Fade out hillshade from about z14 |
| [#4357](https://github.com/maplibre/maplibre-native/issues/4357) | `RasterDemSource` in Kotlin knows no `encoding` | Define the source in the style JSON |
| [#4471](https://github.com/maplibre/maplibre-native/issues/4471) | With an artificially set `pixelRatio(3f)`, GeoJSON layers disappear from z16 | Do not override `pixelRatio`, check the route at z16+ |
| [#5037](https://github.com/maplibre/maplibre-native/issues/5037), [#5114](https://github.com/maplibre/maplibre-native/issues/5114) | Crashes/lost frames with the specialised location layer | Possibly draw the position as an own GeoJSON layer |
| [#4771](https://github.com/maplibre/maplibre-native/issues/4771) | On some devices/custom ROMs `vulkan-opengl` wrongly picks Vulkan and crashes | pure OpenGL artifact |

(all acc. 25.12.) Already fixed, issue partly still open: `raster-dem` ignored inline `minzoom/maxzoom` (13.8.0, fix PR #4557, issue #4885); Vulkan hillshade invisible over fills (13.8.0, #4149). (changelog, acc. 25.12.)

### Glyphs and sprites offline
- `asset://` and `file://` are served by the same loader as other resources, so `"glyphs": "asset://fonts/{fontstack}/{range}.pbf"` and `"sprite": "asset://sprites/light"`. Percent-encoding is decoded, folder names with spaces work. (https://github.com/maplibre/maplibre-native/blob/android-v13.8.1/platform/android/MapLibreAndroid/src/cpp/asset_manager_file_source.cpp, acc. 25.12.; example itself not tested on a device)
- **Trap:** `{fontstack}` is the comma-separated list of all fonts. `["Noto Sans Medium","Noto Sans Regular"]` looks for a folder with exactly that double name. So offline use only **one** font per layer in `text-font`. (https://github.com/maplibre/maplibre-native/blob/android-v13.8.1/src/mln/storage/resource.cpp, https://maplibre.org/maplibre-style-spec/glyphs/, acc. 25.12.)
- Missing glyph ranges no longer block the tile since 13.8.0, the characters are simply missing. (changelog #4837, acc. 25.12.)
- Android cannot omit `glyphs` and use system fonts (#165 open). The alternative `font-faces` (font files directly) is available from 11.13.0. (https://github.com/maplibre/maplibre-style-spec/blob/main/src/reference/v8.json, acc. 25.12.)

### Colouring the route line
- `line-gradient` is **not data-driven**: only `line-progress`, only a GeoJSON source with `lineMetrics: true`. Open feature request: #4067. (https://github.com/maplibre/maplibre-style-spec/blob/main/src/reference/v8.json, https://github.com/maplibre/maplibre-native/issues/4067, acc. 25.12.)
- `line-color` and `line-width` are data-driven (`feature`, `feature-state`). (same spec source, acc. 25.12.)
- Conclusion: “scenicness” per section = one GeoJSON feature per section with an attribute, coloured via `line-color`. Smooth transitions for **one** route: `line-gradient` with stops generated from the measured values (inference).
- `line-gradient` together with `line-dasharray` works from 13.8.0. (changelog #4725, acc. 25.12.)

### Compose
- `maplibre-compose` **0.22.0** (2026-12-17) replaced the C++ core with `mln-rs`, according to the release notes “an experimental Rust map rendering engine”, around 300k new lines, “bugs are still likely lurking”. (https://github.com/maplibre/maplibre-compose/releases/tag/v0.22.0, acc. 25.12.)
- Last version with the C++ core: 0.21.0 (2026-12-03, via `maplibre-native-ffi`, not via `android-sdk`). Android status “Beta”, minor versions may break; 0.20 and 0.21 did. Licence BSD-3-Clause. (https://github.com/maplibre/maplibre-compose, release notes v0.20.0/v0.21.0, POMs on repo1.maven.org, acc. 25.12.)
- `AndroidView` + `MapView`: official API; `MapLibre.getInstance(context)` before creation, forward lifecycle calls (onStart/onResume/onPause/onStop/onDestroy, onSaveInstanceState, onLowMemory) yourself. (https://github.com/maplibre/maplibre-native/blob/android-v13.8.1/platform/android/docs/getting-started.md, acc. 25.12.)

## 2. Map package

### Option A: cut a ready-made Protomaps build (least effort)
- Daily builds at `https://build.protomaps.com/<YYYYMMDD>.pmtiles`; the build of 2026-12-25 is 140.6 GB, schema 4.15.2, z0-15. Kept are the builds of the last week and the last one per patch version. Cutting once is the documented way, hotlinking is unwanted. (https://build-metadata.protomaps.dev/builds.json, https://docs.protomaps.com/basemaps/downloads, acc. 25.12.)
- Tool `pmtiles` (go-pmtiles) **1.31.2** (2026-07-22), BSD-3-Clause, ready-made Linux ARM64 binary; runs on this aarch64 server (self-checked). (https://github.com/protomaps/go-pmtiles/releases, acc. 25.12.)

```
pmtiles extract https://build.protomaps.com/20261225.pmtiles hamburg-20261225.pmtiles \
  --bbox=9.70,53.38,10.35,53.75 --maxzoom=14   # --dry-run only shows the size
```
The dated URL disappears after about a week; before cutting, take the newest `key` from `builds.json`, do not hard-code it.

- **Measured** (dry run, 2026-12-25, this box around Hamburg): **z14 = 28 MB** (1,301 tiles), **z15 = 64 MB** (4,839 tiles), each under 5 s to determine. Alternatively `--region=<GeoJSON polygon>`.
- A small real extract (2.5 MB) passed `pmtiles verify`; directory and tiles are gzip, content MVT (self-checked).

### Option B: Planetiler
- Latest version **0.11.2** (2026-12-08), Apache-2.0. (https://github.com/onthegomap/planetiler/releases, acc. 25.12.)
- **Java 25+** since 0.11.0. Alternatively a standalone program with built-in Java, also `planetiler_linux_arm64.tar.gz` (111 MB). So ARM64 is official. OpenJDK 25.0.2 is available here, the jar (91 MB) is enough. (release page; https://github.com/onthegomap/planetiler/blob/v0.11.2/README.md; `java -version` self-checked, acc. 25.12.)
- Limiting: `--bounds=minLon,minLat,maxLon,maxLat` or `--polygon=file.poly`; `--maxzoom` default 14, at most 16; output format follows the `.pmtiles` extension. (https://github.com/onthegomap/planetiler/blob/v0.11.2/planetiler-core/src/main/java/com/onthegomap/planetiler/config/PlanetilerConfig.java, acc. 25.12.)

```
java -Xmx1g -jar planetiler.jar --area=hamburg --bounds=9.70,53.38,10.35,53.75 \
  --maxzoom=14 --output=hamburg.pmtiles          # OpenMapTiles
java -Xmx1g -jar planetiler.jar shortbread --shortbread_version=1.1 --area=hamburg --output=hamburg.pmtiles
```
(pieced together from the docs, not run. The Geofabrik Hamburg extract ends at the state border; the surroundings additionally need Schleswig-Holstein/Niedersachsen.)

- Since 0.11.0 only the parts of Parquet files within the map extract are loaded: Monaco first run 42 MB instead of 1.45 GB, heap 64 MB instead of 1 GB. Figure for Hamburg: not verified. (https://github.com/onthegomap/planetiler/releases/tag/v0.11.0, acc. 25.12.)
- Requirements: heap about 0.5x PBF, disk 1 GB + 5-10x PBF. (README, acc. 25.12.)

| Input | full size (HTTP HEAD, 2026-12-25) |
|---|---|
| Water polygons Parquet, https://planetiler.onthegomap.com/water_polygons.parquet | 793 MB (only the extract needed) |
| Water polygons Shapefile, https://osmdata.openstreetmap.de/download/water-polygons-split-3857.zip | 938 MB |
| Lake centrelines, https://planetiler.onthegomap.com/lake_centerline.parquet | 68 MB (OpenMapTiles) |
| Natural Earth, https://naciscdn.org/naturalearth/packages/natural_earth_vector.zip | 587 MB full |
| Natural Earth SQLite, https://naciscdn.org/naturalearth/packages/natural_earth_vector.sqlite.zip | 434 MB (no longer usable for OpenMapTiles from 0.11) |
| OSM Hamburg / Schleswig-Holstein / Niedersachsen, https://download.geofabrik.de/europe/germany/ | 54 / 160 / 513 MB |

Shortbread needs only OSM and water polygons. (README, acc. 25.12.)

### Schema comparison
| | OpenMapTiles | Protomaps Basemap | Shortbread |
|---|---|---|---|
| Schema licence | CC-BY 4.0 (code BSD-3) | code BSD-3, design CC0, schema origin Tilezen (MIT) | CC0 |
| Mandatory credit at the map edge | **© OpenMapTiles + © OpenStreetMap contributors** | **© OpenStreetMap**; Protomaps credit requested, not mandatory | **© OpenStreetMap** |
| Further data | Natural Earth (public domain) | Natural Earth; with the `landcover` layer ESA WorldCover (CC-BY 4.0) | no mandatory source |
| Ready-made tiles to cut | not checked | yes, daily | not checked |
| Ready-made styles | not checked | `@protomaps/basemaps` 5.7.2, BSD-3 | `versatiles-style` 9.1.3, MIT |
| Distinctive feature | largest ecosystem (not verified) | up to z15 | 1.1 (2026-08-17) has `foot`/`bicycle` as yes/limited/no on roads from z13 |

Sources (acc. 25.12.): https://github.com/openmaptiles/openmaptiles/blob/master/LICENSE.md · https://github.com/protomaps/basemaps/blob/main/README.md · https://github.com/protomaps/basemaps/blob/main/LICENSE_DATA.md · https://github.com/shortbread-tiles/shortbread-docs · https://github.com/versatiles-org/planetiler-shortbread · https://github.com/versatiles-org/versatiles-style · https://registry.npmjs.org/@protomaps/basemaps/latest

- OSM credit in apps: map corner is usual; a splash screen or collapsible credit (after 5 s or interaction) is also allowed if the licence notice remains findable via “(i)” or “About”. (https://osmfoundation.org/wiki/Licence/Attribution_Guidelines, acc. 25.12.)
- The Protomaps styles are generated for MapLibre GL JS; whether every expression runs in Native is not verified. Load once and check the log.

## 3. Font glyphs
- **`protomaps/basemaps-assets`**: Noto Sans Regular, Medium, Italic (256 ranges each: 6.2 / 3.6 / 1.2 MB) and `Noto Sans Devanagari Regular v1` (0.4 MB; requested by Protomaps style 5.7.2 for Devanagari names, otherwise unnecessary), **OFL 1.1**; sprites v4 in addition, derived from MIT, 6-29 KB per sheet. (https://github.com/protomaps/basemaps-assets, acc. 25.12.)
- For German and Western names the ranges 0-255, 256-511, 7680-7935, 8192-8447 are enough: together about **0.4 MB per weight** (Regular: 76+128+135+64 KB). (sizes from the GitHub tree API, acc. 25.12.; selection = inference)
- **`versatiles-fonts` 3.2.0** (2026-12-08): among others `roboto.tar.gz` 2.0 MB, Fira Sans, Lato, Open Sans, Source Sans 3; repo MIT, fonts OFL (Roboto listed there as Apache 2.0). Folder names in the form `noto_sans_regular`. (https://github.com/versatiles-org/versatiles-fonts, acc. 25.12.)
- **Roboto Flex** and **Google Sans Flex**: both in Google Fonts under **OFL**, as variable TTF (`RobotoFlex[GRAD,opsz,slnt,wdth,wght].ttf` and others; `GoogleSansFlex[ROND,opsz,slnt,wdth,wght].ttf`). (https://github.com/google/fonts/tree/main/ofl/robotoflex, https://github.com/google/fonts/tree/main/ofl/googlesansflex, acc. 25.12.) Ready-made PBF glyphs of them: not included in the collections checked.
- Generating them yourself: `versatiles_glyphs` 0.13.0 (2026-12-18, Rust, Linux ARM64 binary). Variable fonts are rendered only in the default instance, so first create fixed weights with `fonttools varLib.instancer`. (https://github.com/versatiles-org/versatiles-glyphs-rs, acc. 25.12.) Alternative `maplibre/font-maker` (BSD-3, web interface or self-compiled CLI). (https://github.com/maplibre/font-maker, acc. 25.12.)
- Include the font's OFL text in the app; when using the Protomaps sprites, also the MIT notice from Tangram Icons (Mapzen, Linux Foundation). (https://github.com/protomaps/basemaps/blob/main/LICENSE_DATA.md, acc. 25.12.)
- Every symbol layer needs an explicit `text-font`: the default is `Open Sans Regular, Arial Unicode MS Regular` and is missing offline. (style spec v8.json, acc. 25.12.)

## 4. Relief / hillshade
- **Mapterhorn** 0.0.13 (2026-09-11): Terrarium-encoded WebP tiles, lossless, **512 px**, as PMTiles. `planet.pmtiles` z0-12 (356 GB), z13-17 one file per region; Hamburg is in `6-33-20.pmtiles` (62 GB). (https://mapterhorn.com/data-access/, https://download.mapterhorn.com/download_urls.json, acc. 25.12.)
- **Measured** (dry run, same Hamburg box): z0-11 = 2.9 MB, **z0-12 = 6.8 MB**, z13 an additional 16 MB, z13-14 an additional 75 MB.

```
pmtiles extract https://download.mapterhorn.com/planet.pmtiles relief-hamburg.pmtiles --bbox=9.70,53.38,10.35,53.75
```
```json
"relief": { "type": "raster-dem", "url": "pmtiles://file:///…/relief-hamburg.pmtiles", "tileSize": 512, "encoding": "terrarium" }
```
- `encoding` **must** be in the style, otherwise Mapbox encoding applies (wrong elevations). `tileSize` is dispensable, the default is already 512 in spec and Native; Native reads both settings for `url` sources too. (https://github.com/maplibre/maplibre-native/blob/android-v13.8.1/src/mln/style/conversion/source.cpp, style spec v8.json, acc. 25.12.)
- Licence: code BSD-3; data per source, no Mapterhorn licence of its own. According to the FAQ, “CC-BY-like, without NC/SA” is the **goal** (“we aim”), **offline storage is allowed** “to the best of our knowledge”, so no promise; a reference to https://mapterhorn.com/attribution is enough. Relevant here: Hamburg DGM1 (dl-de/by-2-0, LGV), Schleswig-Holstein (CC BY 4.0, GeoBasis-DE/LVermGeo SH), Niedersachsen (CC BY 4.0, LGLN), Copernicus GLO-30. (https://mapterhorn.com/faq/, https://download.mapterhorn.com/attribution.json, acc. 25.12.) Offline: store the sources as text in “About”, do not just link them (inference).
- **AWS Terrain Tiles / Terrarium (Tilezen Joerd)**: PNG, mostly 256 px, long mandatory list of attributions, EU-DEM for Europe. Mapterhorn documents the move away from it. (https://github.com/tilezen/joerd/blob/master/docs/attribution.md, https://github.com/mapterhorn/mapterhorn, acc. 25.12.)
- Generating them yourself: `rio-pmtiles` 1.2.2 (2026-09-14, MIT) writes rasters as PMTiles, `rio-rgbify` 0.4.0 (2022, BSD) encodes elevations as RGB. Unnecessary for us. (https://pypi.org/project/rio-pmtiles/, https://pypi.org/project/rio-rgbify/, acc. 25.12.)
- Elevation values for routing (gradient) can come from the same Terrarium tiles: elevation = R*256 + G + B/256 - 32768 (https://github.com/tilezen/joerd/blob/master/docs/formats.md, acc. 25.12.).

## Open / to be checked
1. Memory growth (#4852) and empty tiles (#4421) on a real device during 1-2 h of navigation.
2. Loading map + relief via `pmtiles://file://` with OpenGL on Android 17.
3. Protomaps style in Native without errors in the log.
4. Whether the INTERNET permission can be removed without side effects.

## Cross-check 2026-12-25
Each checked against the primary source (Maven Central, GitHub source/issues, vendor docs), accessed 2026-12-25.

**Checked, not refuted**
1. MapLibre 13.8.1 (2026-12-22) is the latest stable version; Maven `latest`/`release` points to the pre-release `2026.11.2-globe`, so pin it. BSD-2-Clause according to the POM.
2. AAR `android-sdk-opengl:13.8.1`: minSdk 23, 15,975,688 bytes, LOAD alignment `0x4000` on arm64 and x86_64 (AAR loaded, `readelf`); requires compileSdk ≥ 34.
3. `android-sdk` = Vulkan since 13.0.0; OpenGL only as `-opengl` or `-vulkan-opengl`.
4. `pmtiles://file://` + absolute path, `pmtiles://asset://` with range reads from 13.7.1, only none/gzip (docs, changelog, source).
5. In the source, `file://` requests do not go through the ambient cache database.
6. `line-gradient` only with `line-progress` and `lineMetrics`; `line-color` data-driven (spec).
7. `maplibre-compose` 0.22.0 uses `mln-rs` (“experimental”), 0.21.0 still MapLibre Native.
8. Protomaps: build 20261225 retrievable (HTTP 200, 140.57 GB, 4.15.2); code BSD-3, design CC0, tiles ODbL, “© OpenStreetMap” mandatory, Protomaps credit voluntary.
9. Dry runs repeated: map z14 28 MB / z15 64 MB, relief z0-11 2.9 MB / z0-12 6.8 MB, identical.
10. OpenMapTiles requires a visible credit (CC-BY 4.0), Shortbread is CC0; Shortbread 1.1 has `foot`/`bicycle` as yes/limited/no from z13.
11. Planetiler 0.11.2, go-pmtiles 1.31.2, each with a Linux ARM64 package; the Planetiler jar needs Java 25+; `planetiler shortbread` is documented.
12. Mapterhorn 0.0.13, 512 px WebP Terrarium, Hamburg in `6-33-20.pmtiles` (62.1 GB); state sources and licences according to `attribution.json`.

**Corrected / added**
- #4852: there are two open follow-up PRs (#4858, #5192); until now it read as if the fix had been abandoned.
- New: #4421 (empty tiles due to the directory cache), also affects regional offline archives.
- The `raster-dem` fix in 13.8.0 is PR #4557, #4885 is only the issue.
- `tileSize: 512` is the default and not a mandatory setting; only `encoding` is mandatory.
- The Mapterhorn FAQ states a goal, not a licence guarantee.
- `basemaps-assets` additionally contains a Devanagari font that the Protomaps style requests; MIT notice for sprites; `text-font` default; the dated URL expires.

**Not verifiable**
- A commitment for Android 17 (API 37): none. In #4331 only the **Vulkan** test app runs on the API 37 emulator; no evidence was found for the OpenGL artifact.
- Memory growth #4852 with Android SDK 13.8.1 itself: no measurement found (measurements: maplibre-compose 0.20.0, iOS 7.0.0).
- Error-free run of the Protomaps style in Native and removal of the INTERNET permission: still only to be settled on a device.
- Not checked again: Planetiler input sizes (except water polygons), `rio-*`, Joerd, `versatiles_glyphs` behaviour with variable fonts, fps figures from #5191.
