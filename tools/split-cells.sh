#!/usr/bin/env bash
# Optional. Split only graphs already present on this machine. Never fetch a region.
set -euo pipefail
cd "$(dirname "$0")/.."
cache=${LONGCUT_CACHE:-$HOME/.cache/longcut-web}
cargo build --release --locked -p longcut-wasm --bin cells
jq -r '.[] | .id + "-" + .osm_date' "$cache/index.json" | while read -r dir; do
  src="$cache/$dir"
  [[ -f "$src/graph.bin.gz" && ! -d "$src/cells" ]] || continue
  work=$(mktemp -d "$src/cells.XXXXXX")
  gzip -dc "$src/graph.bin.gz" | target/release/cells "$work"
  find "$work" -type f -print0 | xargs -0 -P4 -n25 gzip -1
  mv "$work" "$src/cells"
  echo "$dir ready"
done
