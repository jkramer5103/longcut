# Status

Read first: `BRIEF.md`, `DESIGN-LANGUAGE.md`, `ARCHITECTURE.md`. Evidence in `research/`.

## Decided
- Name **Longcut**, package `io.github.norobb.longcut`. No server, no trackers, no accounts.
- Modes: on foot, ordinary bicycle, e-scooter, car. The “car mode” is read as car navigation.
- A single public repo, `norobb/longcut`: source code, website (`web/`, on GitHub Pages via `.github/workflows/pages.yml`), README and the regions as release `regions`. Source-available under MITNC-1.0.
- 16 regions in the web navigator and the app, more in the app on request, format v2 (`GRAPH_FORMAT`), catalogue v1. Boundaries in `packer/regions.json`; rebuild the packer after a change.
- Languages: en (default), de, es, ca, fr, it, pt, nl, pl, tr. No native speaker has read the last seven.
- AI services only with your own key: OpenRouter first, then Gemini. TomTom key for traffic outside the open sources.

## New in 1.1 and 1.2
- Units (metric, miles with feet or yards), home, work and school, online search (Photon, CartoCiudad), AI wish with waypoints, self-update, satellite imagery, photos (Wikimedia Commons) and reviews (Mangrove), easter eggs, e-scooter is pushed where riding is forbidden.
- Trip links (`core/src/share.rs`), opened by the app and by the navigator `web/go/`. A shared route is never swapped for another one: after leaving it, both lead back to it.
- Every release has a normal and a debug APK; the `ci` prerelease always holds the newest build of `main`. The updater offers both choices. All builds carry the same signature.
- `-Pplay`: variant without the self-updater, for Google Play.
- Real cars without Google Play: Settings → Android Auto (`CarInstall.kt`). Android Auto wants the system installer as initiator and Play as installer; through Shizuku the app starts that installer over itself. An ordinary update loses it again, one through Shizuku keeps it. Where Shizuku runs as root, the service becomes the shell user first: the installer closes at once for uid 0 ("Invalid URI: content"). The button of 1.2.1 did it on a rooted phone with Android 17 (2026-12-26).
- Reports without a GitHub account go to the public ntfy topic `longcut-app-reports`; `.github/workflows/reports.yml` turns them into issues labelled `from-app` every two hours. ntfy keeps them for 12 hours.
- House numbers of Dénia and Barcelona come from the official register besides OSM (`tools/addresses.py`, steps in `CATALOG.md`).
- Places come from Overture Maps besides OSM (`tools/places.py`). In a sample of Dénia, 16 % lay more than 250 m from their registered address.
- Regions are built by the workflow `regions.yml` (`tools/region.sh`), by hand or on request: app and web navigator post to the public ntfy topic `longcut-map-requests`, the workflow looks every ten minutes, builds at most 3 per run and 24 per day and tries each five times. GitHub's schedule skips runs for hours, so a timer on the owner's server starts the workflow when a request waits; building stays with GitHub. Its memory is `requests.json` in the release `regions`. Some GitHub machines are refused by Geofabrik; that run fails early, start it again.
- Region updates: the workflow rebuilds regions whose data is older than 30 days (`ids` = `old`, daily), the app loads newer data once a day on unmetered networks, never during guidance (`RegionLoader.autoUpdate`).
- Sand beaches can be walked (`packer/src/beaches.rs`): a line along the water, joined to the ways that reach it, on foot only. Dry river beds may be crossed too; not checked on site.
- iPhone app: the port of the Android app in `ios/` with the core through `ffi/`, built and tested by `ios.yml` in the simulator only, released on its own as prerelease `ios-v1.3.0` (not "latest", so the Android updater does not see it; the tag does not start CI), never tried on an iPhone. What differs and what is unchecked: `IOS.md`. A feature added to Android belongs in `ios/` too.
- Way wish (`data/WayWish.kt`): on a planned way, say or type how you would like to go ("rather by the sea"). Simple wishes are understood without AI, others need it. The points come from the region's map and the core routes over them.
- AI search (`data/AiSearch.kt`): the AI turns a sentence into search texts, a kind and a town; the hits always come from the region's map and Photon. The core understands plain sentences without AI too (`find` in `core/src/search.rs`).
- `tools/serve.mjs` (`tools/serve.md`): the web navigator without regions, for local use only. Its road cells come from brouter.de, whose owner does not want products on that server ([issue 1002](https://github.com/abrensch/brouter/issues/1002)).
- Live planning on Android (`data/RoadCells.kt`) and iPhone (`ios/App/Data/RoadCells.swift`) reads the same files from brouter.de, decodes them with `cells/` and routes on the phone. **Open before a wide release:** host an own copy of the RD5 files and change the address in both. Access can end without notice; installed regions keep working.
- Vehicles on the map are drawn in code (`map/Vehicles.kt`). Favourites are in `favourites.json`, home, work and school still in `spots.json`.
- `avoid` (toll, motorway, ferry, unpaved) in route and round trip requests is a surcharge, not a ban.
- On by default: live map and routes on new installs, online search, photos and reviews, update check. Everything else on the network is off by default. README and website say so; update them there when this changes.

## Route selection
- “Most scenic” looks for detours via scenic places. By car at most 1.4 · t + 5 min, otherwise 1.6 · t + 15 min, never more than 45 min extra.
- Paths that run back close alongside themselves are penalised. A route that is worse in everything is dropped.
- After leaving the route, “Most scenic” may take at most 1.3 · remaining time + 3 min, otherwise “Balanced” is used.

## Checking the core on real regions
- `cargo run --release -p longcut-core --example soak -- 20 <region>/graph.bin` plans and drives 20 random trips per profile and prints what went wrong, each with a request to repeat it; `SEED` for other trips. Run it after changes to `route.rs`, `solve.rs`, `describe.rs` or `nav.rs` and compare with the version before.

## Publishing
- Signing: `~/.config/longcut/signing.properties`; without the file an unsigned APK is produced. The key is on the laptop and, encrypted, in the repository secrets.
- Regions: `CATALOG.md`. Website: `web/`, its data is built by `tools/site-data.sh`; `graph.bin`, `search.bin`, `map.pmtiles` and `web/wasm/` are checked in because the Action only uploads `web/`.
- README images: `docs/readme/make.py` (header, signs, GeoJSON and STL block), `tools/readme-shots.sh` (screenshots; look at each before checking in for whether an address is on it).

## Open
- Next release: raise `versionCode` and `versionName` in `app/build.gradle.kts` and `MARKETING_VERSION` in `ios/project.yml`, push, wait for the workflows CI and iOS, then `git tag -a vX.Y.Z` with the release notes as message (the updater shows them) and `git push origin vX.Y.Z`. CI signs and publishes the APKs; the IPA is the artifact `Longcut-unsigned-ipa` of the iOS run, uploaded by hand as `longcut-X.Y.Z-ios-alpha-unsigned.ipa`. The key is in the repository secrets since 2026-12-26 (`tools/ci-secrets.sh`).
- App Links: `.well-known/assetlinks.json` lives in the repo norobb.github.io. For a Play release, Google's signing certificate has to be added there.

## Unverified
- A whole drive guided in Android Auto, battery on long distances, TalkBack. Longcut has opened in a real car (Android 17, 2026-12-26).
- AI and TomTom with a real key.
- Route time on a phone.
- No lawyer has checked whether Copernicus and WorldCover are compatible with the ODbL. Sources and terms are in the `NOTICE` of each region.

## Releases
- Updater (install, wrong checksum, wrong certificate, same version, interrupted download) and minified release APK were tried on the simulator on 2026-12-26. Not yet on a phone.
- On ARM Linux, without `-Pandroid.enableResourceOptimizations=false` the release APK lacks manifest and resources, although the build reports success.
- `versionCode` must rise with every release and never be higher in a release than in a later CI build: Android refuses to go back.
