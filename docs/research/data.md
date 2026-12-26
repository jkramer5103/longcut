# Data and licences

Status and access date of all sources: **2026-12-25**, unless noted otherwise. “Measured” = own HEAD/range/API request to the URL named. “Assessment” = own conclusion, not legal advice.

## 1. ScenicOrNot

- **Origin:** 2009–2015 mySociety, since then Data Science Lab, Warwick Business School. The old address answers with HTTP 410 and points to the new location. (https://scenic.mysociety.org/ ; https://scenicornot.datasciencelab.co.uk/faq)
- **Download:** `https://scenicornot.datasciencelab.co.uk/votes.tsv` works: HTTP 200, 206 on range requests, 19,543,619 bytes, Last-Modified 2015-07-26 (measured). SHA-256 `8ea907a0098f351f91b2e684304324b6ce214d446999a3a53c835beb0e5682d4` (measured). Fallback: a Wayback copy from 2023-12-06 exists, HEAD 200, content not fully checked (https://web.archive.org/web/20231206133418/http://scenicornot.datasciencelab.co.uk/votes.tsv)
- **Licence:** “Open Database Licence” (ODbL), linking to opendatacommons.org/licenses/odbl/. The FAQ gives no version number. (https://scenicornot.datasciencelab.co.uk/faq)
- **Required attribution text:** not verified. Assessment: use the sample text from ODbL 4.3: “Contains information from ScenicOrNot, which is made available here under the Open Database License (ODbL).” with both links (https://opendatacommons.org/licenses/odbl/1-0/)
- **Format** (measured): TSV with a header row, 7 columns: `ID, Lat, Lon, Average, Variance, Votes, Geograph URI`. `Votes` is comma-separated, `Variance` is the population variance. Example: `1  51.7026  -2.20985  4.1111  1.8765  4,5,3,5,1,4,4,5,6  http://www.geograph.org.uk/photo/7`
- **Size** (measured): 212,212 photos, 1,536,054 votes, at least 3 per photo. Lat 49.87–60.86, Lon −8.77–1.76. Great Britain only, one photo per 1 km square, votes up to February 2015 (FAQ).
- **Scale:** 1–10 (mySociety page). Mean of the per-photo means 4.42; only 490 photos have a mean of 9 or more (measured). The distribution is skewed.
- **Geograph photos:** CC BY-SA 2.0. Redistribution and adaptation allowed, also commercially, with credit to the photographer and the same licence for adaptations. The live site blocks scripts (403/Cloudflare), hence Wayback snapshots: https://web.archive.org/web/20260315142613/https://www.geograph.org.uk/faq3.php?q=licence (2026-03-15), https://web.archive.org/web/20260101160954/https://www.geograph.org.uk/help/freedom (2026-01-01)
- Assessment: coordinate and rating are enough for calibration. Without the photos no BY-SA obligations arise.

## 2. Copernicus DEM GLO-30

- **URL scheme:** `https://copernicus-dem-30m.s3.amazonaws.com/Copernicus_DSM_COG_10_{N|S}dd_00_{E|W}ddd_00_DEM/<same name>.tif`. Name = south-west corner. The `10` is the code for GLO-30 and does not mean metres. (https://copernicus-dem-30m.s3.amazonaws.com/readme.html)
- **Tile:** 1°×1°, COG, Float32 (DGED source), DEFLATE. Height 3600 px; width 3600 px at 0–50° latitude, **2400 px at 50–60°** (Hamburg, GB up to 60° N). Sea without a tile = 0 m. (readme; https://dataspace.copernicus.eu/explore-data/data-collections/copernicus-contributing-missions/collections-description/COP-DEM)

| Tile | Size (measured) |
|---|---|
| N38_00_W001_00 (Costa Blanca west) | 32.7 MB |
| N38_00_E000_00 (Costa Blanca east) | 1.9 MB |
| N37_00_W001_00 (south of 38°: Torrevieja, Orihuela Costa) | 5.0 MB |
| N53_00_E009_00 (Hamburg west) | 34.4 MB |
| N53_00_E010_00 (Hamburg east) | 33.5 MB |

- **Surface model (DSM):** includes buildings and vegetation. Vertical accuracy < 4 m absolute (90 %), relative < 2 m on slopes ≤ 20 %. Vertical datum EGM2008. (CDSE page above) Assessment: gradients need smoothing; do not add tree height again without checking.
- **The AWS mirror is older:** the registry names the 2021 release, files dated 2022-05-09 (measured). CDSE has 2024_1 (July 2024) with “Spain tiles infilling”, download only with a free account. The official tile grid (as of 08.2024) has **no** update entry 2021_1, 2022_1 or 2023_1 for N37W001, N38W001, N38E000, N53E009 and N53E010; it lacks a column for 2024_1, so for that release it remains unverified (measured: https://s3.waw3-1.cloudferro.com/swift/v1/portal_uploads_prod/GEO1988-CopernicusDEM-RP-002_GridFile_I6.0.shp_08.2024.zip , 2026-12-25). (https://github.com/awslabs/open-data-registry/blob/main/datasets/copernicus-dem.yaml ; CDSE page)
- **Licence:** “Licence for the use of the Copernicus WorldDEM-30”: free of charge, worldwide, unlimited in time; reproduction, distribution, adaptation and combination allowed (Art. 4, 5). (https://docs.sentinel-hub.com/api/latest/static/files/data/dem/resources/license/License-COPDEM-30.pdf)
- **Mandatory text for modified data (Art. 6b), verbatim:**
  > produced using Copernicus WorldDEM-30 © DLR e.V. 2010-2014 and © Airbus Defence and Space GmbH 2014-2018 provided under COPERNICUS by the European Union and ESA; all rights reserved
- Passed on unmodified (Art. 6a): same text without “produced using Copernicus WorldDEM-30”.
- **Liability sentence (Art. 6c), translation also permitted:**
  > The organisations in charge of the Copernicus programme by law or by delegation do not incur any liability for any use of the Copernicus WorldDEM-30
- **Indemnity (Art. 7):** the user protects licensor and providers against liability claims arising from their use (“The User will protect the Licensor … against any liability claim resulting from its use”). Art. 6e binds recipients only to the obligations of Art. 6.
- No impression of official endorsement (6d); whoever grants redistribution rights must bind recipients to these obligations (6e).

## 3. ESA WorldCover 2021 v200

- **URL scheme:** `https://esa-worldcover.s3.eu-central-1.amazonaws.com/v200/2021/map/ESA_WorldCover_10m_2021_v200_{N|S}dd{E|W}ddd_Map.tif`. 3°×3° tiles, name = south-west corner (multiples of 3), COG, EPSG:4326, 10 m, 11 classes. (https://esa-worldcover.s3.eu-central-1.amazonaws.com/readme.html ; https://esa-worldcover.org/en/data-access)

| Tile | Area | Size (measured) |
|---|---|---|
| N36W003 | Costa Blanca west of Lon 0 | 85.4 MB |
| N36E000 | Costa Blanca east of Lon 0 | 29.6 MB |
| N51E009 | Hamburg | 85.5 MB |
| N54E009 | Schleswig-Holstein north of 54° | 59.4 MB |

- **Licence:** CC BY 4.0. (https://esa-worldcover.org/en/data-access ; https://zenodo.org/records/7254221)
- **Attribution on maps, verbatim:** `© ESA WorldCover project 2021 / Contains modified Copernicus Sentinel data (2021) processed by ESA WorldCover consortium`. Citation: Zanaga et al. 2022, https://doi.org/10.5281/zenodo.7254221
- Overall accuracy 76.7 % (data-access page). Assessment: prefer OSM areas, WorldCover fills gaps; do not derive individual street trees from it.

## 4. Tree height for shade

| Product | Resolution | Licence | Access |
|---|---|---|---|
| Meta/WRI v1 (2024) | ~1 m | CC BY 4.0 | `forests/v1/alsgedi_global_v6_float/chm/{Quadkey z9}.tif` |
| Meta/WRI v2 (March 2026) | ~1.19 m | CC BY 4.0 | `forests/v2/global/dinov3_global_chm_v2_ml3/chm/{Quadkey z10}.tif` |
| **Meta v2, 10 m derivative** (Aug. 2026) | 9.55 m grid spacing (EPSG:3857), on the ground about 7.5 m at 38.7° and 5.7 m at 53.55° | no statement of its own in the README; source CC BY 4.0 | `.../dinov3_global_chm_v2_ml3_10m_mean/chm/{Quadkey z7}.tif` or `..._10m_p95/...` |
| ETH 2020 | 10 m | CC BY 4.0 | 3° tiles, libdrive.ethz.ch |

Base for Meta: `https://dataforgood-fb-data.s3.amazonaws.com/`. Sources: https://github.com/awslabs/open-data-registry/blob/main/datasets/dataforgood-fb-forests.yaml and `.../dataforgood-fb-forestsv2.yaml`, `forests/v1/readme.txt`, `forests/v2/global/dinov3_global_chm_v2_ml3_10m_mean/README.md` in the bucket.

Tile sizes (all measured):

| Area | v1 z9 | v2 z10 | v2 10 m z7 mean / p95 | ETH 3° |
|---|---|---|---|---|
| Costa Blanca, Lon < 0, Lat < 38.823 | `033111311` 263 MB | Alicante `0331113112` 58 MB, Benidorm `0331113113` 17 MB; inland north of 38.548°: `0331113111` 167 MB, `0331113110` 183 MB | `0331113` 138 / 187 MB | N36W003 150 MB |
| Costa Blanca, Lon ≥ 0, Lat < 38.823 (Calp, Jávea) | `122000200` 57 MB | `1220002000` 56 MB | `1220002` 3.8 / 8.6 MB | N36E000 43 MB |
| **Dénia and north of 38.823°**, Lon ≥ 0 | `122000022` 26 MB | `1220000222` 10 MB | `1220000` 48 / 61 MB | included in N36E000 up to 39° |
| Hamburg (10; 53.55) | `120201312` 465 MB | `1202013120` 215 MB; south of 53.54° `1202013122` 161 MB | `1202013` 309 / 322 MB | N51E009 353 MB |
| Hamburg west (9.8) | `120201303` 328 MB | `1202013031` 118 MB; south of 53.54° `1202013033` 151 MB | included in `1202013` | included in N51E009 |

- Everything is COG in EPSG:3857 (Meta), so read only the window via range/`/vsicurl/` (README).
- **Compression differs (measured from the TIFF header):** `mean` is ZSTD (tag 50000), `p95` is DEFLATE (tag 8). The reading tool needs ZSTD support for `mean`. README and `tiles.geojson` exist only for `mean`; `p95` has only `chm/` (4,376 tiles, as many as `mean`), so p95 is not described by Meta.
- **v2 10 m peculiarities:** uint8 in metres, NoData 255; water is a valid 0. `mean` is not comparable with v1 p95. The README states “imagery dates from 2019”, the registry “Source imagery © 2016 Vantor”; date per tile in `forests/v2/global/dinov3_global_chm_v2_ml3/metadata/<quadkey>.geojson`: Hamburg `1202013120` contains 2018 **and** 2019, `0331113111` only 2019 (measured).
- Accuracy according to Meta: R² 0.53 up to 0.86 (https://ai.meta.com/blog/world-resources-institute-dino-canopy-height-maps-v2/ , 2026-03-10; vendor figure). Paper: https://arxiv.org/abs/2603.06382
- **v2 citation:** “Meta and World Resources Institute (WRI) - 2026. Version 2 High Resolution Canopy Height Maps (CHMv2). Source imagery for CHM © 2016 Vantor. Accessed DAY MONTH YEAR.”
- **ETH:** licence and citation Lang et al. 2023, https://doi.org/10.1038/s41559-023-02206-6 (https://langnico.github.io/globalcanopyheight/). The links from the official tile index currently return **0 bytes**; this path works, including range requests (measured): `https://libdrive.ethz.ch/public.php/dav/files/cO8or7iOe5dT2Rt/3deg_cogs/ETH_GlobalCanopyHeight_10m_2020_N51E009_Map.tif`
- Assessment: start with v2 10 m p95; for tree rows along streets, read the 1 m version only along the ways. Suitability for street shade has not been measured.

## 5. OpenStreetMap / Geofabrik

All measured, data as of 2026-12-24, generated 2026-12-25:

| Region | URL under `https://download.geofabrik.de/europe/` | Size |
|---|---|---|
| Comunitat Valenciana | `spain/valencia/valencia-latest.osm.pbf` | 142.7 MB |
| Hamburg | `germany/hamburg/hamburg-latest.osm.pbf` | 54.5 MB |
| Schleswig-Holstein | `germany/schleswig-holstein/schleswig-holstein-latest.osm.pbf` | 160.1 MB |
| Niedersachsen (with Bremen) | `germany/niedersachsen/niedersachsen-latest.osm.pbf` | 512.9 MB |
| Great Britain | `great-britain/great-britain-latest.osm.pbf` | 2,220.0 MB |
| England | `united-kingdom/england/england-latest.osm.pbf` | 1,730.4 MB |

- **`comunidad-valenciana` does not exist (404)**, `great-britain/england` is 404 too. The old short paths redirect with 301 to the new subfolders; `-latest` redirects with 307 to the dated file. The downloader must follow redirects. https://download.geofabrik.de/index-v1.json is reliable.
- “valencia” covers Lon −1.53 to 1.69, Lat 37.84 to 40.79, so Alicante as well (index-v1.json).
- For repeatable builds take the dated file; old versions are deleted after a while (https://download.geofabrik.de/technical.html). `robots.txt` blocks `*.osm.pbf` for general robots (https://download.geofabrik.de/robots.txt): the package build downloads one file at a time and rarely, the app never downloads directly.

### Obligations for the app (map view, routing)

Source: OSMF Attribution Guidelines, adopted 2021-06-25, version of 2026-09-10 (formatting only, last change before that 2022-03-16), https://osmfoundation.org/wiki/Licence/Attribution_Guidelines

- “© OpenStreetMap” or “© OpenStreetMap contributors” in a map corner, next to the map or as a splash screen/pop-up. Visible without any action by the user.
- May collapse after 5 seconds, on map movement or by dismissing it; afterwards findable via (i) or “About”.
- ODbL must be recognisable, most simply through a link to openstreetmap.org/copyright.
- Routing engines and apps that embed them must also credit OSM; individual driving instructions need not.

### Region package (database derived from OSM)

Source: ODbL 1.0, https://opendatacommons.org/licenses/odbl/1-0/

- Published = passed on to other people. Purely private use does not trigger share-alike (definition “Publicly”, 4.5c).
- **Licence:** pass on a derivative database only under ODbL (or a later/compatible licence) (4.4). Extracting a substantial part counts as such (4.4b).
- **Notices:** licence text or URI in the database **and** in the documentation, keep existing notices; if the file format does not allow it, in an obvious directory (4.2). OSMF names readme, data or metadata.
- **Disclosure:** offer the whole derivative database in machine-readable form **or** a file with all alterations or the method, including additional contents; free of charge if on the internet (4.6). Also applies when only a work produced from it is published.
- **No additional restrictions**, no technological protection without an equally accessible unrestricted copy (4.7, 4.8).
- **Mixing with other data:** kept separate, it remains a “Collective Database”, share-alike then only for the OSM part. Condition per property: within a region either entirely from OSM or entirely without OSM. Linking by key is allowed, separate files are expressly not required. (https://osmfoundation.org/wiki/Licence/Community_Guidelines/Collective_Database_Guideline_Guideline , 2016-06-17)
- Pure reshaping of OSM data without third-party data would be a “trivial transformation”, but that paper is only a **proposal** and no longer fits once DEM/WorldCover flow in. (https://osmfoundation.org/wiki/Licence/Community_Guidelines/Trivial_Transformations_-_Guideline)

**Assessment, consequences for the project**

1. Put the whole region package under ODbL 1.0. MITNC-1.0 (non-commercial) may apply only to the program code, **not** to the package.
2. A scenicness value per edge from OSM **and** DEM/WorldCover/tree height is very probably part of the derivative database.
3. **According to the OSMF, CC BY 4.0 is not considered directly ODbL-compatible:** “incompatible with OpenStreetMap without explicit waivers”, because of attribution and the stricter DRM ban (CC BY 2(a)(5)(B)) compared with ODbL 4.7b (https://osmfoundation.org/wiki/Licence/Licence_Compatibility ; https://blog.openstreetmap.org/2017/03/17/use-of-cc-by-data/ , 2017-03-17). The statement concerns data that goes **into OSM**; for a separate ODbL package it is a warning sign, not a ban. Consequence: keep WorldCover and tree height values as separate columns without any OSM share and with their own licence notice, distribute the package without DRM. CC BY 4.0 (WorldCover, tree height) requires attribution, link, notice of changes; the licence of the result must not prevent recipients from complying (https://creativecommons.org/licenses/by/4.0/legalcode.en , 3(a)). Ship the notices.
4. Residual Copernicus risk: ODbL 4.4d forbids incompatible additional contents, 4.7a/4.8 additional restrictions; Copernicus requires passing on its own obligations (Art. 6e) and an indemnity (Art. 7). The OSMF lists licences with an indemnity obligation and with an attribution obligation on derivative works as incompatible with OSM (Licence_Compatibility, as above). No OSMF statement expressly on the Copernicus DEM licence was found (not verified).
   - **Closest precedent:** LWG minutes 2026-09-14, a hiking app with elevations from GLO-30 next to OSM columns. The objection was to filling missing elevations with OSM `ele`: even doing so only at display time “would likely create a derivative database”. On mixing, the LWG warned that the rights to share the third-party sources might be missing. (https://osmfoundation.org/wiki/Licensing_Working_Group/Minutes/2026-09-14)
   - **Build cautiously:** elevation/gradient only from the DEM, never filled with OSM `ele` or `incline`; raw values per source in separate columns; compute the mixed scenicness value on the device if possible. Separate files are not needed for this, but they simplify the licence notices. Whether DEM values sampled at OSM geometry still count as “without OSM” is not verified.
5. Do not put ScenicOrNot into the package, only model weights derived from it. For models trained on OSM data the OSMF asks for attribution in the documentation and considers predictions free of ODbL; applying this to ScenicOrNot is only an analogy. Credit the source anyway. If the training set (ScenicOrNot + OSM features) is published, then under ODbL.

**What has to appear where (proposal)**

- Map: “© OpenStreetMap”, link to openstreetmap.org/copyright.
- Download dialog/release page: “This region package contains information from OpenStreetMap and is made available under the Open Database License (ODbL) 1.0”, both links, OSM data date, link to the build script and source versions.
- In the package: metadata with `license`, `license_url`, `attribution`, `osm_timestamp`, `source_urls`, `build_commit`; plus `LICENSE`/`NOTICE` with all texts from 2–4.
- “About > Data sources” readable offline: OSM, Copernicus text including the liability sentence, WorldCover, Meta/WRI or ETH, ScenicOrNot.

## 6. Wikimedia Commons Geosearch as a check source

- **Request:** `https://commons.wikimedia.org/w/api.php?action=query&list=geosearch&gscoord=LAT|LON&gsradius=…&gslimit=…&gsnamespace=6&format=json` (namespace 6 = files, default is 0). Radius 10–10,000 m, at most 500 results (bots 5,000). (measured via `action=paraminfo`; https://www.mediawiki.org/wiki/Extension:GeoData)
- `gsbbox=top|left|bottom|right` also works; area at most 4·(10 km)² = 400 km², otherwise error `toobig` (https://github.com/wikimedia/mediawiki-extensions-GeoData/blob/master/includes/Api/QueryGeoSearch.php). No paging observed: at 500 results split the tile.
- **Limits (new in 2026, may change):** 10 requests/min without identification, **200/min with a policy-compliant User-Agent**, 2,000/min for logged-in established accounts. (https://www.mediawiki.org/wiki/Wikimedia_APIs/Rate_limits)
- **Robot Policy, Action API without login:** 1 request at a time, under 5/s; if one takes longer than 1 s, wait 5 s afterwards; gzip; honour `Retry-After`. (https://wikitech.wikimedia.org/wiki/Robot_policy)
- A **User-Agent** with contact details (email, URL or wiki user) is required; generic ones such as `curl` may be blocked. (https://foundation.wikimedia.org/wiki/Policy:Wikimedia_Foundation_User-Agent_Policy) A project URL is enough, no private address needed.
- **In practice:** several times `cirrussearch-too-busy-error` as an error in the JSON body, successful after a few seconds (measured). So check the error text, wait, store the result.
- **Licence:** differs per file (CC BY, CC BY-SA, public domain …); Wikimedia gives no warranty. (https://commons.wikimedia.org/wiki/Commons:Reusing_content_outside_Wikimedia) Licence and author via `prop=imageinfo&iiprop=extmetadata`. Assessment: merely counting/analysing during the package build, without images, is unproblematic; photos in the app would need attribution per image.
- **Informative value (measured):** 5 km radius around 38.733/0.215 (Jávea/Granadella): 96 files, 0 directly in “Quality images” or “Featured pictures”. Box 38.70–38.85/0.05–0.25: 500, so truncated. At 38.8/0.1, ISS photos from space with round coordinates come first: filter out such files.
- Assessment: photo density measures fame and accessibility, not beauty. Use only as a plausibility check, count distinct photographers rather than files, and do not use it as a model feature at the same time, otherwise the check is not independent.

## Open / not verified

- ODbL version number and requested attribution text for ScenicOrNot.
- Compatibility of the Copernicus DEM licence and CC BY 4.0 with ODbL when merged into an own package (warning signs from the OSMF, no decision for this case).
- Separate licence statement for the 10 m derivative of CHMv2.
- Whether CDSE 2024_1 changes the Costa Blanca tiles (up to 2023_1: no, according to the tile grid).
- Accuracy of tree height for street shade in the target areas.

## Cross-check 2026-12-25

All checks against the primary source, accessed 2026-12-25; URLs are in the sections above.

**Checked and confirmed**

- ScenicOrNot: URL, size, SHA-256, columns, 212,212 photos, 1,536,054 votes, mean 4.42; ODbL without version number.
- Copernicus licence: mandatory texts 6a/6b, liability sentence 6c, 6d, 6e verbatim; the same text is in the 2025 CDSE licence PDF (https://dataspace.copernicus.eu/sites/default/files/media/files/2025-06/copernicus_contributing_mission_data_access_v2_cop_dem_licenses.pdf).
- DEM, WorldCover, Meta and ETH URLs: spot checks HTTP 200, sizes match. WorldCover CC BY 4.0 with attribution text, Zenodo `cc-by-4.0`, accuracy 76.7 %.
- Meta v1/v2: CC BY 4.0 according to the AWS registry. According to its text, the DINOv3 licence concerns model and code; it does not mention maps.
- ETH: CC BY 4.0; official links return 0 bytes, the WebDAV path works.
- Geofabrik: all six files, both 404s, redirects, coverage of “valencia”, robots.txt.
- ODbL 4.2 to 4.8 and OSMF guidelines on attribution, Collective Database, Trivial Transformations (still only a proposal).
- Commons: radius, limit 500, namespace, area limit, 10/200/2,000 requests per minute, Robot Policy, User-Agent.

**Corrected or added**

- CC BY 4.0 had been presented as unproblematic; the OSMF considers it incompatible with OSM without additional permission.
- Copernicus Art. 7 (indemnity) was missing; LWG case of 2026-09-14 added, build recommendation adjusted (columns instead of necessarily files, no filling with OSM elevations).
- Tree height tiles: Dénia (z7 `1220000`), Alicante, Benidorm and Hamburg south of 53.54° were missing.
- `p95` lacks README and tile index; `mean` is ZSTD, `p95` DEFLATE.
- DEM tile N37_00_W001_00 added; update status of the tiles up to 2023_1 clarified.

**Not verifiable**

- Legal compatibility of the Copernicus DEM and CC BY 4.0 with an own ODbL package.
- Separate licence statement for the 10 m derivative; effect of 2024_1 on the target tiles.
- Not checked again: Wayback copy, photo count on Commons, `cirrussearch-too-busy-error`.
