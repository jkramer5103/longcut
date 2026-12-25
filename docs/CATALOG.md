# Region release format

`region.json` is UTF-8 JSON with a stable field order. It records the region id, localized names, country, `[south, west, north, east]` bounds, OSM date, format version, and each required file's byte size and lowercase SHA-256 digest. A region contains `graph.bin`, `search.bin`, one `map-*.pmtiles`, and one `relief-*.pmtiles`; `NOTICE` carries the data source notices.

`catalog.json` lists regions in id order. Each file entry uses a globally unique release asset name prefixed by its region id, its size and SHA-256, and the region download URL. Files of 2 GB or more are rejected. `release check` recomputes the region file sizes and digests against `region.json`.
