# Longcut on the iPhone

The port of the Android app in `ios/`: SwiftUI, MapLibre Native iOS 7.1.0 and the same Rust core (`ffi/`, a C ABI with JSON in and out). iOS 17 or newer. Rules, limits, texts and defaults follow the Kotlin code, including what goes on the network out of the box.

**Never run on a real iPhone.** CI has seen it in the simulator only.

## What is in it
Welcome with picture pairs, regions (background download with resume, SHA-256 and format check, automatic updates, `.longcut` import, asking for a new map), search (offline, online, voice, AI), places with photos and reviews, routes and round trips with taste, via points and another start, guidance with rerouting, natural or system voice, resume after the app was closed, shared trips and links, live traffic and speed cameras, walk history and learning, favourites and home/work/school, settings, reports, update and crash hints, satellite imagery, easter eggs, Live Activity, home screen widget, CarPlay (switched off, see below). Ten languages, light and dark, Dynamic Type, VoiceOver labels.

Code: `ios/App/{Core,Data,Map,Nav,Live,Voice,Geo,Car,UI}`, widget and Live Activity in `ios/Widgets/`. Strings and icons come from the Android resources (`tools/ios-strings.py`, `tools/ios-icons.py`); run them after changing `app/src/main/res`.

## Checked
In the iPhone simulator with the region `web/data/new-york` and a simulated position, in light/English and dark/German: welcome, catalogue from disk, download, delete, map, settings pages, category and search, place page, routes, guidance, end of a way and the look back, round trip at a large text size, the round trip link, a received trip link, the pages for AI keys and the wish.

Logic tests (`ios/Tests`) run there too, against the real core.

**Not checked anywhere:**
- A real iPhone: GPS with the screen off, voice over music and during calls, battery, haptics, Live Activity on the lock screen, the widget on the home screen
- CarPlay (never started, needs the entitlement)
- The natural voice on iOS (download and playback; the engine itself was run on Linux)
- A real region download over the network, in the background
- AI and TomTom with a real key; live sources in the app
- Landscape, VoiceOver itself, the eight languages besides English and German

## Different from Android
| Android | iPhone | Why |
|---|---|---|
| Installs its own updates, `ci` and debug channels | Shows the release page | iOS installs no packages |
| Android Auto, instrument cluster | CarPlay with a dashboard scene; three routes to choose from | Needs Apple's `carplay-maps` entitlement: `ios/CarPlay.entitlements` is ready, not switched on (`ios/project.yml`) |
| Android Auto helper through Shizuku | Missing | Does not exist on iOS |
| Spoken destination or NAVIGATE intent in the car | Missing | Would need SiriKit |
| Notification while guiding | Live Activity | |
| Guidance restarts when the system ends the app | Offered to go on at the next start | iOS does not restart apps |
| Vibration with the screen off | Only in the foreground | Haptics limit of iOS |
| `https://norobb.github.io/longcut/go` opens the app | Only `longcut:`, `geo:`, `google.navigation:` | Universal links need the paid developer account |
| "Other app" asks which | Opens Apple Maps | No chooser |
| Key page hidden from screenshots | Not hidden | No `FLAG_SECURE` |
| Speech recognition of the system | Apple's; without on-device support the sound goes to Apple | |
| Widget | Medium size only | A small one has one target, not three |
| Natural voice freed after guidance | Freed when memory gets short | |
| Region and voice downloads in the background | Regions only | |

## Not yet ported (Android, 2026-12-27)
The core's quicker notice of a missed turn comes with the next build. Missing on the iPhone: points on the map and the parked car, contacts, places from files, search in the visible part of the map, turns ahead, other ways and stops while guiding, the gliding position and the compass, the shorter wait before a new route, voice pace and choice, Catalonia, France and the Spanish camera list, the destinations widget. The texts for them are already in `Localizable.xcstrings`.

## Building without a Mac
`.github/workflows/ios.yml` runs on macOS runners (free for public repositories) for pushes to `ios` and for relevant changes on `main` and in pull requests: tests in the simulator (light and dark, with screenshots as artifacts) and the artifact `Longcut-unsigned-ipa`.

On a Mac: `brew install xcodegen`, `ios/build.sh`, open `ios/Longcut.xcodeproj`.

## Installing
The IPA is **unsigned**; iOS does not run it as it is. These limits are Apple's and were not tried with this build:

- **SideStore or AltStore with a free Apple ID**: they sign the IPA with your ID. The app expires after 7 days and has to be refreshed, and at most 3 such apps can be active. Keep the app extension (widget, Live Activity) when asked; without it guidance works but shows nothing on the lock screen. If the signing tool leaves out the Keychain entitlement, AI and TomTom keys cannot be saved.
- **TestFlight and the App Store** need the Apple Developer Program, 99 USD a year.

## Next
1. Install on a real iPhone and walk a route: location and voice with the screen off, over music, battery, Live Activity, natural voice.
2. Decide about the developer account; after that TestFlight, CarPlay and the web links.
