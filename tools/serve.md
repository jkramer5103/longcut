# Longcut on a LAN

Run `node tools/serve.mjs` with Node.js 24 from the repository root. The checked-in WebAssembly binary is ready to use. No package install, region download or data preparation is required. The listener defaults to `127.0.0.1:8090`. Set `HOST` (`0.0.0.0` for the whole network) and `PORT` to change it. Do not put it on the open internet: anyone could use it to query Photon and BRouter.

Open `http://localhost:8090/`, or with `HOST=0.0.0.0` `http://<LAN-IP>:8090/` on the same network. The root redirects to `/go/`. Type a start and destination, paste coordinates as `latitude, longitude`, or tap the map. Selecting a result or pressing Enter plans the trip once both ends are set. Round trips only need a start. The original New York demo at `/index.html` has its own sample data.

Use HTTP on a trusted LAN. Traffic to this server is unencrypted. Browsers generally require a secure context for GPS and service workers, so use manual starts on LAN HTTP.

## What runs where

- A browser worker runs the Longcut WebAssembly engine. It chooses the road cells, decodes and joins them, then computes routes, alternatives, round trips and share links locally. There is no routing API or remote routing fallback.
- Address suggestions go through `POST /search` to Photon. Search text, language and an optional nearby location rounded to two decimal places leave the browser. Pasted coordinate pairs skip Photon. Set `PHOTON_URL` to use another compatible provider. The server caches up to 100 repeated searches for one minute.
- MapLibre fetches the visible vector tiles from OpenFreeMap. The map provider can infer the area being viewed.
- The worker can prefetch one cell at the first pin. It requests a narrow strip of cells along the trip or an area around a loop start. If roads fail to connect, it tries a wider area. The LAN server sees the requested cell IDs. For worldwide coverage, it fetches only the relevant index entries and compressed 1/32-degree cells from BRouter's RD5 files using HTTP byte ranges. The provider can infer the general area. The server rejects whole-file responses, checks the cell checksum and keeps up to 640 index or cell entries in memory for an hour.
- The worker keeps up to 96 cells in memory and loads up to six at once. Each planning attempt is limited to 96 cells and 24 MB of cell payload. Long trips and large detours may fail or omit alternatives. New areas, address searches and missing map tiles need connectivity. A loaded road network can support local recalculation during an outage.

BRouter's data server is [fine for testing, not for a product](https://github.com/abrensch/brouter/issues/1002): its owner asks products to run their own. The website does not use this mode. The live planning in the Android and iPhone apps does read from the same server, so it needs an own copy of the files before a wide release.

## Optional local road data

If you already have Longcut graphs, run `bash tools/split-cells.sh` with Rust, jq and gzip installed. It reads `$LONGCUT_CACHE/index.json` (default directory `~/.cache/longcut-web`) and splits existing `<id>-<osm_date>/graph.bin.gz` files into 1/64-degree cells. The index is an array of entries with `id`, `osm_date`, `country` and `bbox` in south, west, north, east order. The script skips missing graphs and already split directories. Restart the server to refresh its catalogue.

The browser prefers these cells where available. They preserve Longcut's street names, points of interest and scenic attributes. Worldwide cells use estimates from the road data for scenery and lack a street-name table for directions. Map labels still come from OpenFreeMap.

## Rebuild and test

After changing the Rust engine or decoder, rebuild the browser binary before running the web tests.

```sh
rustup target add wasm32-unknown-unknown
RUSTFLAGS="--remap-path-prefix=$HOME=~" cargo build --release --locked --target wasm32-unknown-unknown -p longcut-wasm --lib
cp target/wasm32-unknown-unknown/release/longcut_wasm.wasm web/wasm/
node --test tools/*-test.mjs
cargo test --locked -p longcut-core -p longcut-wasm -p longcut-packer --lib
```
