# Regionen im Release

Die App lädt Regionen aus dem GitHub-Release `regions`. Die Adresse steht einmal in der App (`data/Regions.kt`):
`https://github.com/norobb/longcut/releases/download/regions/catalog.json`

## region.json

`id`, `name` (Sprache → Name), `country`, `bbox` (Süd, West, Nord, Ost), `osm_date`, `format` (Fassung von `graph.bin`) und `files` mit `name`, `size`, `sha256`. Eine Region besteht aus `NOTICE`, `graph.bin`, `search.bin`, einer `map-<datum>.pmtiles` und einer `relief-<datum>.pmtiles`.

## catalog.json

`format` ist 1. `regions` ist nach `id` sortiert; jeder Eintrag ist die `region.json` mit `size` (Summe) und mit den Dateinamen im Release, `<id>-<name>`. Die Dateien liegen neben `catalog.json`, der Katalog enthält keine Adressen. Eine Datei muss kleiner als 2 GB sein.

## Veröffentlichen

```
OSM_DATE=JJJJ-MM-TT cargo run -p longcut-packer --bin release -- region <id> <regionen>/<id>
cargo run -p longcut-packer --bin release -- catalog <ausgabe> <regionen>/<id> …
cargo run -p longcut-packer --bin release -- check <ausgabe>/catalog.json <regionen>
```

Danach alles aus `<ausgabe>` in das Release laden. `check` rechnet alle Prüfsummen neu und vergleicht Katalogeinträge und `NOTICE`.

Eine `.longcut`-Datei zum Import ist ein ZIP der fünf Dateien und `region.json`, ohne Ordner.
