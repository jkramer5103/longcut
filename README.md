<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/readme/hero-dark.svg">
  <img src="docs/readme/hero-light.svg" width="100%" alt="Longcut. Take the long way. A fingerpost offers three ways on foot from Grand Central to The Met: scenic 60 minutes, balanced 57, direct 54.">
</picture>

<p align="center">
  <a href="#showcase"><img src="docs/readme/nav-showcase.svg" height="36" alt="Showcase"></a>
  <a href="#features"><img src="docs/readme/nav-features.svg" height="36" alt="Features"></a>
  <a href="#regions"><img src="docs/readme/nav-regions.svg" height="36" alt="Regions"></a>
  <a href="#install"><img src="docs/readme/nav-install.svg" height="36" alt="Install"></a>
  <a href="#how-it-works"><img src="docs/readme/nav-how.svg" height="36" alt="How it works"></a>
  <a href="#privacy"><img src="docs/readme/nav-privacy.svg" height="36" alt="Privacy"></a>
  <a href="#build"><img src="docs/readme/nav-build.svg" height="36" alt="Build"></a>
</p>

<p align="center">
  <a href="#install"><img src="https://img.shields.io/badge/Android-10%2B%20arm64-2C7548" alt="Android 10 and newer, arm64"></a>
  <a href="https://norobb.github.io/longcut/"><img src="https://img.shields.io/badge/router-try%20it%20in%20the%20browser-FFCB1F" alt="Try the router in the browser"></a>
  <a href="LICENSE"><img src="https://img.shields.io/badge/licence-MITNC--1.0%2C%20source--available-59615B" alt="Licence MITNC-1.0, source-available"></a>
</p>

Longcut is an Android navigation app that finds the prettiest way instead of the fastest. On foot, by bike, by e-scooter or by car. Once a region is on the phone, map, search, routing and guidance work without a connection. No account, no server of its own.

