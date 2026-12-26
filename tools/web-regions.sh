#!/bin/bash
# Fills web/regions/ (not in Git) from the release "regions", for the web navigator. GitHub releases send no
# CORS header, so the browser cannot load them from there. All 13 come to about 550 MB; Pages allows 1 GB.
#   tools/web-regions.sh [id …]      without ids: all regions
# Needs gh and pmtiles (PMTILES=/path/to/pmtiles).
set -euo pipefail
cd "$(dirname "$0")/.."
out=web/regions pmtiles=${PMTILES:-pmtiles}
work=$(mktemp -d); trap 'rm -rf "$work"' EXIT
mkdir -p "$out"
gh release download regions -R norobb/longcut -p catalog.json -D "$work"
if (($#)); then ids=("$@"); else mapfile -t ids < <(jq -r '.regions[].id' "$work/catalog.json"); fi

one() {
  local id=$1 dir=$work/$1 to=$out/$1 names
  mkdir -p "$dir" "$to"
  names=$(jq -r --arg id "$id" '.regions[] | select(.id == $id) | .files[] | select(.name | contains("-relief-") | not) | "\(.sha256)  \(.name)"' "$work/catalog.json")
  [ -n "$names" ] || { echo "no region \"$id\" in the catalogue" >&2; return 1; }
  # shellcheck disable=SC2046
  gh release download regions -R norobb/longcut -D "$dir" $(awk '{print "-p " $2}' <<<"$names")
  (cd "$dir" && sha256sum --quiet -c <<<"$names")
  gzip -9 -c "$dir/$id-graph.bin" >"$to/graph.bin.gz"
  gzip -9 -c "$dir/$id-search.bin" >"$to/search.bin.gz"
  "$pmtiles" extract "$dir/$id"-map-*.pmtiles "$to/map.pmtiles" --maxzoom=14 --quiet
  cp "$dir/$id-NOTICE" "$to/NOTICE.txt"
  rm -r "$dir"
  echo "$id: $(du -ch "$to"/* | tail -1 | cut -f1)"
}
export -f one; export work out pmtiles
printf '%s\n' "${ids[@]}" | xargs -P 4 -I{} bash -euo pipefail -c 'one {}'

# What the page offers: only what is really there, `size` is the download for planning (without the map).
for g in "$out"/*/graph.bin.gz; do
  d=$(dirname "$g"); id=$(basename "$d")
  jq --arg id "$id" --argjson size "$(cat "$d"/*.gz | wc -c)" '.regions[] | select(.id == $id) | {id, name, country, bbox, osm_date, size: $size}' "$work/catalog.json"
done | jq -s . >"$out/index.json"
jq -r '"\(length) regions"' "$out/index.json"
