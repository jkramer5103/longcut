# Regions in the release

The app loads regions from the GitHub release `regions`. The address is in the app in one place (`data/Regions.kt`):
`https://github.com/norobb/longcut/releases/download/regions/catalog.json`

## region.json

`id`, `name` (language → name), `country`, `bbox` (south, west, north, east), `osm_date`, `format` (version of `graph.bin`) and `files` with `name`, `size`, `sha256`. A region consists of `NOTICE`, `graph.bin`, `search.bin`, one `map-<date>.pmtiles` and one `relief-<date>.pmtiles`.

## catalog.json

`format` is 1. `regions` is sorted by `id`; each entry is the `region.json` with `size` (total) and with the file names in the release, `<id>-<name>`. The files sit next to `catalog.json`, the catalogue contains no addresses. A file must be smaller than 2 GB.

## Publishing

```
OSM_DATE=YYYY-MM-DD cargo run -p longcut-packer --bin release -- region <id> <regions>/<id>
cargo run -p longcut-packer --bin release -- catalog <output> <regions>/<id> …
cargo run -p longcut-packer --bin release -- check <output>/catalog.json <regions>
```

Then upload everything from `<output>` to the release. `check` recomputes all checksums and compares catalogue entries and `NOTICE`.

A `.longcut` file for import is a ZIP of the five files and `region.json`, without folders.
