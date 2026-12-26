# Regions in the release

The app loads regions from the GitHub release `regions`. The address is in the app in one place (`data/Regions.kt`):
`https://github.com/norobb/longcut/releases/download/regions/catalog.json`

## region.json

`id`, `name` (language → name), `country`, `bbox` (south, west, north, east), `osm_date`, `format` (version of `graph.bin`) and `files` with `name`, `size`, `sha256`. A region consists of `NOTICE`, `graph.bin`, `search.bin`, one `map-<date>.pmtiles` and one `relief-<date>.pmtiles`.

## catalog.json

`format` is 1. `regions` is sorted by `id`; each entry is the `region.json` with `size` (total) and with the file names in the release, `<id>-<name>`. The files sit next to `catalog.json`, the catalogue contains no addresses. A file must be smaller than 2 GB.

## Publishing

`search.bin` of the Spanish regions (`denia`, `barcelona`) also holds the register's house numbers, named in their `NOTICE`:

```
tools/addresses.py <id> <id>.tsv        # pip install duckdb; prints datasets and licences
cargo run --release -p longcut-packer --bin search -- build <S,W,N,E> <regions>/<id>/search.bin <extract>.osm.pbf… <id>.tsv
```

`search.bin` of `denia`, `barcelona` and `hamburg` also holds places from Overture Maps. Their `NOTICE` names the sources and carries the licence texts and Foursquare's notice (`packer/licences/`); after a change of release or region, compare the sources the tool prints with `places()` in `packer/src/bin/release.rs`.

```
tools/places.py <id> <id>.places.tsv    # pip install duckdb; prints datasets and licences
```

Pass it to `search build` beside the other files.

Then, for every region:

```
OSM_DATE=YYYY-MM-DD cargo run -p longcut-packer --bin release -- region <id> <regions>/<id>
cargo run -p longcut-packer --bin release -- catalog <output> <regions>/<id> …
cargo run -p longcut-packer --bin release -- check <output>/catalog.json <regions>
```

Then upload everything from `<output>` to the release. `check` recomputes all checksums and compares catalogue entries and `NOTICE`.

A `.longcut` file for import is a ZIP of the five files and `region.json`, without folders.
