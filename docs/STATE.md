# Stand

Zuerst lesen: `BRIEF.md`, `DESIGN-LANGUAGE.md`, `ARCHITECTURE.md`. Belege in `research/`.

## Entschieden
- Name **Longcut**, Paket `io.github.norobb.longcut`. Kein Server, keine Tracker, keine Konten.
- Modi: zu Fuß, normales Rad, E-Scooter, Auto. Der „Automodus“ ist als Auto-Navigation gedeutet.
- Ein einziges öffentliches Repo, `norobb/longcut`: Quellcode, Website (`web/`, per `.github/workflows/pages.yml` auf GitHub Pages), README und die Regionen als Release `regions`. Source-available unter MITNC-1.0.
- 13 Regionen, Format v2 (`GRAPH_FORMAT`), Katalog v1. Grenzen in `packer/regions.json`; nach einer Änderung den Packer neu bauen.
- Sprachen: en (Standard), de, es, ca, fr, it, pt, nl, pl, tr. Kein Muttersprachler hat die sieben letzten gelesen.
- KI-Dienste nur mit eigenem Schlüssel: zuerst OpenRouter, dann Gemini. TomTom-Schlüssel für Verkehr außerhalb der offenen Quellen.

## Neu in 1.1
- Einheiten (metrisch, Meilen mit Fuß oder Yards), Zuhause, Arbeit und Schule, Onlinesuche (Photon, CartoCiudad), KI-Wunsch mit Zwischenzielen, Selbst-Update, Satellitenbild, Fotos (Wikimedia Commons) und Bewertungen (Mangrove), Easter Eggs, E-Roller wird geschoben, wo Fahren verboten ist.
- Ab Werk an: Onlinesuche, Fotos und Bewertungen, Update-Suche. Alles andere im Netz ist ab Werk aus. README und Website sagen das so; bei Änderungen dort nachziehen.

## Routenwahl
- „Schönste“ sucht Umwege über schöne Orte. Im Auto höchstens 1,4 · t + 5 min, sonst 1,6 · t + 15 min, nie mehr als 45 min zusätzlich.
- Wege, die dicht neben sich selbst zurücklaufen, werden bestraft. Eine Route, die in allem schlechter ist, fällt weg.
- Nach dem Verlassen der Route darf „Schönste“ höchstens 1,3 · Restzeit + 3 min dauern, sonst kommt „Ausgewogen“.

## Veröffentlichen
- Signatur: `~/.config/longcut/signing.properties`, ohne die Datei entsteht eine unsignierte APK. Der Schlüssel liegt nur auf dem Laptop.
- Regionen: `CATALOG.md`. Website: `web/`, die Daten baut `tools/site-data.sh`; `graph.bin`, `search.bin`, `map.pmtiles` und `web/wasm/` sind eingecheckt, weil die Action nur `web/` hochlädt.
- README-Bilder: `docs/readme/make.py` (Kopf, Schilder, GeoJSON- und STL-Block), `tools/readme-shots.sh` (Bildschirmfotos; jedes vor dem Einchecken ansehen, ob eine Adresse darauf ist).

## Offen
- Erste signierte Ausgabe v1.1.0 (auf dem Laptop). Bis dahin gibt es keine APK.
- Beim Zusammenlegen: Verlauf nach `norobb/longcut` bringen und dort die Pages-Quelle von `main:/docs` auf „GitHub Actions“ stellen.

## Ungeprüft
- Android Auto in einem echten Wagen, Akku auf langer Strecke, TalkBack.
- KI und TomTom mit echtem Schlüssel.
- Routenzeit auf einem Handy.
- Verträglichkeit von Copernicus und WorldCover mit der ODbL hat kein Jurist geprüft. Quellen und Bedingungen stehen im `NOTICE` jeder Region.

## Vor der ersten Veröffentlichung der App (v1.1.0)
- Updater einmal echt durchspielen (1.1.0 → 1.1.1, falsche Prüfsumme, falsches Zertifikat, Ablehnen) und die verkleinerte Release-APK bedienen. Beides ist bisher nur gelesen und gebaut.
- Auf ARM-Linux fehlen der Release-APK ohne `-Pandroid.enableResourceOptimizations=false` Manifest und Ressourcen, obwohl der Build Erfolg meldet.
- Signieren mit dem Schlüssel vom Laptop, Tag `v1.1.0`, APK als Datei ans Release hängen. Die App sucht dort nach Updates.
