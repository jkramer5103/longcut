# Design decisions

The architecture and data flow are described in [ARCHITECTURE.md](ARCHITECTURE.md); this file records the product decisions behind them.

| Decision | Reason | Alternative considered |
|---|---|---|
| Keep routing and region data on the device. | A downloaded region should support map, search, routing, and guidance without a connection, and location should not leave the device. | Keep a server for route calculation. The project state records that the server was removed. |
| Rank routes by scenery under a hard time budget, with scenic, balanced, and direct choices. | A route can favor beauty without silently ignoring the time a user has. The direct option provides a clear reference. | Optimize only for shortest travel time, or expose a free-form tuning slider. The brief explicitly chooses route choices and no everyday sliders. |
| Build one Rust core behind a JSON contract for the app. | One implementation keeps route behavior consistent across the Kotlin boundary and is independently testable. | Reimplement routing in Kotlin. |
| Use local PMTiles for the map and terrain. | The map must work offline and the region assets can be packaged as files. | Fetch map tiles at runtime. |
| Verify region content and activate it atomically. | An interrupted or damaged download should not become the active region. | Replace active files in place. The app state documents SHA-256 verification and atomic activation tested against a local server. |
| One public repository, with the website data checked in. | Source, website and region downloads belong together, and GitHub Actions can publish `web/` as it is. | A private source repository next to a public one holding builds of the site. |
