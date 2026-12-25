# Stand der App (Branch `app`, 2026-12-25, angehalten für den Umzug)

Zuerst lesen: `BRIEF.md` samt Erweiterung, `DESIGN-LANGUAGE.md`, `research/android.md`. `docs/APP.md` gibt es noch nicht.

## Baustand
`assembleDebug` läuft durch, 45 Unit-Tests in 10 Klassen sind grün. Die zusammengeführte App wurde danach **noch nicht gestartet**. Alles unten unter „angesehen“ stammt aus den einzelnen Teilbranches vor dem Zusammenführen.

## Fertig und geprüft
- **Karte offline:** MapLibre mit lokalen PMTiles, Relief und eigenen Schriften. Im Emulator im Flugmodus angesehen: Dénia und Hamburg, hell und dunkel, Zoom 12 bis 17.
- **Fingerpost-Grundlage:** Farben, National Park, Schildform, Knöpfe, Schalter, Pfeile, Kartenstil (`ui/Theme.kt`, `ui/sign/`, `map/MapStyle.kt`). Musterseite und Karte hell und dunkel angesehen.
- **Native Bibliothek:** `tools/app-native.sh` baut arm64-v8a und x86_64. In der App auf dem Emulator lief sie noch nicht.
- **Sechs Bereiche**, jeder mit Tests und in der Galerie angesehen, nicht jeder Zustand in jeder Kombination: Willkommen und Regionen, Start und Suche, Routenwahl, Führung, Ankunft und Rückblick, Einstellungen mit Links und Widget.
- **Führungsdienst** mit eingespeisten Standorten und Beispielrouten: Benachrichtigung, Fortsetzen nach force-stop, Neuberechnung, Ankunft.

## Halb fertig
- **Zusammenführung:** Alle sechs Teilbranches sind in `app`. `ui/Root.kt` verbindet sie, ist aber nur übersetzt, nicht bedient. Gleich mit behoben: Absturz durch Endlosschleife in `MapState.run`, Fortsetzen der Führung beim Öffnen, Suchtext aus Links, Galerie im Querformat.
- **Gestaltung:** Die Bildschirme der sechs Bereiche haben noch den alten Aufbau und bekommen nur die neuen Farben und Schriften. Der Umbau auf Fingerpost fehlt. Die Schönheitsfarbe läuft jetzt überall über `beautyColor` in `Theme.kt`, das Ergebnis hat noch niemand angesehen.
- **Regionen laden:** `RegionLoader` kann fortsetzen, SHA-256 prüfen und atomar aktivieren (gegen einen lokalen Testserver geprüft). Er nutzt noch das alte Serverformat statt des Katalogs.
- **Beispielrouten:** `src/debug/.../core/Fake.kt` liefert Suche und Routen, bis `graph.bin` und `search.bin` da sind.

## Unteragenten
Keiner läuft mehr.

| Aufgabe | Stand | Was fehlte |
|---|---|---|
| sechs Bereiche (`app-welcome`, `app-home`, `app-route`, `app-guide`, `app-walk`, `app-settings`) | fertig, eingeführt | nichts, Arbeitskopien unter `.claude/worktrees/` sind sauber |
| Schnittstellen der Textdienste nachlesen | fertig, 17 KB | keine erfolgreiche Anfrage mit echtem Schlüssel getestet |
| Fotopaare für den ersten Start | gestoppt beim Sammeln | Kandidaten für Wald, Altstadt und Meer liegen da, Park war begonnen. Es fehlen die übrigen Motive, Auswahl, Lizenzprüfung, WebP, `photos.json`. `final/` ist leer |

## Bekannte Schwächen
- Nicht geprüft: Sprachausgabe, Vibration, Audiofokus, Doze, TalkBack, Tablet, Widget auf einem Startbildschirm, Startbild.
- Der Ton-Schalter der Benachrichtigung und `AppModel.settings` können sich gegenseitig überschreiben.
- Nach einer Neuberechnung enthält der gespeicherte Weg nur die neue Route.
- `Guide.start` tut ohne Standortrecht nichts, die App muss vorher fragen.
- Annahmen der Führung über `NavView` (`step`, `stepDistM`, `bearing`) mit dem echten Kern bestätigen.
- Kürzen beim Teilen schneidet 200 m Weglänge ab, nicht Luftlinie.
- Volle Stunden erscheinen als „1 Std. 0 Min.“; in `unit_m` und `unit_km` fehlen geschützte Leerzeichen.
- Die Quellenliste muss gegen das NOTICE der fertigen Regionspakete geprüft werden.

## Nächste Schritte
1. App starten und einmal ganz durchgehen: Start, Suche, Route, Führung, Ankunft, Rückblick, Einstellungen.
2. Umbenennen in Longcut, `io.github.norobb.longcut`, `liblongcut.so`, im Gleichschritt mit `jni/`.
3. Alles mit Server entfernen: `BuildConfig.SERVER`, `post` in `core/Core.kt`, „auf dem Server berechnen“, Link-Teilen. Danach Regionskatalog mit einer Konstante für die Adresse.
4. Alle Bildschirme auf Fingerpost umbauen, „What we do not do“ als Prüfliste. Symbol aus `brand/` übernehmen.
5. Auto als vierte Art. Erster Start mit Bildpaaren, Fragen und Übung. Textdienste mit eigenem Schlüssel. Zehn Sprachen samt Ansagen (heute en, de, es).
6. Echten Kern und echte Regionsdaten einsetzen, Führung mit simulierten Positionen prüfen, Speicherverbrauch der Karte messen.
7. Jeden Bildschirm hell, dunkel, mit 200 % Schrift und quer ansehen. Danach unabhängige Prüfung von Gestaltung und Code. `docs/APP.md` schreiben.

## Umgebung auf dem Laptop
Alles liegt unter `~/build/umweg-app/`, außerhalb des Repos:
- `repo/` Klon, `bin/` Hilfsskripte: `g` (Gradle mit JDK 21), `kt.sh` (nur übersetzen), `emu.sh` (Emulator ohne Fenster, Port 5580), `ad` (Bedienung), `shoot.sh` (Bildschirmfotos aus der Galerie).
- `maps/` Karten, `shots/` Bilder, `research/ki.md` Schnittstellen, `photos/` Bildkandidaten samt `work/fetch.py`.
- `agent-brief.md` ist veraltet: alte Gestaltung, drei Sprachen, alte Regel für Commit-Zeilen. Vor neuen Unteragenten anpassen.
- Der Emulator `umweg` steht im Flugmodus. Für Downloads ausschalten.
- `git stash` enthält noch die alte Fassung von `Root.kt`; sie ist eingearbeitet.
