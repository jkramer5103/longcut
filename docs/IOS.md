# Longcut on the iPhone

A first, small app in `ios/`: SwiftUI, MapLibre Native iOS 7.1.0 and the same Rust core as on Android (`ffi/`, a C ABI with JSON in and out). iOS 17 or newer.

**Not tried on a real iPhone.** What CI has seen is listed under "Checked"; everything else is written but untested.

## What stands
| Area | Does | Code |
|---|---|---|
| Map | Style from the PMTiles files of the installed regions (relief if the region has it), own position | `ios/App/Map/` |
| Regions | Catalogue of the GitHub release, download with progress, size and SHA-256 check, graph format check, delete; excluded from backup | `ios/App/Data/Regions.swift` |
| Search | Places, streets and addresses through the core | `AppModel.search` |
| Routes | Up to three (scenic, balanced, direct) with time, reasons and warnings; walking, cycling, e-scooter, car; round trips of 20 to 60 minutes | `ios/App/UI/HomeView.swift` |
| Guidance | Next turn and distance, system voice, background location, screen stays on | `ios/App/Nav/` |

German and English, light and dark, Dynamic Type, VoiceOver labels.

## Checked
In the iPhone simulator, with the region `web/data/new-york` and a simulated position, once in light/English and once in dark/German:

- Catalogue from disk, download with size and SHA-256 check, delete
- Map and own position, search, routes on foot, start of guidance with turn plate and remaining time and distance
- A round trip of 30 minutes and the screens after it at a large text size
- The Swift types against the core, and that the catalogue refuses file names that are paths

**Not checked:** a real download over the network, stopping one or a damaged file; cycling, e-scooter and car; spoken guidance; location with the screen off; arriving and leaving the way; landscape; VoiceOver itself.

## Building without a Mac
`.github/workflows/ios.yml` does it on a macOS runner (free for public repositories), for pushes to `ios` and for changes of `ios/`, `ffi/` or `core/` on `main` and in pull requests:

1. `ios/build.sh`: core for `aarch64-apple-ios` and `aarch64-apple-ios-sim` as `LongcutCore.xcframework`, the test fixture, then XcodeGen (`ios/project.yml`; no `.xcodeproj` in git).
2. Tests in the iPhone simulator (see "Checked"); the workflow switches the simulator between light and dark.
3. Artifacts: `screenshots` and `Longcut-unsigned-ipa` (about 5 MB).

On a Mac: `brew install xcodegen`, `ios/build.sh`, open `ios/Longcut.xcodeproj`.

The strings are in `ios/App/Resources/Localizable.xcstrings`; most have the key and wording of the Android app.

## Installing
The IPA is **unsigned**; iOS does not run it as it is. These limits are Apple's and were not tried with this build:

- **SideStore or AltStore with a free Apple ID**: they sign the IPA with your ID. The app expires after 7 days and has to be refreshed, and at most 3 such apps can be active.
- **TestFlight and the App Store** need the Apple Developer Program, 99 USD a year.
- **CarPlay** needs an entitlement that Apple grants on request, presumably only to the paid account.

## Missing compared with Android
- Rerouting when you leave the way (it is only said and shown)
- Resuming a download, downloads in the background, updating regions by itself, importing a `.longcut` file, asking for a new region
- Via points, choosing a start other than your position, places around you and their pages
- Own turn arrows (SF Symbols for now), highlights and their blazes, swinging plates, buildings in 3D
- Miles and feet; the other eight languages
- Taste settings and learning, history of walks
- Carrying on guidance after the app was closed
- Sharing trips and links, AI search, live traffic and cameras, widget, CarPlay
- For the App Store: privacy manifest (`PrivacyInfo.xcprivacy`), licence page in the app

## Next steps, in this order
1. Install on a real iPhone and walk a route: location in the background, voice with the screen off and over music, battery.
2. Rerouting.
3. Resumable background downloads, so that a large region survives leaving the app.
4. Start and via points, places.
5. Sharing (the core already makes the codes; the app needs the `longcut://` scheme).
6. Decide about the developer account; after that TestFlight, then CarPlay.
