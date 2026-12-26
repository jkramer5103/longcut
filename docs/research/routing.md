# Routing and guidance

All sources accessed and all measurements taken on **2026-12-25**.
Marking: **[Q]** = read in the source, **[S]** = abstract or secondary source only, **[M]** = measured myself (Oracle server, aarch64), **[A]** = own inference, **[?]** = not verified.

## 0. What follows from this

1. **An own Rust core remains right.** No engine checked documents a hard time budget with a free scenicness value per edge as the optimisation goal. The closest is Valhalla `linear_cost_factors` (cost factor only, per request). [A]
2. **The method in `core/src/solve.rs` (Lagrange, then label search with bounds) matches the state of the literature** (WC-A* family). Measure first, then add the three accelerators from section 2.2 if needed. [A]
3. **Round trip:** Partial Shortest Paths (PSP2/PSP3) instead of orienteering; 98 % success rate, under 0.2 s for 10 km (section 2.4).
4. **Guidance:** own small core; read Ferrostar as a template, do not embed it (section 3).
5. **Reference:** `ghcr.io/valhalla/valhalla:3.9.3` for arm64, already available locally as `latest`; call verified (section 5).
6. **The name “Umweg” (detour) is taken in navigation** (Play Store and iOS), and `umweg.app` belongs to someone else (section 6). Uncritical for private use, clarify before publishing. [A]

## 1. Ready-made engines

| | Version | Licence | Android offline | Own value per edge |
|---|---|---|---|---|
| Valhalla | 3.9.3 (2026-11-17) | MIT | via valhalla-mobile | yes, per request by polyline |
| valhalla-mobile | 0.6.6 (2026-11-16) | MIT | yes, minSdk 24 | see below |
| GraphHopper | 11.1 (2026-09-29) | Apache-2.0 | “no longer officially supported” | yes, with Java code (Encoded Value) |
| BRouter | 1.7.11 (2026-12-18) | MIT | yes, own app + AIDL service | yes, as a pseudo tag at map build time |
| OSRM | 26.11.0 (2026-11-01) | BSD-2 | not verified [?] | via Lua profile during preprocessing |

Versions/licences: GitHub API `repos/<repo>` and `/releases` of valhalla/valhalla, Rallista/valhalla-mobile, graphhopper/graphhopper, abrensch/brouter, Project-OSRM/osrm-backend; Maven: https://repo1.maven.org/maven2/io/github/rallista/valhalla-mobile/maven-metadata.xml [Q]

