#!/bin/bash
# Builds one region from public sources into <outdir>/<id>/: graph.bin, search.bin, map- and relief-<date>.pmtiles,
# NOTICE, region.json and def.json (the entry `release catalog` and `check` need in LONGCUT_REGIONS).
#   tools/region.sh <id> <outdir>
# <id> is a key of packer/regions.json, or of the file in LONGCUT_REGIONS (same format). An entry without a name
# (a request: only a bbox) is named after the biggest town in it, and the folder carries that name; ids already in
# use go in LONGCUT_TAKEN. Exit status 3: there is nothing to map there.
# Needs cargo, curl, jq, osmium, gdal, python3 with duckdb; pmtiles is downloaded unless PMTILES names one.
# The single-quoted $ below belong to jq.
# shellcheck disable=SC2016
set -euo pipefail
root=$(cd "$(dirname "$0")/.." && pwd)
id=${1:?usage: tools/region.sh <id> <outdir>}
outdir=$(realpath -m "${2:?usage: tools/region.sh <id> <outdir>}")
defs=$(realpath "${LONGCUT_REGIONS:-$root/packer/regions.json}")
[[ $id =~ ^[a-z0-9_-]{1,64}$ ]] || { echo "not a region id" >&2; exit 1; }
def=$(jq -ce --arg id "$id" '.[$id] // empty' "$defs") || { echo "no region \"$id\" in $defs" >&2; exit 1; }
box=$(jq -r '.bbox | map(tostring) | join(",")' <<<"$def")
[[ $box =~ ^-?[0-9.]+(,-?[0-9.]+){3}$ ]] || { echo "not a bbox: $box" >&2; exit 1; }
IFS=, read -r south west north east <<<"$box"

work=$(mktemp -d); trap 'rm -rf "$work"' EXIT
step() { echo "== ${SECONDS}s: $*"; }
py() { python3 -I "$root/tools/region.py" "$@"; }
# 1 if the server has no such file (a tile of open sea), 2 on any other failure.
fetch() {
  local code
  code=$(curl -sSL --retry 6 --retry-delay 20 --retry-all-errors --connect-timeout 30 -A Longcut -o "$2" -w '%{http_code}' "$1") || return 2
  case $code in
    200) ;;
    404) rm -f "$2"; return 1 ;;
    *) echo "$1: HTTP $code" >&2; return 2 ;;
  esac
}
need() { fetch "$1" "$2" || { echo "cannot get $1" >&2; exit 1; }; }

step "programs"
bin=${LONGCUT_BIN:-}
if [ -z "$bin" ]; then
  (cd "$root" && cargo build --release --locked -p longcut-packer)
  bin=$(cd "$root" && realpath "${CARGO_TARGET_DIR:-target}/release")
fi
pmtiles=${PMTILES:-}
if [ -z "$pmtiles" ]; then
  case $(uname -m) in
    x86_64) arch=x86_64 sum=3ed7dbf4ec2e6dfe5e25b6f70d1ffc932729f93c86db353bf514dd71010a312f ;;
    aarch64) arch=arm64 sum=f8bd47e7ea866863489cad588fbaf2f31f42e5821f7a03f009b3769f05801cb1 ;;
    *) echo "no pmtiles for $(uname -m), set PMTILES" >&2; exit 1 ;;
  esac
  need "https://github.com/protomaps/go-pmtiles/releases/download/v1.31.2/go-pmtiles_1.31.2_Linux_$arch.tar.gz" "$work/pm.tgz"
  echo "$sum  $work/pm.tgz" | sha256sum -c --quiet
  tar xzf "$work/pm.tgz" -C "$work" pmtiles
  pmtiles=$work/pmtiles
fi

