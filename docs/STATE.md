# Status

Read first: `BRIEF.md`, `DESIGN-LANGUAGE.md`, `ARCHITECTURE.md`. Evidence in `research/`.

## Decided
- Name **Longcut**, package `io.github.norobb.longcut`. No server, no trackers, no accounts.
- Modes: on foot, ordinary bicycle, e-scooter, car. The “car mode” is read as car navigation.
- A single public repo, `norobb/longcut`: source code, website (`web/`, on GitHub Pages via `.github/workflows/pages.yml`), README and the regions as release `regions`. Source-available under MITNC-1.0.
- 13 regions, format v2 (`GRAPH_FORMAT`), catalogue v1. Boundaries in `packer/regions.json`; rebuild the packer after a change.
- Languages: en (default), de, es, ca, fr, it, pt, nl, pl, tr. No native speaker has read the last seven.
- AI services only with your own key: OpenRouter first, then Gemini. TomTom key for traffic outside the open sources.

## New in 1.1
- Units (metric, miles with feet or yards), home, work and school, online search (Photon, CartoCiudad), AI wish with waypoints, self-update, satellite imagery, photos (Wikimedia Commons) and reviews (Mangrove), easter eggs, e-scooter is pushed where riding is forbidden.
- Trip links (`core/src/share.rs`), opened by the app and by the navigator `web/go/`. A shared route is never swapped for another one: after leaving it, both lead back to it.
- Every release has a normal and a debug APK; the `ci` prerelease always holds the newest build of `main`. The updater offers both choices. All builds carry the same signature.
- `-Pplay`: variant without the self-updater, for Google Play and thereby for real cars.
- On by default: online search, photos and reviews, update check. Everything else on the network is off by default. README and website say so; update them there when this changes.

## Route selection
- “Most scenic” looks for detours via scenic places. By car at most 1.4 · t + 5 min, otherwise 1.6 · t + 15 min, never more than 45 min extra.
- Paths that run back close alongside themselves are penalised. A route that is worse in everything is dropped.
- After leaving the route, “Most scenic” may take at most 1.3 · remaining time + 3 min, otherwise “Balanced” is used.

## Publishing
- Signing: `~/.config/longcut/signing.properties`; without the file an unsigned APK is produced. The key is only on the laptop.
- Regions: `CATALOG.md`. Website: `web/`, its data is built by `tools/site-data.sh`; `graph.bin`, `search.bin`, `map.pmtiles` and `web/wasm/` are checked in because the Action only uploads `web/`.
- README images: `docs/readme/make.py` (header, signs, GeoJSON and STL block), `tools/readme-shots.sh` (screenshots; look at each before checking in for whether an address is on it).

## Open
- Signing key: run `tools/ci-secrets.sh` once on the laptop. Until then CI builds the APKs but publishes nothing. Then `git tag v1.1.0 && git push origin v1.1.0` makes the first release.
- App Links: `https://norobb.github.io/.well-known/assetlinks.json` (repo norobb.github.io) with the certificate's SHA-256, for Play also Google's signing certificate. Until then `https` trip links open the browser.

## Unverified
- Android Auto on the Desktop Head Unit or in a car, battery on long distances, TalkBack. Android Auto shows apps from outside Google Play only in the Desktop Head Unit; a real car needs a Play install (internal testing is enough).
- AI and TomTom with a real key.
- Route time on a phone.
- No lawyer has checked whether Copernicus and WorldCover are compatible with the ODbL. Sources and terms are in the `NOTICE` of each region.

## Before the first release of the app (v1.1.0)
- Updater (install, wrong checksum, wrong certificate, same version, interrupted download) and minified release APK were tried on the simulator on 2026-12-26. Not yet on a phone.
- On ARM Linux, without `-Pandroid.enableResourceOptimizations=false` the release APK lacks manifest and resources, although the build reports success.
- `versionCode` must rise with every release and never be higher in a release than in a later CI build: Android refuses to go back.
