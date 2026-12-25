# Stand (2026-12-25)

## Fertig
- `core/`: Format, Kosten, Sonnenstand, Suche mit Budget (gegen vollständige Suche getestet), Routen, Rundwege, Beschreibung. `engine.rs` wartet auf `nav.rs` und `search.rs`, dann in `lib.rs` eintragen.
- `jni/`, `server/` geschrieben, noch nicht gebaut (brauchen `engine`).
- Recherche in `docs/research/`.

## Läuft
- Server: Merkmale und Schönheitsmodell; Suche und Führungskern; Wegegraph mit Valhalla-Vergleich (je bauen, prüfen, nachbessern).
- Laptop: Android-App auf Branch `app` (Klon außerhalb von Syncthing).

## Danach
1. Engine, JNI, Server bauen; beide Regionen packen; Zeiten auf dem Handy messen.
2. Je 20 Routen pro Region auf der Karte ansehen, `LAMBDA_*` einstellen.
3. App und Kern zusammenführen, Führung mit GPS-Spuren testen, Extras, Reviews, Release.
4. Server-Stack `~/stacks/umweg` im Tailnet; öffentlich erst nach Zustimmung.

Rohdaten, Karten, Regionen und Builds liegen unter `~/build/umweg` (nicht im Repo).
