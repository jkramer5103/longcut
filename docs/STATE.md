# Stand

Zuerst lesen: `BRIEF.md`, `DESIGN-LANGUAGE.md`, `ARCHITECTURE.md`. Belege in `research/`.

## Entschieden
- Name **Longcut**, Paket `io.github.norobb.longcut`. Kein Server, keine Tracker, keine Konten.
- Modi: zu Fuß, normales Rad, E-Scooter, Auto. Der „Automodus“ ist als Auto-Navigation gedeutet.
- Quellcode privat (`norobb/umweg`). Öffentlich ist `norobb/longcut` mit Website, README, App und Regionen.
- 13 Regionen, Format v2 (`GRAPH_FORMAT`), Katalog v1. Grenzen in `packer/regions.json`; nach einer Änderung den Packer neu bauen.
- Sprachen: en (Standard), de, es, ca, fr, it, pt, nl, pl, tr. Kein Muttersprachler hat die sieben letzten gelesen.
- KI-Dienste nur mit eigenem Schlüssel: zuerst OpenRouter, dann Gemini. TomTom-Schlüssel für Verkehr außerhalb der offenen Quellen.

## Routenwahl
- „Schönste“ sucht Umwege über schöne Orte. Im Auto höchstens 1,4 · t + 5 min, sonst 1,6 · t + 15 min, nie mehr als 45 min zusätzlich.
- Wege, die dicht neben sich selbst zurücklaufen, werden bestraft. Eine Route, die in allem schlechter ist, fällt weg.
- Nach dem Verlassen der Route darf „Schönste“ höchstens 1,3 · Restzeit + 3 min dauern, sonst kommt „Ausgewogen“.

## Veröffentlichen
- Signatur: `~/.config/longcut/signing.properties`, ohne die Datei entsteht eine unsignierte APK.
- Regionen: `CATALOG.md`. Website: `web/`, die Daten baut `tools/site-data.sh`.

## Ungeprüft
- Android Auto in einem echten Wagen, Akku auf langer Strecke, TalkBack.
- KI und TomTom mit echtem Schlüssel.
- Verträglichkeit von Copernicus und WorldCover mit der ODbL hat kein Jurist geprüft. Quellen und Bedingungen stehen im `NOTICE` jeder Region.
