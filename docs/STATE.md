# Stand (2026-12-25, abends)

**Neu, geht dem Rest vor:** Umbenannt in Longcut, `server/` gelöscht, Schönheitsmodell trainiert (`ml/model.json`), `matches_python` grün, Browser-Kern in `wasm/`, neues Zeichen, „Schönste“ sucht Umwege über schöne Orte (`route.rs`, `detour`). λ jetzt scenic 0,08, balanced 0,4, freie Zeit 0,03; Budget 1,6 · t + 15 min, höchstens 45 min mehr. Im Bau: Format v2 mit Auto und Blitzern (`core-graph`), Suche mit Läden (`core-find`), App-Grundlage (`app-base`), Karte (`app-map`), Verkehr (`app-live`), Android Auto (`app-car`), Website (`web`), Bildpaare (`app-photos`).


Zuerst lesen: `BRIEF.md` (samt Erweiterung), `DESIGN-LANGUAGE.md`, `ARCHITECTURE.md`. Die Forschung in `research/` ist gegengeprüft.

## Entschieden
- Name **Longcut**, Paket `io.github.norobb.longcut`, Bibliothek `liblongcut.so`, Klasse `io.github.norobb.longcut.core.Native`. Im Code heißt noch vieles `umweg`.
- Kein Server. Alles rechnet auf dem Gerät, Regionspakete liegen als GitHub-Releases. `server/` wird gelöscht.
- Modi: zu Fuß, normales Rad, E-Scooter, Auto. Der „Automodus“ ist als Auto-Navigation gedeutet.
- Quellcode bleibt privat. Website, README und Releases brauchen vermutlich ein öffentliches Repo (`norobb/longcut`); im Schlussbericht nennen.
- Sprachen: en (Standard), de, es, ca, fr, it, pt, nl, pl, tr.
- λ: scenic 0,25, balanced 1,0, freie Zeit 0,1. Höchstens 60 000 Labels.

## Fertig
- Kern: Format v1, Kosten, Sonnenstand, Suche mit Zeitbudget (4000 Fälle gegen vollständige Suche), Routen, Rundwege, Beschreibung, Engine.
- JNI-Bau arm64 (884 KB, 16-KB-Seiten). Marke in `brand/`.
- App auf Branch `app`: Karte läuft offline im Emulator, die Oberfläche ist im Bau.

## Halb fertig (Agenten vor ihrem Ergebnis gestoppt, nichts davon unabhängig geprüft)
**Schönheit** (`packer/src/features.rs`, `packer/ml/`, `ml/`)
- 42 Merkmale. Großbritannien wird in 9 Kacheln gerechnet (`ml/work/gb2.sh`), Kacheln 1 und 2 sind fertig, 3 bis 9 fehlen. Das Skript überspringt fertige Kacheln.
- Ziel `ml/model.json`: flache Bäume, Regelgewichte, Mischung, Kurve; Prüfpunkte müssen in Rust und Python gleich sein.
- Blinde Fotobewertung gegen ScenicOrNot: ρ=0,92, durch geschichtete Stichprobe geschönt; ein einzelner Mensch gegen den Rest 0,75. Wanderrouten als Prüfung sind schwach (AUC etwa 0,56).
- N-332: Aussicht zu hoch bewertet, QUIET muss dämpfen. Commons-Suche: Raster mit 5 bis 7 km Radius, räumlich ausdünnen.

**Suche und Führung** (`core/src/search.rs`, `nav.rs`)
- 121 von 121 auf der Hamburger Liste, an der auch eingestellt wurde: keine unabhängige Zahl. Pro Region 20 frische Anfragen testen.
- Offen: „calle diana 3“ (ein Kernwort muss zum Straßennamen passen), Stichwort „bus station“, Gleichstand „eisdiele eimsbüttel“.
- Fehlalarme etwa einer je 87 bis 170 h bei 10 bis 15 m Rauschen. Café-Fälle ohne GPS-Tempo sind schwach.
- Tests mit beschädigten Dateien und clippy fehlen. Danach Suchindizes neu bauen.

**Graph** (`packer/src/graph.rs`, `access.rs`)
- Dénia packt in 39 s. Wege ab sac 3 sind entfernt.
- Fähren müssen eine Kante je Überfahrt sein, sonst zählt die Strafe von 600 s je 400 m. Alster-Rundfahrten ausschließen, Lühe–Schulau fürs Rad prüfen.
- Scooter-Netz in Dénia ist zerstückelt (Rechtslage). Rang der Sehenswürdigkeiten prüfen.
- Valhalla rechnet ohne Höhen, Zeiten sind daher nicht direkt vergleichbar. 200 Paare je Region stehen aus.

## Teststand
- Alles grün bis auf `features::tests::matches_python`: Es braucht `ml/model.json` und `ml/points.json`, die erst das Training erzeugt. Nicht abschalten.
- Behoben: „nur Direct“ suchte in einem engeren Ausschnitt als die Auswahl und lieferte teils eine andere Route. Gegenbeispiel in `core/tests/routing.proptest-regressions`. Die Zeiten für „nur Direct“ nach dieser Änderung neu messen.

## Bekanntes Problem
Vorläufiger Graph Hamburg, je 12 Routen, auf dem Server: 10 km zu Fuß Median 112 ms (höchstens 142), Rad 189 ms (höchstens 300). „Scenic“ ist aber nur 1 % länger und 1,5 bis 2,6 Punkte schöner als direkt. Schönheit und λ erst mit dem echten Modell einstellen.

## Offen, in dieser Reihenfolge
1. Halb fertige Teile abschließen, jeweils unabhängig prüfen.
2. Format v2 mit Auto: `access` u16, `flags` u32, `speed` u8, Kante 48 B, Klasse Motorway=17, eigener Abschnitt für Abbiegeverbote, kantenbasierte Suche mit Abbiegekosten. Kein Live-Verkehr, das offen sagen.
3. Umbenennen in Longcut (core, jni, tools, docs), `server/` entfernen.
4. λ einstellen, je Region mindestens 20 Routen auf der Karte ansehen.
5. App: Fingerpost, Sprachen, Auto, Einführung mit Fotopaaren und Übung, KI-Anbieter (Gemini, OpenAI, Anthropic, kompatible) mit eigenem Schlüssel im Keystore, Regionskatalog, neues Symbol.
6. Weitere Regionen, Releases, Website (Kern als WASM, `memmap2` dort ausschließen), README, `RISKS.md`, `DESIGN.md`, `ENGINEERING_JOURNAL.md`.
7. GPS-Spuren, Emulator (hell, dunkel, 200 %, quer), Handy: Zeit unter 2 s für 10 km, Akku, offline.
8. Unabhängige Prüfungen (Richtigkeit, Sicherheit, Design), dann ein Agent als normaler Nutzer für App und Website.
9. Klären: Verträglichkeit von Copernicus und WorldCover mit ODbL für öffentliche Pakete. Bis dahin Höhen nie mit OSM `ele`/`incline` mischen.

## Umgebung
- Rohdaten, Karten und Builds liegen unter `~/build/umweg`, nie im Projektordner. Gearbeitet wird in einem Klon außerhalb von Syncthing.
- `.cargo/config.toml` ist nicht eingecheckt und braucht auf jedem Rechner ein eigenes `target-dir`.
- `python3 -I` für Skripte, die fremde Daten lesen. Commits ohne Hinweis auf Assistenten.