**[Try the router in your browser](https://norobb.github.io/longcut/).** Same routing core, compiled to WebAssembly, on a map of New York.

> [!IMPORTANT]
> There is no app release yet. The first signed version will be v1.1.0. Until then you can [build it yourself](#build) or use the website. The [region downloads](#regions) are already there.

<details>
<summary>Kurz auf Deutsch</summary>

<br>

Longcut ist eine Android-App, die statt des schnellsten den schönsten Weg sucht, zu Fuß, mit Rad, E-Scooter oder Auto. Mit geladener Region funktioniert alles offline. Ohne Konto, ohne eigenen Server. Die [Website](https://norobb.github.io/longcut/) gibt es auch auf Deutsch, der Rechenkern läuft dort im Browser. Eine App-Fassung ist noch nicht veröffentlicht.

</details>

## Showcase

Recorded from the website in [`web/`](web/). Real router, real map data.

<p align="center">
  <img src="docs/readme/showcase-routes.webp" width="720" alt="Animation: tapping the scenic, balanced and direct signs, asking for more water and choosing Brooklyn Bridge Park. The route on the map changes each time.">
</p>
<p align="center"><sub>Three signs, three ways. Tap one, ask for more water, send it somewhere else.</sub></p>

<p align="center">
  <img src="docs/readme/showcase-walk.webp" width="720" alt="Animation: walking the route in 3D. A sign bends towards the next turn and a chart shows how scenic each stretch is.">
</p>
<p align="center"><sub>Both ways walked at once. The sign bends towards your next turn.</sub></p>

<p align="center">
  <img src="docs/readme/showcase-hour.webp" width="720" alt="Animation: moving the start time from noon to eleven at night. The sun sets and the route changes.">
</p>
<p align="center"><sub>Pretty at noon is not pretty at midnight.</sub></p>

### On the phone

<!-- shots -->
<p align="center">
  <img src="docs/readme/shots/home.webp" width="160" alt="App screenshot: home">
  <img src="docs/readme/shots/three-routes.webp" width="160" alt="App screenshot: three routes">
  <img src="docs/readme/shots/guidance.webp" width="160" alt="App screenshot: guidance">
  <img src="docs/readme/shots/satellite-dark.webp" width="160" alt="App screenshot: satellite dark">
  <img src="docs/readme/shots/satellite.webp" width="160" alt="App screenshot: satellite">
  <img src="docs/readme/shots/place-photos.webp" width="160" alt="App screenshot: place photos">
  <img src="docs/readme/shots/saved-place-pick-building.webp" width="160" alt="App screenshot: saved place pick building">
  <img src="docs/readme/shots/saved-places-list-dark.webp" width="160" alt="App screenshot: saved places list dark">
  <img src="docs/readme/shots/dark-home.webp" width="160" alt="App screenshot: dark home">
  <img src="docs/readme/shots/ai-wish-route.webp" width="160" alt="App screenshot: ai wish route">
</p>

<p align="center"><sub>In order: home, three routes, guidance, satellite dark, satellite, place photos, saved place pick building, saved places list dark, dark home, ai wish route.</sub></p>

<details>
<summary>Spoiler: what happens if you keep zooming out</summary>

<p align="center">
  <img src="docs/readme/shots/space-earth.webp" width="160" alt="App screenshot: space earth">
  <img src="docs/readme/shots/space-moon.webp" width="160" alt="App screenshot: space moon">
  <img src="docs/readme/shots/space-solar-system.webp" width="160" alt="App screenshot: space solar system">
  <img src="docs/readme/shots/easter-egg.webp" width="160" alt="App screenshot: easter egg">
</p>

<p align="center"><sub>In order: space earth, space moon, space solar system, easter egg.</sub></p>

</details>
<!-- /shots -->

## Two ways on a map

Grand Central to The Met on foot, at noon. Yellow is scenic, grey is direct. Pan and zoom it, tap a line for its numbers.

<!-- geojson -->
```geojson
{"type":"FeatureCollection","features":[{"type":"Feature","properties":{"route":"direct","minutes":54,"metres":3537,"scenery of 100":44,"stroke":"#59615B","stroke-width":3,"stroke-opacity":1},"geometry":{"type":"LineString","coordinates":[[-73.97721,40.75268],[-73.97721,40.75276],[-73.97778,40.75306],[-73.97777,40.75315],[-73.97885,40.75359],[-73.97849,40.7541],[-73.98011,40.75478],[-73.96339,40.77768],[-73.96331,40.77782],[-73.96344,40.77787],[-73.96308,40.77837],[-73.9632,40.77842],[-73.96257,40.77923]]}},{"type":"Feature","properties":{"route":"scenic","minutes":60,"metres":3931,"scenery of 100":62,"stroke":"#E0A800","stroke-width":6,"stroke-opacity":1},"geometry":{"type":"LineString","coordinates":[[-73.97721,40.75268],[-73.97708,40.75282],[-73.97736,40.75301],[-73.9773,40.75312],[-73.97554,40.75552],[-73.97841,40.75667],[-73.97804,40.75718],[-73.97828,40.75728],[-73.97358,40.76374],[-73.97406,40.76398],[-73.97371,40.76446],[-73.97352,40.76454],[-73.97349,40.76464],[-73.9737,40.76475],[-73.97308,40.76561],[-73.97356,40.76611],[-73.97331,40.76668],[-73.97342,40.76709],[-73.97328,40.7674],[-73.97321,40.76886],[-73.97298,40.76926],[-73.97314,40.76964],[-73.97258,40.77002],[-73.97168,40.77235],[-73.97183,40.77241],[-73.97126,40.77378],[-73.97051,40.77429],[-73.96969,40.77467],[-73.96919,40.77471],[-73.96883,40.77489],[-73.96859,40.77471],[-73.96735,40.7754],[-73.96683,40.77615],[-73.9665,40.77637],[-73.96504,40.7766],[-73.96485,40.7768],[-73.96438,40.77698],[-73.96395,40.77692],[-73.96332,40.7778],[-73.96344,40.77787],[-73.96308,40.77837],[-73.9632,40.77842],[-73.96257,40.77923]]}},{"type":"Feature","properties":{"name":"Grand Central","marker-color":"#1B6CA8","marker-symbol":"a"},"geometry":{"type":"Point","coordinates":[-73.9772,40.7527]}},{"type":"Feature","properties":{"name":"The Met","marker-color":"#1B6CA8","marker-symbol":"b"},"geometry":{"type":"Point","coordinates":[-73.9625,40.7792]}}]}
```

## Choose your own walk

It is noon at Grand Central. You are going to The Met. Open a sign.

<details>
<summary><b>&#9670; Scenic, 60 min</b></summary>

<br>

3.9 km. 1.9 km under trees, 990 m of old streets, 420 m by water. There are stairs.

<details>
<summary>Dawdle until ten at night, then set off</summary>

<br>

Still 60 minutes, but another line. 3.0 km of it is lit, and the router says that parts are not. It knows where the sun is.

</details>
</details>

<details>
<summary><b>&#8214; Balanced, 57 min</b></summary>

<br>

3.7 km. 1.7 km under trees, 850 m of old streets. Three minutes saved, and the water with them.

</details>

<details>
<summary><b>| Direct, 54 min</b></summary>

<br>

3.5 km. The shortest way, and still 1.5 km under trees. Some cities are kind.

</details>

<details>
<summary><b>Take a bike instead</b></summary>

<br>

Scenic takes 54 minutes for 5.8 km and you push for a bit. Direct takes 39 minutes for 3.7 km. On a scale of 100 for scenery they score 60 and 18.

</details>

<details>
<summary><b>Take a car instead</b></summary>

<br>

At noon the long way takes 18 minutes and passes 400 m of water, the short one takes 14. At ten at night only one way is offered, and it takes 14.

</details>

All numbers come from the routes the website ships ([`routes.json`](web/data/new-york/routes.json)). Think you can do better? [Ask for your own](https://norobb.github.io/longcut/).

## Features

| What | How |
|---|---|
| **Three ways** | &#9670; Scenic, &#8214; Balanced, &#124; Direct, each with its extra time. Or say when you have to be there. |
| **Why scenic** | Reasons come from the route data: water, trees, old streets, views, quiet. |
| **Round trips** | Out and back again in 30, 60 or 90 minutes. |
| **Time of day** | Sun position, computed offline: shade in summer, sunsets at viewpoints, lit streets at night. |
| **Four ways to travel** | Foot, bike, e-scooter, car. The scooter is pushed where riding it is banned and walking is allowed. |
| **Guidance** | Turns on screen, by voice and by vibration. The map tilts and buildings stand up. Android Auto. |
| **Search** | Places, addresses, shops with opening hours, coordinates. Offline first. |
| **Offline** | Regions carry map, relief, routing graph and search index. |

<details open>
<summary><b>New in 1.1</b></summary>

<br>

- Units: metric, miles with feet or miles with yards. Automatic by default.
- Home, work and school. Save one by tapping the building.
- Online search for what the region does not have, Spanish house numbers included.
- Say in your own words what you want and an AI provider of your choice turns it into a route with way points. Your key.
- The app looks for its own updates and installs them on a tap.
- Satellite view from public orthophoto services.
- Photos from Wikimedia Commons and open reviews from Mangrove on place pages.
- Some signs point further than the map goes.

</details>

<details>
<summary><b>And the rest</b></summary>

<br>

- A natural voice, female or male, downloaded once (129 MB) and spoken on the phone. No Catalan.[^voice]
- Jams, roadworks and closures when driving, off until switched on: German motorways, Spain, the Netherlands, New York, more with a TomTom key.
- Warnings for fixed speed cameras. Off out of the box in Germany, France, Switzerland and Italy, where they are banned.
- A first start with picture pairs instead of sliders, and it learns quietly from your feedback.
- Share a way as GPX, with start and end cut off.
- A record of past walks, a home screen widget, `geo:` links.
- Ten languages: English, German, Spanish, Catalan, French, Italian, Portuguese, Dutch, Polish, Turkish.

</details>

## Regions

13 regions, downloaded inside the app from the [`regions` release](https://github.com/norobb/longcut/releases/tag/regions). Each file is checked against its SHA-256 before it is used.[^sizes]

| Region | Country | Size | OSM data |
|---|:-:|--:|:-:|
| Amsterdam | NL | 115&nbsp;MB | 2026-12-18 |
| Barcelona | ES | 109&nbsp;MB | 2026-12-18 |
| Cinque Terre | IT | 28&nbsp;MB | 2026-12-24 |
| Dénia & Costa Blanca | ES | 53&nbsp;MB | 2026-12-24 |
| Edinburgh | GB | 49&nbsp;MB | 2026-12-18 |
| Hamburg | DE | 159&nbsp;MB | 2026-12-24 |
| Istanbul | TR | 69&nbsp;MB | 2026-12-18 |
| Kraków | PL | 94&nbsp;MB | 2026-12-24 |
| Lisbon | PT | 73&nbsp;MB | 2026-12-18 |
| New York | US | 114&nbsp;MB | 2026-12-18 |
| Paris | FR | 209&nbsp;MB | 2026-12-18 |
| Prague | CZ | 91&nbsp;MB | 2026-12-24 |
| San Francisco | US | 47&nbsp;MB | 2026-12-18 |

## Install

No release yet, see above. Once there is one:

1. Download the APK from [the latest release](https://github.com/norobb/longcut/releases/latest). Android 10 or newer, arm64.
2. Open it and allow your browser or file manager to install it. It does not come from the Play Store.
3. Answer the first questions, then download the region you are in.

> [!TIP]
> Android Auto only shows apps from outside the Play Store after you unlock its developer settings and allow unknown sources.

## How it works

One Rust core plans the route, guides and searches. The phone calls it through JNI, the website through WebAssembly. JSON in, JSON out.

```mermaid
flowchart LR
  subgraph pack["On a computer, per region"]
    OSM["OpenStreetMap"] --> P["packer"]
    RAS["elevation, land cover,<br/>canopy height"] --> P
    ML["beauty model"] --> P
    P --> REG[("region<br/>graph, search,<br/>map, relief")]
  end
  subgraph phone["Android"]
    APP["Kotlin, Compose"] -- "JSON over JNI" --> CORE["core (Rust)"]
    APP --> MAP["MapLibre"]
  end
  subgraph browser["Browser"]
    WEB["web/"] -- "JSON over Wasm" --> CORE2["the same core"]
  end
  REG -- "GitHub release" --> phone
  REG -- "New York, cut down" --> browser
```

### From question to three signs

```mermaid
flowchart TD
  Q["snap start and destination to the graph,<br/>cut out what a route could reach in time"] --> D["direct: least safety-weighted time, takes T"]
  D --> F["no budget: least discomfort.<br/>Fits the budget? Done, optimal"]
  F -- "too long" --> L["Lagrange: put a price on every second,<br/>get a valid way and a lower bound"]
  L --> X["label search closes the gap,<br/>or reports what is left"]
  F --> V["scenic only: compete with ways<br/>through beautiful places"]
  X --> V
  V --> O["drop near-duplicates and ways that are<br/>slower and no prettier"]
```

### The cost of a street

Every stretch `e` takes a time $t_e$ and has a beauty $b_e$ between 0 and 1, from the model, your taste and the hour. Its discomfort is

$$p_e = t_e \left( (1 - b_e)^2 + x_e + w_e \right)$$

$x_e$ is a surcharge that beauty cannot buy back: dangerous roads, unlit remote paths at night, pushing, ferries. $w_e$ is what an explicit wish or a flight of stairs adds. The square lets a very pretty way take several times as long as a mediocre one. A route $P$ is then

$$\min_{P} \sum_{e \in P} \left( p_e + \lambda t_e \right) \quad \text{subject to} \quad \sum_{e \in P} t_e \le B$$

| Sign | λ | Budget B, with T the time of the direct way, in seconds |
|---|--:|---|
| Scenic, foot, bike, scooter | 0.08 | min(1.6 T + 900, T + 2700) |
| Scenic, car | 0.08 | min(1.4 T + 300, T + 2700) |
| Balanced | 0.4 | 1.25 T + 180 |
| Direct | | no beauty, only $t_e (1 + x_e)$ |

With an arrival time set, scenic uses λ = 0.03 and that time as its budget. On motorways a car also collects extra discomfort. The source is [`core/src/cost.rs`](core/src/cost.rs) and [`core/src/route.rs`](core/src/route.rs); the search is [`core/src/solve.rs`](core/src/solve.rs).

### Measured

- The beauty model was trained on 212,212 photo ratings from ScenicOrNot and tested on 100 km blocks it had not seen. Rank correlation with people: hand-written rule 0.486, linear model 0.626, boosted trees 0.641. In towns: 0.262, 0.330, 0.370.[^model]
- From Dénia castle to the Marineta beach, "scenic" first took 23 minutes against 22 direct, along the same streets. Since discomfort grows with the square and detours through pretty places compete, the same request takes 26 minutes and passes 1.3 km of water instead of 0.85 km.[^journal]
- The constrained search is checked against exhaustive search on generated small graphs, 4,000 cases per run.[^journal]

Route time on a phone has not been measured.

### The mark in 3D

Drag it.

<!-- stl -->
```stl
solid fingerpost
 facet normal 0 -1 0
  outer loop
   vertex -3 -3 0
   vertex 3 -3 0
   vertex 3 -3 96
  endloop
 endfacet
 facet normal 0 1 0
  outer loop
   vertex -3 3 0
   vertex 3 3 96
   vertex 3 3 0
  endloop
 endfacet
 facet normal 0 -1 0
  outer loop
   vertex -3 -3 0
   vertex 3 -3 96
   vertex 0 -3 102
  endloop
 endfacet
 facet normal 0 1 0
  outer loop
   vertex -3 3 0
   vertex 0 3 102
   vertex 3 3 96
  endloop
 endfacet
 facet normal 0 -1 0
  outer loop
   vertex -3 -3 0
   vertex 0 -3 102
   vertex -3 -3 96
  endloop
 endfacet
 facet normal 0 1 0
  outer loop
   vertex -3 3 0
   vertex -3 3 96
   vertex 0 3 102
  endloop
 endfacet
 facet normal 0 0 -1
  outer loop
   vertex -3 -3 0
   vertex -3 3 0
   vertex 3 3 0
  endloop
 endfacet
 facet normal 0 0 -1
  outer loop
   vertex -3 -3 0
   vertex 3 3 0
   vertex 3 -3 0
  endloop
 endfacet
 facet normal 1 0 0
  outer loop
   vertex 3 -3 0
   vertex 3 3 0
   vertex 3 3 96
  endloop
 endfacet
 facet normal 1 0 0
  outer loop
   vertex 3 -3 0
   vertex 3 3 96
   vertex 3 -3 96
  endloop
 endfacet
 facet normal 0.894 0 0.447
  outer loop
   vertex 3 -3 96
   vertex 3 3 96
   vertex 0 3 102
  endloop
 endfacet
 facet normal 0.894 0 0.447
  outer loop
   vertex 3 -3 96
   vertex 0 3 102
   vertex 0 -3 102
  endloop
 endfacet
 facet normal -0.894 0 0.447
  outer loop
   vertex 0 -3 102
   vertex 0 3 102
   vertex -3 3 96
  endloop
 endfacet
 facet normal -0.894 0 0.447
  outer loop
   vertex 0 -3 102
   vertex -3 3 96
   vertex -3 -3 96
  endloop
 endfacet
 facet normal -1 0 0
  outer loop
   vertex -3 -3 96
   vertex -3 3 96
   vertex -3 3 0
  endloop
 endfacet
 facet normal -1 0 0
  outer loop
   vertex -3 -3 96
   vertex -3 3 0
   vertex -3 -3 0
  endloop
 endfacet
 facet normal 0 -1 0
  outer loop
   vertex -8 -5 74
   vertex 38 -5 74
   vertex 44 -5 81
  endloop
 endfacet
 facet normal 0 1 0
  outer loop
   vertex -8 -3 74
   vertex 44 -3 81
   vertex 38 -3 74
  endloop
 endfacet
 facet normal 0 -1 0
  outer loop
   vertex -8 -5 74
   vertex 44 -5 81
   vertex 38 -5 88
  endloop
 endfacet
 facet normal 0 1 0
  outer loop
   vertex -8 -3 74
   vertex 38 -3 88
   vertex 44 -3 81
  endloop
 endfacet
 facet normal 0 -1 0
  outer loop
   vertex -8 -5 74
   vertex 38 -5 88
   vertex -8 -5 88
  endloop
 endfacet
 facet normal 0 1 0
  outer loop
   vertex -8 -3 74
   vertex -8 -3 88
   vertex 38 -3 88
  endloop
 endfacet
 facet normal 0 0 -1
  outer loop
   vertex -8 -5 74
   vertex -8 -3 74
   vertex 38 -3 74
  endloop
 endfacet
 facet normal 0 0 -1
  outer loop
   vertex -8 -5 74
   vertex 38 -3 74
   vertex 38 -5 74
  endloop
 endfacet
 facet normal 0.759 0 -0.651
  outer loop
   vertex 38 -5 74
   vertex 38 -3 74
   vertex 44 -3 81
  endloop
 endfacet
 facet normal 0.759 0 -0.651
  outer loop
   vertex 38 -5 74
   vertex 44 -3 81
   vertex 44 -5 81
  endloop
 endfacet
 facet normal 0.759 0 0.651
  outer loop
   vertex 44 -5 81
   vertex 44 -3 81
   vertex 38 -3 88
  endloop
 endfacet
 facet normal 0.759 0 0.651
  outer loop
   vertex 44 -5 81
   vertex 38 -3 88
   vertex 38 -5 88
  endloop
 endfacet
 facet normal 0 0 1
  outer loop
   vertex 38 -5 88
   vertex 38 -3 88
   vertex -8 -3 88
  endloop
 endfacet
 facet normal 0 0 1
  outer loop
   vertex 38 -5 88
   vertex -8 -3 88
   vertex -8 -5 88
  endloop
 endfacet
 facet normal -1 0 0
  outer loop
   vertex -8 -5 88
   vertex -8 -3 88
   vertex -8 -3 74
  endloop
 endfacet
 facet normal -1 0 0
  outer loop
   vertex -8 -5 88
   vertex -8 -3 74
   vertex -8 -5 74
  endloop
 endfacet
 facet normal 0 -1 0
  outer loop
   vertex 8 3 70
   vertex -38 3 70
   vertex -44 3 63
  endloop
 endfacet
 facet normal 0 1 0
  outer loop
   vertex 8 5 70
   vertex -44 5 63
   vertex -38 5 70
  endloop
 endfacet
 facet normal 0 -1 0
  outer loop
   vertex 8 3 70
   vertex -44 3 63
   vertex -38 3 56
  endloop
 endfacet
 facet normal 0 1 0
  outer loop
   vertex 8 5 70
   vertex -38 5 56
   vertex -44 5 63
  endloop
 endfacet
 facet normal 0 -1 0
  outer loop
   vertex 8 3 70
   vertex -38 3 56
   vertex 8 3 56
  endloop
 endfacet
 facet normal 0 1 0
  outer loop
   vertex 8 5 70
   vertex 8 5 56
   vertex -38 5 56
  endloop
 endfacet
 facet normal 0 0 1
  outer loop
   vertex 8 3 70
   vertex 8 5 70
   vertex -38 5 70
  endloop
 endfacet
 facet normal 0 0 1
  outer loop
   vertex 8 3 70
   vertex -38 5 70
   vertex -38 3 70
  endloop
 endfacet
 facet normal -0.759 0 0.651
  outer loop
   vertex -38 3 70
   vertex -38 5 70
   vertex -44 5 63
  endloop
 endfacet
 facet normal -0.759 0 0.651
  outer loop
   vertex -38 3 70
   vertex -44 5 63
   vertex -44 3 63
  endloop
 endfacet
 facet normal -0.759 0 -0.651
  outer loop
   vertex -44 3 63
   vertex -44 5 63
   vertex -38 5 56
  endloop
 endfacet
 facet normal -0.759 0 -0.651
  outer loop
   vertex -44 3 63
   vertex -38 5 56
   vertex -38 3 56
  endloop
 endfacet
 facet normal 0 0 -1
  outer loop
   vertex -38 3 56
   vertex -38 5 56
   vertex 8 5 56
  endloop
 endfacet
 facet normal 0 0 -1
  outer loop
   vertex -38 3 56
   vertex 8 5 56
   vertex 8 3 56
  endloop
 endfacet
 facet normal 1 0 0
  outer loop
   vertex 8 3 56
   vertex 8 5 56
   vertex 8 5 70
  endloop
 endfacet
 facet normal 1 0 0
  outer loop
   vertex 8 3 56
   vertex 8 5 70
   vertex 8 3 70
  endloop
 endfacet
 facet normal 0 -1 0
  outer loop
   vertex -8 -5 38
   vertex 38 -5 38
   vertex 44 -5 45
  endloop
 endfacet
 facet normal 0 1 0
  outer loop
   vertex -8 -3 38
   vertex 44 -3 45
   vertex 38 -3 38
  endloop
 endfacet
 facet normal 0 -1 0
  outer loop
   vertex -8 -5 38
   vertex 44 -5 45
   vertex 38 -5 52
  endloop
 endfacet
 facet normal 0 1 0
  outer loop
   vertex -8 -3 38
   vertex 38 -3 52
   vertex 44 -3 45
  endloop
 endfacet
 facet normal 0 -1 0
  outer loop
   vertex -8 -5 38
   vertex 38 -5 52
   vertex -8 -5 52
  endloop
 endfacet
 facet normal 0 1 0
  outer loop
   vertex -8 -3 38
   vertex -8 -3 52
   vertex 38 -3 52
  endloop
 endfacet
 facet normal 0 0 -1
  outer loop
   vertex -8 -5 38
   vertex -8 -3 38
   vertex 38 -3 38
  endloop
 endfacet
 facet normal 0 0 -1
  outer loop
   vertex -8 -5 38
   vertex 38 -3 38
   vertex 38 -5 38
  endloop
 endfacet
 facet normal 0.759 0 -0.651
  outer loop
   vertex 38 -5 38
   vertex 38 -3 38
   vertex 44 -3 45
  endloop
 endfacet
 facet normal 0.759 0 -0.651
  outer loop
   vertex 38 -5 38
   vertex 44 -3 45
   vertex 44 -5 45
  endloop
 endfacet
 facet normal 0.759 0 0.651
  outer loop
   vertex 44 -5 45
   vertex 44 -3 45
   vertex 38 -3 52
  endloop
 endfacet
 facet normal 0.759 0 0.651
  outer loop
   vertex 44 -5 45
   vertex 38 -3 52
   vertex 38 -5 52
  endloop
 endfacet
 facet normal 0 0 1
  outer loop
   vertex 38 -5 52
   vertex 38 -3 52
   vertex -8 -3 52
  endloop
 endfacet
 facet normal 0 0 1
  outer loop
   vertex 38 -5 52
   vertex -8 -3 52
   vertex -8 -5 52
  endloop
 endfacet
 facet normal -1 0 0
  outer loop
   vertex -8 -5 52
   vertex -8 -3 52
   vertex -8 -3 38
  endloop
 endfacet
 facet normal -1 0 0
  outer loop
   vertex -8 -5 52
   vertex -8 -3 38
   vertex -8 -5 38
  endloop
 endfacet
 facet normal 0 -1 0
  outer loop
   vertex 14 -7 76
   vertex 19 -7 81
   vertex 14 -7 86
  endloop
 endfacet
 facet normal 0 1 0
  outer loop
   vertex 14 -5 76
   vertex 14 -5 86
   vertex 19 -5 81
  endloop
 endfacet
 facet normal 0 -1 0
  outer loop
   vertex 14 -7 76
   vertex 14 -7 86
   vertex 9 -7 81
  endloop
 endfacet
 facet normal 0 1 0
  outer loop
   vertex 14 -5 76
   vertex 9 -5 81
   vertex 14 -5 86
  endloop
 endfacet
 facet normal 0.707 0 -0.707
  outer loop
   vertex 14 -7 76
   vertex 14 -5 76
   vertex 19 -5 81
  endloop
 endfacet
 facet normal 0.707 0 -0.707
  outer loop
   vertex 14 -7 76
   vertex 19 -5 81
   vertex 19 -7 81
  endloop
 endfacet
 facet normal 0.707 0 0.707
  outer loop
   vertex 19 -7 81
   vertex 19 -5 81
   vertex 14 -5 86
  endloop
 endfacet
 facet normal 0.707 0 0.707
  outer loop
   vertex 19 -7 81
   vertex 14 -5 86
   vertex 14 -7 86
  endloop
 endfacet
 facet normal -0.707 0 0.707
  outer loop
   vertex 14 -7 86
   vertex 14 -5 86
   vertex 9 -5 81
  endloop
 endfacet
 facet normal -0.707 0 0.707
  outer loop
   vertex 14 -7 86
   vertex 9 -5 81
   vertex 9 -7 81
  endloop
 endfacet
 facet normal -0.707 0 -0.707
  outer loop
   vertex 9 -7 81
   vertex 9 -5 81
   vertex 14 -5 76
  endloop
 endfacet
 facet normal -0.707 0 -0.707
  outer loop
   vertex 9 -7 81
   vertex 14 -5 76
   vertex 14 -7 76
  endloop
 endfacet
 facet normal 0 -1 0
  outer loop
   vertex -16 -12 -4
   vertex 16 -12 -4
   vertex 16 -12 0
  endloop
 endfacet
 facet normal 0 1 0
  outer loop
   vertex -16 12 -4
   vertex 16 12 0
   vertex 16 12 -4
  endloop
 endfacet
 facet normal 0 -1 0
  outer loop
   vertex -16 -12 -4
   vertex 16 -12 0
   vertex -16 -12 0
  endloop
 endfacet
 facet normal 0 1 0
  outer loop
   vertex -16 12 -4
   vertex -16 12 0
   vertex 16 12 0
  endloop
 endfacet
 facet normal 0 0 -1
  outer loop
   vertex -16 -12 -4
   vertex -16 12 -4
   vertex 16 12 -4
  endloop
 endfacet
 facet normal 0 0 -1
  outer loop
   vertex -16 -12 -4
   vertex 16 12 -4
   vertex 16 -12 -4
  endloop
 endfacet
 facet normal 1 0 0
  outer loop
   vertex 16 -12 -4
   vertex 16 12 -4
   vertex 16 12 0
  endloop
 endfacet
 facet normal 1 0 0
  outer loop
   vertex 16 -12 -4
   vertex 16 12 0
   vertex 16 -12 0
  endloop
 endfacet
 facet normal 0 0 1
  outer loop
   vertex 16 -12 0
   vertex 16 12 0
   vertex -16 12 0
  endloop
 endfacet
 facet normal 0 0 1
  outer loop
   vertex 16 -12 0
   vertex -16 12 0
   vertex -16 -12 0
  endloop
 endfacet
 facet normal -1 0 0
  outer loop
   vertex -16 -12 0
   vertex -16 12 0
   vertex -16 12 -4
  endloop
 endfacet
 facet normal -1 0 0
  outer loop
   vertex -16 -12 0
   vertex -16 12 -4
   vertex -16 -12 -4
  endloop
 endfacet
endsolid fingerpost
```

## Privacy

No account, no tracker, no server of ours. Routes are computed on the phone. These are the features that go online, and whom they talk to:

| Feature | Out of the box | Talks to | What goes out |
|---|:-:|---|---|
| Online search, when the region has nothing fitting | on | [Photon](https://photon.komoot.io) | What you typed, the app language, your position rounded to 0.1° |
| Spanish house numbers, part of online search | on | [CartoCiudad](https://www.cartociudad.es) | What you typed, sometimes with the town |
| Photos and reviews, when a place page opens | on | [Wikimedia Commons](https://commons.wikimedia.org), [Mangrove](https://mangrove.reviews) | The place's coordinates |
| Update check, at most daily at start | on | GitHub | An ordinary request |
| Region list and downloads | on request | GitHub | An ordinary request |
| Natural voice | on request | GitHub (sherpa-onnx release) | An ordinary request |
| Reviews on Google Maps | on tap | Google, in your browser | The place's name and address |
| Streamed map | off | [OpenFreeMap](https://openfreemap.org) | Which map tiles you look at |
| Satellite view | off | EOX, USGS, IGN (France and Spain), PDOK, GUGiK, ČÚZK, Hamburg LGV | Which map tiles you look at |
| Traffic and closures, car only | off | Autobahn GmbH, DGT, NDW, NYC Open Data, TomTom with your key | Motorway numbers or, for TomTom, the area |
| AI wish | your key | Gemini, OpenAI, Anthropic or your compatible service | Your sentence, names and kinds of places nearby. No coordinates |
| AI route description | your key | the same | Numbers, and names along the way. No coordinates, streets or destination |

Each of the features that is on can be switched off in the settings. The voice of your phone and its location service follow the phone's own rules. The website loads everything from GitHub Pages and contacts nobody else.

## Limits and untested

> [!WARNING]
> Longcut reads a map, not the road. A way it suggests may be closed, locked or unpleasant today. Look up.

- Android only.
- Not tried: Android Auto in a real car, battery drain over long distances, TalkBack.
- AI and TomTom have not been run with real keys.
- The in-app updater has not yet installed a real update, and the shrunk release build has not yet been used on a device.
- Catalan, French, Italian, Portuguese, Dutch, Polish and Turkish have not been read by a native speaker.
- The beauty model learned in Great Britain. Elsewhere it has only been judged by eye.
- Scenery scores come from data and a model. Now and then it likes a wall.
- Code comments and most internal documents are in German.

## Build

You need Rust (the version is pinned in [`rust-toolchain.toml`](rust-toolchain.toml)), JDK 21, and the Android SDK (compile SDK 37.2) with an NDK.

```sh
git clone https://github.com/norobb/longcut
cd longcut
cargo test -p longcut-core        # the routing core
tools/app-native.sh               # Rust library into app/src/main/jniLibs
./gradlew :app:assembleDebug      # the APK
```

A release build is signed only if `~/.config/longcut/signing.properties` exists.

<details>
<summary>Website, regions, README art</summary>

<br>

```sh
npx http-server web                              # needs range requests, python -m http.server has none
node --test tools/site-test.mjs                  # website tests
tools/site-data.sh                               # rebuild website data and Wasm, needs the raw data
uv run --with fonttools python docs/readme/make.py   # hero, signs, map and 3D block
tools/readme-shots.sh                            # phone screenshots into this README
```

Region packages are built by [`packer/`](packer/), see [`docs/CATALOG.md`](docs/CATALOG.md). The website is published from `web/` by [GitHub Actions](.github/workflows/pages.yml).

</details>

## Repository

| Folder | What is in it |
|---|---|
| [`core/`](core/) | Format, costs, search, guidance, descriptions. No network, no Android. |
| [`packer/`](packer/) | Builds regions from OpenStreetMap and rasters |
| [`ml/`](ml/) | Training and testing of the beauty model |
| [`jni/`](jni/), [`wasm/`](wasm/) | Thin shells around the core |
| [`app/`](app/) | The Android app |
| [`web/`](web/) | The website, with the router in the browser |
| [`brand/`](brand/) | Mark, icon, font |
| [`tools/`](tools/) | Build and test scripts |
| [`docs/`](docs/) | [Architecture](docs/ARCHITECTURE.md), [design language](docs/DESIGN-LANGUAGE.md), [engineering journal](docs/ENGINEERING_JOURNAL.md), [risks](docs/RISKS.md) |

## Data and licences

| Data | Licence |
|---|---|
| [OpenStreetMap](https://www.openstreetmap.org/copyright), map and routing graph | ODbL 1.0 |
| Region packages | ODbL 1.0, with a `NOTICE` naming every source |
| [ScenicOrNot](https://scenicornot.datasciencelab.co.uk), model training | ODbL 1.0 |
| [ESA WorldCover 2021](https://esa-worldcover.org) | CC BY 4.0 |
| [Meta and WRI canopy height maps](https://ai.meta.com/blog/world-resources-institute-dino-canopy-height-maps-v2/) | CC BY 4.0 |
| [Copernicus DEM](https://dataspace.copernicus.eu/explore-data/data-collections/copernicus-contributing-missions/collections-description/COP-DEM), [Mapterhorn](https://mapterhorn.com/attribution) and national elevation models | their own terms |

The full credit lines are in the app under sources and in each `NOTICE`. No lawyer has checked whether the Copernicus and WorldCover terms sit well with the ODbL.

## Licence

The code is [MITNC-1.0](LICENSE): the MIT licence with a "No Claude" clause. Anyone may use, change, share and sell it, except Anthropic and those acting for it. Because it shuts someone out, it is not an open-source licence. The source is available. Data keeps its own licence, as above.

## Credits

[MapLibre](https://maplibre.org), [Protomaps](https://protomaps.com), [PMTiles](https://github.com/protomaps/PMTiles), [three.js](https://threejs.org), [fst](https://github.com/BurntSushi/fst), [sherpa-onnx](https://github.com/k2-fsa/sherpa-onnx), [ONNX Runtime](https://github.com/microsoft/onnxruntime), [Supertonic](https://github.com/supertone-inc/supertonic) (model under [OpenRAIL-M](https://huggingface.co/Supertone/supertonic-3)), Material Symbols, Noto Sans, and [National Park](https://github.com/benhoepner/National-Park), a typeface drawn from the routed wooden signs of the US National Park Service. Design rules owe to Swiss and German trail signs, [unslop](https://github.com/heydamir/unslop) by Damir Sokolovsky (CC BY 4.0) and [Hallmark](https://github.com/Nutlope/hallmark).

[^voice]: Size from `DOWNLOAD_BYTES` in the app, 128,774,318 bytes.
[^sizes]: Sum of the files per region as listed in the release's `catalog.json`, in millions of bytes.
[^model]: Spearman correlation, from the [engineering journal](docs/ENGINEERING_JOURNAL.md). Boosted trees ship.
[^journal]: [Engineering journal](docs/ENGINEERING_JOURNAL.md).