### Valhalla
- **`linear_cost_factors`**: list of polylines (GeoJSON or polyline with 6 decimal places) with a `factor`; above 1 avoid, below 1 prefer. (https://github.com/valhalla/valhalla/blob/3.9.3/docs/docs/api/route/api-reference.md) [Q]
- **Trap:** preferring is off by default. `service_limits.min_linear_cost_factor` is 1; warning in the script: values near 0 make the A* heuristic unusable. At most 50,000 edges per request. (https://github.com/valhalla/valhalla/blob/3.9.3/scripts/valhalla_build_config) [Q]
- Reproduced with Liechtenstein: factor 0.3 on a detour segment does not change the route with the default configuration, with a limit of 0.1 it does. Factor 5 always takes effect. [M]
- Consequence: passing all of Hamburg or Dénia per request would be an abuse of the interface (map matching of every line, edge limit). Even then there would be no time budget. [A]
- **Traffic tiles as a trick do not work:** pedestrian costing uses a fixed walking speed, speed from the tile only on ferries; bicycle costing explicitly does not use the traffic value for the stress measure. (https://github.com/valhalla/valhalla/blob/3.9.3/src/sif/pedestriancost.cc `EdgeCost`, `bicyclecost.cc` line 707) [Q]
- Other levers: `exclude_locations`, `use_hills`, `walkway_factor`, `use_tracks`, `shortest` (API docs as above). [Q]
- **Size of valhalla-mobile:** AAR 133 MB because debug symbols are included; arm64 library 133 MB, after `strip` 7.6 MB, gzip 2.5 MB. (https://repo1.maven.org/maven2/io/github/rallista/valhalla-mobile/0.6.6/) [M]
- valhalla-mobile offers `route`, `trace_route`, `trace_attributes`, `height`, `sources_to_targets`; not `locate`, `isochrone`. Built on Valhalla 3.9.2. (https://github.com/Rallista/valhalla-mobile README) [Q]

### GraphHopper
- Custom Models change `speed`, `priority`, `distance_influence` per edge from Encoded Values: `weight = distance/(speed·priority) + distance·distance_influence + turn_penalty`. Still beta according to the docs. (https://github.com/graphhopper/graphhopper/blob/11.1/docs/core/custom-models.md) [Q]
- Android demo removed after 1.0; “should still work”, but not supported. (README 11.1, CHANGELOG 2.0) [Q]
- Has `algorithm=round_trip`. (https://github.com/graphhopper/graphhopper/blob/11.1/docs/web/api-doc.md) [Q]

### BRouter
- Profiles are text files with cost rules over way tags. (https://github.com/abrensch/brouter/blob/v1.7.11/docs/developers/profile_developers_guide.md) [Q]
- **Model for our features:** ready-made classes 1–6 for noise, river, forest, town, traffic from OSM via SQL (way buffered by 32 m, share in forest / near a noise source). Known weakness: average over the *whole* OSM way; we compute per edge. (https://github.com/abrensch/brouter/blob/v1.7.11/docs/developers/environmental_considerations_and_pseudo_tags.md) [Q]
- Search in two passes: quick estimate (`c=1.5`), then Dijkstra with a cost ceiling. When recalculating, the old result is used as the ceiling. (…/docs/developers/algorithm.md) [Q] The second point is worthwhile for us too. [A]
- Data: 5°×5° tiles; `E5_N50` 183 MB, `E10_N50` 126 MB, `E0_N35` 17 MB. (https://brouter.de/brouter/segments4/) [M]

## 2. Literature and algorithms

### 2.1 Quercia, Schifanella, Aiello 2014, “The Shortest Path to Happiness” (https://arxiv.org/abs/1407.1031) [Q]
- Method: M shortest paths after Eppstein (M up to 10^6), of which the one with the best mean rank; stopping by the Marginal Value Theorem.
- Result London, 190 paths: “beautiful” paths 30 % more beautiful, on average 12 % longer (about 7.5 min). At 1 km straight-line distance about 40 % longer, then falling steeply.
- **For us:** make the budget *relatively* more generous on short distances, otherwise there are no scenic alternatives there. For instance a fixed base in minutes plus a percentage. Do not adopt the enumeration of k paths; the search with a budget solves the same thing directly. [A]
- The *mean* of scenicness is not additive as a goal. `time × (1 − scenicness)` is additive and non-negative. [A]

### 2.2 Shortest path with one resource (WCSPP), exact
Source unless stated otherwise: Ahmadi, Tack, Harabor, Kilby, Jalili 2024, Networks, https://arxiv.org/abs/2207.14744 [Q]

Mean / maximum runtime in seconds, 160 instances per map, AMD EPYC 7543, C++ (BiPulse Java), table 2:

| Map (nodes) | WC-A* | WC-EBBA*par (2 threads) | BiPulse |
|---|---|---|---|
| NY (264 k) | 0.06 / 0.15 | 0.06 / 0.15 | 0.85 / 2.35 |
| BAY (321 k) | 0.10 / 0.40 | 0.11 / 0.49 | 1.08 / 4.05 |
| COL (436 k) | 0.22 / 1.77 | 0.22 / 1.25 | 2.85 / 27.5 |
| FLA (1.07 M) | 1.45 / 15.3 | 1.15 / 4.57 | 35.3 / 396 |

Older methods on NY (another, slower machine, table in appendix SM. 5): Pulse 539 / aborted at 3600, CSP 2.07 / 22.4, RC-BDA* 2.88 / 86.8, WC-A* 0.09 / 0.30.

- **Pulse** (Lozano & Medaglia 2013, https://doi.org/10.1016/j.cor.2012.07.008): depth-first search with cuts by infeasibility, bound and dominance. Collapses on large graphs. Do not use. [S]
- **RC-BDA*** (Thomas, Calogiuri, Hewitt 2019): two A* searches that meet at half the budget. Superseded. [S]
- **RC-EBBA*** for several resources: NY with two resources 1.82 s on average, max. 29.8 s; with three 7.3 / 140 s. (https://arxiv.org/abs/2412.13888) [Q] **Every further hard limit costs a lot: stay with exactly one (time)**, everything else into the cost or as a block. [A]
- Caution when transferring: there, distance and time are strongly correlated. With random weights WC-A* on NY needs about three times as long (0.46 instead of 0.16 min for all instances, tables 3/4). There are no phone figures [?].

**WC-A* in short (implementable):**
1. Backward search from the target by time → `h_t`; nodes with `t_so_far + h_t > budget` drop out. Carry along the cost of the same path as `ub_c`.
2. Backward search by cost only on the rest → `h_c`, plus the time of the same path as `ub_t`.
3. Forward, order labels `(c, t)` by `f = c + h_c`. Discard on `t + h_t > budget`, `f ≥ best solution` or `t ≥ t_min[node]`.
4. At each label try the end: if `t + ub_t` fits the budget, `c + h_c` is a valid solution and the label is done. If it does not fit, the path by time yields the solution `c + ub_c`.

**Three accelerators that `solve.rs` does not have yet** (only add them if the measurement is above 2 s): [A]
- *Dominance in O(1):* if labels per node are taken out in non-decreasing `c`, one number `t_min[node]` is enough instead of the Pareto list. This holds only when ordering by a consistent `c + h(node)`. Today's ordering by the maximum of two bounds does not necessarily satisfy this; prove it first or switch to one bound.
- *Early solution* as in step 4: lowers the upper bound earlier.
- *Bucket queue without tie-breaking:* according to tables 3/4 on NY 0.16 against 0.21 min, with random weights 0.46 against 1.03 min. Needs integer costs.

The Lagrange stage already delivers a valid path and a bound beforehand; at the label limit the reported gap is honest. Keep it. [A]

### 2.3 Arc Orienteering (*maximising* scenicness under a budget)
- Lu & Shahabi 2015 (https://doi.org/10.1145/2820783.2820835): NP-hard; ellipse pruning plus spatial index, according to the abstract over 95 % accuracy in 300 ms with more than 100,000 nodes. [S]
- Souffriau et al. 2011 (https://doi.org/10.1016/j.omega.2010.05.001, GRASP) and Verbeeck et al. 2014 (https://doi.org/10.1016/j.tre.2014.05.006, iterated local search) for cycle routes in East Flanders. [S]
- **Do not use for A→B:** collecting points rewards loops and zigzags and needs a ban on double counting. “Minimising displeasure” with non-negative costs yields simple paths by itself. [A]
- **Adopt:** the ellipse as a pre-filter: only nodes with `straight-line(s,v) + straight-line(v,t) ≤ budget × top speed`. Limits the loaded subgraph in a provably correct way. [A]

### 2.4 Round trips: Gemsa, Pajor, Wagner, Zündorf 2013
Article: https://doi.org/10.1007/978-3-642-38527-8_25. What was read is chapter 7 of Pajor's dissertation: https://publikationen.bibliothek.kit.edu/1000042955/3196166 [Q]

Karlsruhe, 104,759 nodes, 1000 queries, 10 km ± 10 %, one core Xeon E5-2670 (table 7.2):

| Method | Badness | travelled twice | turns | success | time |
|---|---|---|---|---|---|
| Greedy Faces, smoothed (cs) | 43.0 % | 6.9 % | 29 | 93 % | 296 ms |
| PSP2 | 27.3 % | 52.5 % | 16 | 98 % | 179 ms |
| PSP3 | 31.0 % | 23.6 % | 20 | 98 % | 155 ms |
| PSP3-Bi | 33.4 % | 13.9 % | 21 | 98 % | 446 ms |

- **PSP2:** Dijkstra from the start with `w = badness · length`; ring = nodes with length `L/3 ± ε`. For each `u` in the ring (ascending by `w`), Dijkstra from `u` up to `L/3 ± ε`; the intersection with the start ring yields `v`; path s→u→v→s. Stop as soon as `2·w(s,u)/((1+ε)L)` is worse than the best find (saves a factor of 20: 3579 → 179 ms). Block the edges of s→u in the second Dijkstra.
- **PSP3:** quarter rings, midpoint `m` “behind” u and v, hence rounder and less doubled.
- **Three suggestions for free:** only count finds that differ in u *and* v.
- According to the authors ε = 0.1 is a good compromise; below 0.07 the success rate drops.
- **For us:** PSP2/PSP3 with *time* instead of length; put a surcharge on edges travelled twice instead of banning them (dead end at the start). On the phone limit the number of `u` and distribute via rayon. [A]

### 2.5 Alternatives via an intermediate point: Abraham, Delling, Goldberg, Werneck 2010
https://microsoft.com/en-us/research/wp-content/uploads/2010/01/alternativeSea2010.pdf [Q]
- Admissible means: at most 80 % shared (γ), detour at most 25 % longer (ε), locally optimal on 25 % (α). With these values the exact method found an alternative in 94.5 % of cases.
- **Algorithm (X-BDV):** trees from s and backwards from t; for each node v determine length, shared portion and plateau (common piece of both trees) in linear time; sort by quality; take the first hit.
- **T-test** against zigzag: the piece around v at distance T on both sides must itself be a shortest path. A single search.
- **For us:** the three cards come from three budgets, not from via nodes. Two rules remain useful: omit a card if it shares more than 80 % with another, and the T-test as a check for senseless side trips (on our costs, not on length). [A]

## 3. Ferrostar or own guidance core

**Status:** 0.61.0 (2026-12-08), BSD-3-Clause, Rust from 1.88, `uniffi` 0.31.1; several 0.x versions monthly. (https://github.com/stadiamaps/ferrostar/releases, `common/Cargo.toml`) [Q]

- **API:** `NavigationController` with `NavState`; input location fixes, output `TripState`. Configurable: step advance, deviation, waypoints, course filter. [Q]
- **An own Rust core works:** `CustomRouteProvider` (Kotlin, one method `getRoutes`) or build `Route` directly; the helpers `createRouteFromOsrm…` expect OSRM JSON. (https://github.com/stadiamaps/ferrostar/blob/0.61.0/guide/src/route-providers.md) [Q]
- **Pedestrians:** deviation is a fixed threshold; defaults per mode of travel are an open TODO in the code; the docs suggest possibly switching detection off on foot. (`deviation_detection.rs`, `configuring-the-navigation-controller.md`) [Q]
- **Background:** foreground service of type `location`, from Android 16 optionally Live Update. (`android-foreground-service.md`) [Q]
- **Process death:** snapshot in SharedPreferences (`canResume`, `resumeNavigation`). The service is `START_NOT_STICKY`, so it does not restart by itself; the app must trigger the resumption. (`FerrostarForegroundService.kt`, `navigation_session/caching/`) [Q]
- **Dependencies of Android `core`:** OkHttp 5.3.2, JNA 5.18.1, appcompat, kotlinx-datetime/-serialization, minSdk 25. AAR 4.0 MB, `libferrostar.so` arm64 2.8 MB (gzip 0.8 MB). (https://repo1.maven.org/maven2/com/stadiamaps/ferrostar/core/0.61.0/) [M]
- Size of the Rust core: 11,890 lines including tests and OSRM/Valhalla adapters. [M]

**Verdict [A]:** Do not embed it. The app ↔ core contract (JSON, `nav_start`/`nav_fix`) is in place; Ferrostar would bring a second native library, JNA, OkHttp in an offline app and a second route model. Needed are snapping, progress, announcement timing, deviation with hysteresis, saving state; roughly a few hundred lines (estimate). Service, voice and restart we would have to design ourselves in either case.

**Adopt from Ferrostar:**
- Never count location fixes with poor accuracy as a deviation.
- Before “off route”, check all *later* steps (a shortcut is not a deviation).
- Advance a step only after going into *and* out of the turn area; a rule of its own for the destination, because one stays there.
- Separate “off route” from “recalculate”.
- Save state immediately on step change, otherwise at intervals; snapshot with a maximum age.
- Recording and replaying GPS traces as a form of testing.

## 4. Rust crates
Source: crates.io API `https://crates.io/api/v1/crates/<name>` [Q]; suitability [A].

| Crate | Version (date) | Licence | Suitability |
|---|---|---|---|
| osmpbf | 0.3.8 (2025-10-24) | MIT/Apache-2.0 | good for the packer, parallel; brings the old `memmap2` 0.5 (harmless) |
| memmap2 | 0.9.12 (2026-10-21) | MIT/Apache-2.0 | good for `graph.bin` |
| fst | 0.4.7 (2021-06-06) | Unlicense/MIT | works, but no release for a long time; see below |
| jni | 0.22.5 (2026-12-15) | MIT/Apache-2.0 | good; the project still uses 0.21 |
| uniffi | 0.33.0 (2026-11-25) | **MPL-2.0** | unnecessary for three functions with JSON |
| axum | 0.8.9 (2026-04-14) | MIT | good for the server |
| tiff | 0.11.3 (2026-02-10) | MIT | reads BigTIFF, LZW, Deflate, ZSTD, Float32/64; evaluate GeoTIFF tags yourself |
| geo | 0.34.0 (2026-11-30) | MIT/Apache-2.0 | dispensable, many dependencies |
| rstar | 0.14.0 (2026-11-01) | MIT/Apache-2.0 | consider only for the packer; on the phone a sorted grid in the file is enough |
| serde_json | 1.0.157 (2026-12-07) | MIT/Apache-2.0 | good |
| proptest | 1.12.0 (2026-10-10) | MIT/Apache-2.0 | good, tests only |

- **fst + Levenshtein:** the docs warn “experimental” and of dozens of MB of memory up to the fixed limit, then an error. (https://docs.rs/fst/0.4.7/fst/automaton/struct.Levenshtein.html) [Q] So: distance 1, from about 6 characters at most 2, limit the input length, treat an error as “no fuzzy search”, normalise accents and capitalisation first. [A]
- **MPL-2.0** only affects modified uniffi files; all other licences only require notices. A licence list in the app is needed nevertheless. [A]
- tiff formats: https://github.com/image-rs/image-tiff README [Q]

## 5. Reference router for 200 pairs per region

| Image (linux/arm64) | Tag | Size compressed | Note |
|---|---|---|---|
| **`ghcr.io/valhalla/valhalla`** | `3.9.3` | 242 MB (unpacked 684 MB) | recommended; one data set for all profiles |
| `ghcr.io/valhalla/valhalla-scripted` | `3.9.3` | 162 MB | builds tiles itself at start |
| `ghcr.io/project-osrm/osrm-backend` | `26.11.0-debian` | 129 MB | separate data set per profile (`foot.lua`, `bicycle.lua`) |
| `israelhikingmap/graphhopper` | `11.0` | 143 MB | from the community, looking for a new maintainer; no 11.1 tag found |

`osrm/osrm-backend` on Docker Hub is from 2021 and amd64 only. Sources: manifests on ghcr.io, https://hub.docker.com/v2/repositories/…/tags, https://github.com/IsraelHikingMap/graphhopper-docker-image-push [M]

**Valhalla, verified procedure** (Liechtenstein: tiles in 2.4 s, then routes for foot and bike over HTTP; local `latest` reports 3.9.3-478164b66) [M]:
```bash
D="docker run --rm --user $(id -u):$(id -g) -v $PWD:/d ghcr.io/valhalla/valhalla:3.9.3"
$D valhalla_build_config --mjolnir-tile-dir /d/tiles --mjolnir-tile-extract /d/tiles.tar \
   --mjolnir-admin '' --mjolnir-timezone '' > v.json
$D valhalla_build_tiles -c /d/v.json /d/region.osm.pbf
docker run -d --rm --name umweg-valhalla --user $(id -u):$(id -g) -p 127.0.0.1:8002:8002 -v $PWD:/d \
   ghcr.io/valhalla/valhalla:3.9.3 valhalla_service /d/v.json 2
curl -s http://127.0.0.1:8002/route -d '{"locations":[{"lat":53.55,"lon":9.99},{"lat":53.56,"lon":10.01}],
  "costing":"pedestrian","costing_options":{"pedestrian":{"shortest":true}},"directions_type":"none"}'
```
- Bike: `"costing":"bicycle"`. Response: `trip.summary.length` (km), `.time` (s), `legs[].shape` (polyline, 6 decimal places).
- Without `--mjolnir-admin`, country-dependent access rules may not apply; for ES/DE better build with the admin database (`valhalla_build_admins`). [A, not tested]
- `summary.cost` does not include `linear_cost_factors`; do not use it for comparison. [M]

**Fair comparison [A]:** check *length* with `shortest:true` against our shortest path (tests graph and access); *time* separately, with matched `walking_speed`/`cycling_speed`. Use the same OSM extract for both. Snap pairs to the same spot on both sides, otherwise you measure the snapping. E-scooter has no reference mode: compare against bike and explain deviations through rules.

**OSRM as a second opinion:** `osrm-extract -p /opt/foot.lua`, `osrm-partition`, `osrm-customize`, `osrm-routed --algorithm mld`; then `GET /route/v1/foot/{lon},{lat};{lon},{lat}?overview=full&geometries=polyline6`. (https://github.com/Project-OSRM/osrm-backend/blob/v26.11.0/README.md, `docs/http.md`) [Q, not tested]

## 6. Name and competitors

**“Umweg” is taken:**
- Play Store **“Umweg App”** (`eu.umweg.app`, Umweg Apps): *motorcycle navigation* with rain avoidance, offline navigation, “landschaftlich schöne Täler” (scenic valleys); 10+ downloads, as of 26.08.2026. (https://play.google.com/store/apps/details?id=eu.umweg.app) [Q]
- iOS **“Umweg - der Umweg ist das Ziel”** (the detour is the destination; since 2026-11-21) and **“Über Umwege: Spazieren gehen”** (by detours: going for a walk; since 2026-04-10; enter a destination, time target, round trip, bike). (https://itunes.apple.com/search?term=umweg&country=de&entity=software) [Q]
- **https://umweg.app** is the page of an announced Mac app (successor to Garmin BaseCamp). [Q] Our package ID `app.umweg` is the reverse of this third-party domain. In the Play Store it is not publicly taken (404), but better change it before publishing; afterwards that is no longer possible. [A]
- Trade mark registers (DPMA/EUIPO) not checked [?]. No generally known navigation brand “Umweg” was found.

**Competitors:**
- **Trail Router** (Android, 10,000+): prefers parks, forest, water, avoids traffic; round tour by length; sliders for nature, light, gradient. (https://play.google.com/store/apps/details?id=com.trailrouter) [Q]
- **Scenic Routes** (Android, Great Britain only, 10+): scenic / lit / direct / round trip by duration, live guidance. The most similar. (https://play.google.com/store/apps/details?id=uk.co.scenicroutes.twa) [Q]
- **komoot Trail View:** user photos as a map layer in the planner, no scenic route. (https://newsroom.komoot.com/216843-komoot-launches-trail-view-a-unique-proprietary-technology-that-brings-maps-to-life/) [S]
- **iOS:** meander (since 2026-11-24, selectable detour on foot), Detour (car). (iTunes search as above) [Q]
- No app was found that combines scenicness per way, a hard time budget, offline computation and e-scooter rules; the search was short and does not prove it.

## 7. Not checked
- Runtime of our search on the phone; all literature figures come from servers.
- Full texts of Lozano & Medaglia, Lu & Shahabi, Souffriau, Verbeeck (abstract or secondary source only).
- Valhalla build for Hamburg and Dénia; OSRM and GraphHopper images only checked in the registry.
- Trade mark rights.