step "OpenStreetMap"
data=$work/data
mkdir -p "$data"/{osm,dem,wc,chm} "$work/out"
need https://download.geofabrik.de/index-v1.json "$work/index.json"
py extracts "$box" "$work/index.json" >"$work/extracts"
around=$(py grow "$box" 11)
names=()
while read -r url; do
  name=osm-${#names[@]}
  echo "$url"
  need "$url" "$work/full.osm.pbf"
  # The crop holds the surroundings too: the coast and what is in sight reach 10 km beyond the region.
  osmium extract -s smart -b "$around" --output-header='osmosis_replication_timestamp!' -o "$data/osm/$name.osm.pbf" "$work/full.osm.pbf"
  rm "$work/full.osm.pbf"
  names+=("$name")
done <"$work/extracts"
osm_date=$(for f in "$data"/osm/*.osm.pbf; do osmium fileinfo -g header.option.osmosis_replication_timestamp "$f"; done | sort | head -1)
osm_date=${osm_date:0:10}

requested=
if ! jq -e '.name' <<<"$def" >/dev/null; then
  requested=1
  for f in "$data"/osm/*.osm.pbf; do
    osmium tags-filter --overwrite -o "$work/places.osm.pbf" "$f" n/place=city,town,village
    osmium export -f geojsonseq "$work/places.osm.pbf" >>"$work/places.geojsonseq"
  done
  # shellcheck disable=SC2086
  named=$(py name "$box" "$work/places.geojsonseq" "$work/index.json" ${LONGCUT_TAKEN:-})
  id=$(jq -r .id <<<"$named")
  def=$(jq -c --argjson named "$named" '. + ($named | del(.id))' <<<"$def")
  echo "requested region: $id"
fi

# The definitions everything below reads: this region alone, with the extracts made above.
export LONGCUT_REGIONS=$work/regions.json
set_def() { def=$(jq -c "$@" <<<"$def"); jq -n --arg id "$id" --argjson def "$def" '{($id): $def}' >"$LONGCUT_REGIONS"; }
set_def '.osm = $ARGS.positional' --args "${names[@]}"
country=$(jq -r .country <<<"$def")

step "elevation, land cover, canopy"
export GDAL_HTTP_MAX_RETRY=3 GDAL_HTTP_RETRY_DELAY=5 GDAL_DISABLE_READDIR_ON_OPEN=EMPTY_DIR
py tiles "$box" >"$work/tiles"
while read -r kind name url window; do
  if [ "$kind" != chm ]; then
    fetch "$url" "$data/$kind/$name.tif" || [ $? = 1 ]
    continue
  fi
  code=$(curl -sSI --retry 6 --retry-all-errors -o /dev/null -w '%{http_code}' "$url")
  [ "$code" != 404 ] || continue
  [ "$code" = 200 ] || { echo "$url: HTTP $code" >&2; exit 1; }
  # Only the region's window of a file of up to 300 MB; the georeferencing comes along.
  # shellcheck disable=SC2086
  gdal_translate -q -srcwin $window -co TILED=YES -co BLOCKXSIZE=512 -co BLOCKYSIZE=512 -co COMPRESS=DEFLATE \
    "/vsicurl/$url" "$data/chm/$name.tif" </dev/null
done <"$work/tiles"

step "relief sources"
need https://download.mapterhorn.com/attribution.json "$work/attribution.json"
"$pmtiles" extract https://download.mapterhorn.com/coverage.pmtiles "$work/coverage.pmtiles" --bbox="$west,$south,$east,$north" --maxzoom=10 --quiet
ogr2ogr -f CSV "$work/sources.csv" "$work/coverage.pmtiles" -oo ZOOM_LEVEL=10 -select source -spat "$west" "$south" "$east" "$north" -spat_srs EPSG:4326
terrain=$(py terrain "$work/sources.csv" "$work/attribution.json")
set_def '.terrain = ($t / "\n")' --arg t "$terrain"

step "graph"
"$bin/longcut-packer" graph --region "$id" --data "$data" --out "$work/out" | tee "$work/stats"
if [ -n "$requested" ]; then
  nodes=$(sed -n '2s/.* \([0-9]*\) nodes.*/\1/p' "$work/stats")
  [ "${nodes:-0}" -ge 200 ] || { echo "hardly any roads here" >&2; exit 3; }
fi

step "places and addresses"
release=$(py overture)
echo "Overture $release"
lists=()
# $1 = places|addresses, $2 = file; a region without any is not a failure.
overture() {
  if python3 -I "$root/tools/$1.py" "$id" "$2" "$release" >"$work/$1.log" 2>&1; then
    lists+=("$2")
  elif ! grep -q "^no $1 for " "$work/$1.log"; then
    cat "$work/$1.log" >&2
    exit 1
  fi
  cat "$work/$1.log"
}
overture places "$work/$id.places.tsv"
sources=$(jq -Rnc '[inputs | capture("^source: (?<d>.+) (?<l>[^ ]+) \\([0-9]+\\)$") | [.d, .l]]' "$work/places.log")
set_def '.places = $s' --argjson s "$sources"
# House numbers for Spain only: the spelling rule in addresses.py is the Spanish register's.
addresses=false
if [ "$country" = ES ]; then
  overture addresses "$work/$id.tsv"
  if [ -f "$work/$id.tsv" ]; then
    addresses=true
    # NOTICE names this one source; another one needs its own words in release.rs first.
    if grep '^source: ' "$work/addresses.log" | grep -v '^source: open_addresses es/countrywide CC-BY-4.0 '; then
      echo "a source of house numbers without a credit" >&2
      exit 1
    fi
  fi
fi
set_def ".addresses = $addresses"

step "search"
"$bin/search" build "$box" "$work/out/search.bin" "$data"/osm/*.osm.pbf "${lists[@]}"

step "map and relief"
need https://build-metadata.protomaps.dev/builds.json "$work/builds.json"
build=$(jq -r '[.[].key | select(test("^[0-9]{8}\\.pmtiles$"))] | max' "$work/builds.json")
"$pmtiles" extract "https://build.protomaps.com/$build" "$work/out/map-$build" --bbox="$west,$south,$east,$north" --maxzoom=15 --quiet
"$pmtiles" extract https://download.mapterhorn.com/planet.pmtiles "$work/out/relief-$(date -u +%Y%m%d).pmtiles" --bbox="$west,$south,$east,$north" --maxzoom=12 --quiet

step "NOTICE and region.json"
OSM_DATE=$osm_date "$bin/release" region "$id" "$work/out"
cp "$LONGCUT_REGIONS" "$work/out/def.json"
mkdir -p "$outdir/$id"
rm -f "$outdir/$id"/{NOTICE,graph.bin,search.bin,region.json,def.json} "$outdir/$id"/{map,relief}-*.pmtiles
mv "$work/out"/{NOTICE,graph.bin,search.bin,region.json,def.json} "$work/out"/{map,relief}-*.pmtiles "$outdir/$id/"
step "done: $outdir/$id"
ls -l "$outdir/$id"
