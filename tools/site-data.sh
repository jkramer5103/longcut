#!/bin/bash
# Generates web/data/new-york/ and web/wasm/ from package data. Just run it again after every format change.
#   tools/site-data.sh [new-york|denia]     denia for comparison with the test places in Spain
set -euo pipefail
root=$(cd "$(dirname "$0")/.." && pwd)
build=$root/build/umweg-app
cargo=$root/build/umweg-core/bin/c
pmtiles=$build/tools/pmtiles
osmium=$root/build/umweg/world/bin/osmium-root/usr/bin/osmium
export CARGO_TARGET_DIR=$build/target-site RAYON_NUM_THREADS=6
id=${1:-new-york}

case $id in
  new-york) # Manhattan up to the Met including the Brooklyn waterfront
    data=$root/build/umweg/world/new-york; bbox=40.695,-74.022,40.790,-73.945
    pbf=$data/osm/new-york.osm.pbf; map=$(ls "$data"/maps/map-*.pmtiles | tail -1) ;;
  denia)
    data=$root/build/umweg/data; bbox=38.800,0.050,38.870,0.170
    pbf=$data/osm/valencia.osm.pbf; map=$root/build/umweg/maps/denia-map.pmtiles ;;
  *) echo "unknown region $id" >&2; exit 1 ;;
esac
for f in "$pbf" "$map"; do [ -f "$f" ] || { echo "missing $f" >&2; exit 1; }; done
grep -q "\"$id\"" "$root/packer/regions.json" || { echo "packer/regions.json has no entry \"$id\"" >&2; exit 1; }
IFS=, read -r s w n e <<<"$bbox"

work=$build/site-work/$id
out=$root/web/data/new-york
mkdir -p "$work/osm" "$out" "$root/web/wasm"
# A small extract means a small graph: crop the raw data first, only link the rasters.
for d in dem wc chm; do [ -d "$data/$d" ] && ln -sfn "$data/$d" "$work/$d"; done
# The packer needs the coast beyond the extract.
[ -f "$data/osm/coast.osm.pbf" ] && ln -sfn "$data/osm/coast.osm.pbf" "$work/osm/coast.osm.pbf"
"$osmium" extract --overwrite --output-header="osmosis_replication_timestamp!" -b "$w,$s,$e,$n" -o "$work/osm/$id.osm.pbf" "$pbf"
# The packer reads the file names from regions.json.
for name in $(python3 -I -c 'import json,sys; print(*json.load(open(sys.argv[1]))[sys.argv[2]]["osm"])' "$root/packer/regions.json" "$id"); do
  [ "$name" = "$id" ] || ln -sfn "$id.osm.pbf" "$work/osm/$name.osm.pbf"
done

cd "$root"
# Build first, then start the programs directly: the wrapper appends -j8 to all arguments.
nice "$cargo" build --release -q -p longcut-packer
RUSTFLAGS="--remap-path-prefix=$HOME=~" nice "$cargo" build --release -q --target wasm32-unknown-unknown -p longcut-wasm
nice "$CARGO_TARGET_DIR/release/longcut-packer" graph --region "$id" --data "$work" --out "$work/region"
nice "$CARGO_TARGET_DIR/release/search" build "$bbox" "$work/search.bin" "$work/osm/$id.osm.pbf"
cp "$work/region/graph.bin" "$work/search.bin" "$out/"
cp "$CARGO_TARGET_DIR/wasm32-unknown-unknown/release/longcut_wasm.wasm" "$root/web/wasm/"
"$pmtiles" extract "$map" "$out/map.pmtiles" --bbox="$w,$s,$e,$n" --maxzoom=14 --quiet
node --test tools/site-test.mjs
node tools/site-routes.mjs "$id" "$root/web"
