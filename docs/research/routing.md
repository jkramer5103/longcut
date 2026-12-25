# Routing und Führung

Abruf aller Quellen und Messungen: **2026-12-25**.
Markierung: **[Q]** = in der Quelle gelesen, **[S]** = nur Abstract oder Sekundärquelle, **[M]** = selbst gemessen (Oracle-Server, aarch64), **[A]** = eigene Ableitung, **[?]** = nicht belegt.

## 0. Was daraus folgt

1. **Eigener Rust-Kern bleibt richtig.** Keine geprüfte Engine dokumentiert ein hartes Zeitbudget mit freiem Schönheitswert je Kante als Optimierungsziel. Am nächsten kommt Valhalla `linear_cost_factors` (nur Kostenfaktor, je Anfrage). [A]
2. **Verfahren in `core/src/solve.rs` (Lagrange, dann Label-Suche mit Schranken) entspricht dem Stand der Literatur** (Familie WC-A*). Erst messen, dann bei Bedarf die drei Beschleuniger aus Abschnitt 2.2. [A]
3. **Rundweg:** Partial Shortest Paths (PSP2/PSP3) statt Orienteering; 98 % Erfolgsquote, unter 0,2 s für 10 km (Abschnitt 2.4).
4. **Führung:** eigener kleiner Kern; Ferrostar als Vorlage lesen, nicht einbinden (Abschnitt 3).
5. **Referenz:** `ghcr.io/valhalla/valhalla:3.9.3` für arm64, liegt lokal schon als `latest`; Aufruf geprüft (Abschnitt 5).
6. **Name „Umweg“ ist in der Navigation belegt** (Play Store und iOS), und `umweg.app` gehört jemand anderem (Abschnitt 6). Für private Nutzung unkritisch, vor einer Veröffentlichung klären. [A]

## 1. Fertige Engines

| | Version | Lizenz | Android offline | Eigener Wert je Kante |
|---|---|---|---|---|
| Valhalla | 3.9.3 (2026-11-17) | MIT | über valhalla-mobile | ja, je Anfrage per Linienzug |
| valhalla-mobile | 0.6.6 (2026-11-16) | MIT | ja, minSdk 24 | s. u. |
| GraphHopper | 11.1 (2026-09-29) | Apache-2.0 | „no longer officially supported“ | ja, mit Java-Code (Encoded Value) |
| BRouter | 1.7.11 (2026-12-18) | MIT | ja, eigene App + AIDL-Dienst | ja, als Pseudo-Tag beim Kartenbau |
| OSRM | 26.11.0 (2026-11-01) | BSD-2 | nicht belegt [?] | über Lua-Profil beim Vorverarbeiten |

Versionen/Lizenzen: GitHub-API `repos/<repo>` und `/releases` von valhalla/valhalla, Rallista/valhalla-mobile, graphhopper/graphhopper, abrensch/brouter, Project-OSRM/osrm-backend; Maven: https://repo1.maven.org/maven2/io/github/rallista/valhalla-mobile/maven-metadata.xml [Q]

### Valhalla
- **`linear_cost_factors`**: Liste von Linienzügen (GeoJSON oder Polyline mit 6 Stellen) mit `factor`; über 1 meiden, unter 1 bevorzugen. (https://github.com/valhalla/valhalla/blob/3.9.3/docs/docs/api/route/api-reference.md) [Q]
- **Falle:** Bevorzugen ist ab Werk aus. `service_limits.min_linear_cost_factor` steht auf 1; Warnung im Skript: Werte nahe 0 machen die A*-Heuristik unbrauchbar. Höchstens 50 000 Kanten je Anfrage. (https://github.com/valhalla/valhalla/blob/3.9.3/scripts/valhalla_build_config) [Q]
- Nachgestellt mit Liechtenstein: Faktor 0,3 auf eine Umwegstrecke ändert die Route bei Standardkonfiguration nicht, mit Grenzwert 0,1 schon. Faktor 5 wirkt immer. [M]
- Folge: Hamburg oder Dénia komplett je Anfrage zu übergeben wäre ein Missbrauch der Schnittstelle (Kartenabgleich jeder Linie, Kantengrenze). Auch damit gäbe es kein Zeitbudget. [A]
- **Traffic-Kacheln als Trick gehen nicht:** Fußgängerkosten rechnen mit fester Gehgeschwindigkeit, Tempo aus der Kachel nur bei Fähren; Radkosten nehmen fürs Stressmaß ausdrücklich nicht den Verkehrswert. (https://github.com/valhalla/valhalla/blob/3.9.3/src/sif/pedestriancost.cc `EdgeCost`, `bicyclecost.cc` Z. 707) [Q]
- Übrige Hebel: `exclude_locations`, `use_hills`, `walkway_factor`, `use_tracks`, `shortest` (API-Doku wie oben). [Q]
- **Größe valhalla-mobile:** AAR 133 MB, weil Debug-Symbole enthalten sind; arm64-Bibliothek 133 MB, nach `strip` 7,6 MB, gzip 2,5 MB. (https://repo1.maven.org/maven2/io/github/rallista/valhalla-mobile/0.6.6/) [M]
- valhalla-mobile bietet `route`, `trace_route`, `trace_attributes`, `height`, `sources_to_targets`; nicht `locate`, `isochrone`. Baut auf Valhalla 3.9.2. (https://github.com/Rallista/valhalla-mobile README) [Q]

### GraphHopper
- Custom Models ändern `speed`, `priority`, `distance_influence` je Kante aus Encoded Values: `weight = distance/(speed·priority) + distance·distance_influence + turn_penalty`. Laut Doku weiterhin Beta. (https://github.com/graphhopper/graphhopper/blob/11.1/docs/core/custom-models.md) [Q]
- Android-Demo nach 1.0 entfernt; „should still work“, aber nicht unterstützt. (README 11.1, CHANGELOG 2.0) [Q]
- Hat `algorithm=round_trip`. (https://github.com/graphhopper/graphhopper/blob/11.1/docs/web/api-doc.md) [Q]

### BRouter
- Profile sind Textdateien mit Kostenregeln über Way-Tags. (https://github.com/abrensch/brouter/blob/v1.7.11/docs/developers/profile_developers_guide.md) [Q]
- **Vorbild für unsere Merkmale:** fertige Klassen 1–6 für Lärm, Fluss, Wald, Stadt, Verkehr aus OSM per SQL (Weg um 32 m gepuffert, Anteil im Wald / nahe Lärmquelle). Bekannte Schwäche: Mittelwert über den *ganzen* OSM-Weg; wir rechnen je Kante. (https://github.com/abrensch/brouter/blob/v1.7.11/docs/developers/environmental_considerations_and_pseudo_tags.md) [Q]
- Suche in zwei Durchgängen: schnelle Schätzung (`c=1.5`), dann Dijkstra mit Kostenobergrenze. Beim Neuberechnen wird das alte Ergebnis als Obergrenze genutzt. (…/docs/developers/algorithm.md) [Q] Der zweite Punkt lohnt sich auch für uns. [A]
- Daten: 5°×5°-Kacheln; `E5_N50` 183 MB, `E10_N50` 126 MB, `E0_N35` 17 MB. (https://brouter.de/brouter/segments4/) [M]

## 2. Literatur und Algorithmen

### 2.1 Quercia, Schifanella, Aiello 2014, „The Shortest Path to Happiness“ (https://arxiv.org/abs/1407.1031) [Q]
- Verfahren: M kürzeste Wege nach Eppstein (M bis 10^6), davon der mit bestem mittlerem Rang; Abbruch nach dem Marginal Value Theorem.
- Ergebnis London, 190 Wege: „schöne“ Wege 30 % schöner, im Mittel 12 % länger (rund 7,5 min). Bei 1 km Luftlinie rund 40 % länger, dann stark fallend.
- **Für uns:** Budget auf kurzen Strecken *relativ* großzügiger, sonst gibt es dort keine schönen Alternativen. Etwa fester Sockel in Minuten plus Prozentsatz. Das Aufzählen von k Wegen nicht übernehmen; die Suche mit Budget löst dasselbe direkt. [A]
- Der *Mittelwert* der Schönheit ist als Ziel nicht additiv. Additiv und nichtnegativ ist `Zeit × (1 − Schönheit)`. [A]

### 2.2 Kürzester Weg mit einer Ressource (WCSPP), exakt
Quelle, soweit nicht anders genannt: Ahmadi, Tack, Harabor, Kilby, Jalili 2024, Networks, https://arxiv.org/abs/2207.14744 [Q]

Mittlere / maximale Laufzeit in Sekunden, 160 Instanzen je Karte, AMD EPYC 7543, C++ (BiPulse Java), Tabelle 2:

| Karte (Knoten) | WC-A* | WC-EBBA*par (2 Threads) | BiPulse |
|---|---|---|---|
| NY (264 k) | 0,06 / 0,15 | 0,06 / 0,15 | 0,85 / 2,35 |
| BAY (321 k) | 0,10 / 0,40 | 0,11 / 0,49 | 1,08 / 4,05 |
| COL (436 k) | 0,22 / 1,77 | 0,22 / 1,25 | 2,85 / 27,5 |
| FLA (1,07 M) | 1,45 / 15,3 | 1,15 / 4,57 | 35,3 / 396 |

Ältere Verfahren auf NY (andere, langsamere Maschine, Tabelle im Anhang SM. 5): Pulse 539 / Abbruch bei 3600, CSP 2,07 / 22,4, RC-BDA* 2,88 / 86,8, WC-A* 0,09 / 0,30.

- **Pulse** (Lozano & Medaglia 2013, https://doi.org/10.1016/j.cor.2012.07.008): Tiefensuche mit Schnitten nach Unzulässigkeit, Schranke und Dominanz. Bricht auf großen Graphen ein. Nicht nehmen. [S]
- **RC-BDA*** (Thomas, Calogiuri, Hewitt 2019): zwei A*-Suchen, die sich beim halben Budget treffen. Überholt. [S]
- **RC-EBBA*** für mehrere Ressourcen: NY mit zwei Ressourcen im Mittel 1,82 s, max. 29,8 s; mit dreien 7,3 / 140 s. (https://arxiv.org/abs/2412.13888) [Q] **Jede weitere harte Grenze kostet viel: bei genau einer (Zeit) bleiben**, alles andere in die Kosten oder als Sperre. [A]
- Achtung bei der Übertragung: Dort sind Weg und Zeit stark korreliert. Mit Zufallsgewichten braucht WC-A* auf NY etwa das Dreifache (0,46 statt 0,16 min für alle Instanzen, Tabellen 3/4). Handy-Zahlen gibt es nicht [?].

**WC-A* in Kurzform (umsetzbar):**
1. Rückwärtssuche vom Ziel nach Zeit → `h_t`; Knoten mit `t_vor + h_t > Budget` entfallen. Dabei die Kosten desselben Wegs als `ub_c` mitführen.
2. Rückwärtssuche nach Kosten nur auf dem Rest → `h_c`, dazu die Zeit desselben Wegs als `ub_t`.
3. Vorwärts Labels `(c, t)` nach `f = c + h_c` ordnen. Verwerfen bei `t + h_t > Budget`, `f ≥ beste Lösung` oder `t ≥ t_min[Knoten]`.
4. Bei jedem Label das Ende probieren: Passt `t + ub_t` ins Budget, ist `c + h_c` eine gültige Lösung und das Label ist fertig. Passt es nicht, liefert der Weg nach Zeit die Lösung `c + ub_c`.

**Drei Beschleuniger, die `solve.rs` noch nicht hat** (nur einbauen, wenn die Messung über 2 s liegt): [A]
- *Dominanz in O(1):* Werden Labels je Knoten in nicht fallendem `c` entnommen, genügt eine Zahl `t_min[Knoten]` statt der Pareto-Liste. Das gilt nur bei Ordnung nach konsistentem `c + h(Knoten)`. Die heutige Ordnung nach dem Maximum zweier Schranken erfüllt das nicht unbedingt; erst beweisen oder auf eine Schranke umstellen.
- *Frühe Lösung* wie Schritt 4: senkt die Obergrenze früher.
- *Bucket-Queue ohne Tie-Breaking:* laut Tabellen 3/4 auf NY 0,16 gegen 0,21 min, bei Zufallsgewichten 0,46 gegen 1,03 min. Braucht ganzzahlige Kosten.

Die Lagrange-Stufe liefert schon vorher einen gültigen Weg und eine Schranke; bei Label-Grenze ist die gemeldete Lücke ehrlich. Beibehalten. [A]

### 2.3 Arc Orienteering (Schönheit *maximieren* unter Budget)
- Lu & Shahabi 2015 (https://doi.org/10.1145/2820783.2820835): NP-schwer; Ellipsen-Beschnitt plus räumlicher Index, laut Abstract über 95 % Genauigkeit in 300 ms bei über 100 000 Knoten. [S]
- Souffriau et al. 2011 (https://doi.org/10.1016/j.omega.2010.05.001, GRASP) und Verbeeck et al. 2014 (https://doi.org/10.1016/j.tre.2014.05.006, iterierte lokale Suche) für Radrouten in Ostflandern. [S]
- **Für A→B nicht nehmen:** Wer Punkte sammelt, belohnt Schleifen und Zickzack und braucht ein Verbot der Doppelzählung. „Unlust minimieren“ mit nichtnegativen Kosten liefert von selbst einfache Wege. [A]
- **Übernehmen:** Ellipse als Vorfilter: nur Knoten mit `Luftlinie(s,v) + Luftlinie(v,t) ≤ Budget × Höchsttempo`. Begrenzt den geladenen Teilgraphen beweisbar korrekt. [A]

### 2.4 Rundwege: Gemsa, Pajor, Wagner, Zündorf 2013
Artikel: https://doi.org/10.1007/978-3-642-38527-8_25. Gelesen wurde Kapitel 7 der Dissertation Pajor: https://publikationen.bibliothek.kit.edu/1000042955/3196166 [Q]

Karlsruhe, 104 759 Knoten, 1000 Anfragen, 10 km ± 10 %, ein Kern Xeon E5-2670 (Tabelle 7.2):

| Verfahren | Badness | doppelt begangen | Abbiegungen | Erfolg | Zeit |
|---|---|---|---|---|---|
| Greedy Faces, geglättet (cs) | 43,0 % | 6,9 % | 29 | 93 % | 296 ms |
| PSP2 | 27,3 % | 52,5 % | 16 | 98 % | 179 ms |
| PSP3 | 31,0 % | 23,6 % | 20 | 98 % | 155 ms |
| PSP3-Bi | 33,4 % | 13,9 % | 21 | 98 % | 446 ms |

- **PSP2:** Dijkstra ab Start mit `w = badness · Länge`; Ring = Knoten mit Länge `L/3 ± ε`. Für jedes `u` im Ring (aufsteigend nach `w`) Dijkstra ab `u` bis `L/3 ± ε`; Schnitt mit dem Startring ergibt `v`; Weg s→u→v→s. Abbruch, sobald `2·w(s,u)/((1+ε)L)` schlechter ist als der beste Fund (spart Faktor 20: 3579 → 179 ms). Kanten von s→u beim zweiten Dijkstra sperren.
- **PSP3:** Viertelringe, Mittelpunkt `m` „hinter“ u und v, dadurch runder und weniger doppelt.
- **Drei Vorschläge kostenlos:** nur Funde zählen, die sich in u *und* v unterscheiden.
- ε = 0,1 ist laut Autoren ein guter Kompromiss; unter 0,07 sinkt die Erfolgsquote.
- **Für uns:** PSP2/PSP3 mit *Zeit* statt Länge; doppelt begangene Kanten statt eines Verbots mit Aufschlag belegen (Sackgasse am Start). Auf dem Handy die Zahl der `u` begrenzen und per rayon verteilen. [A]

### 2.5 Alternativen über einen Zwischenpunkt: Abraham, Delling, Goldberg, Werneck 2010
https://microsoft.com/en-us/research/wp-content/uploads/2010/01/alternativeSea2010.pdf [Q]
- Zulässig heißt: höchstens 80 % geteilt (γ), Umweg höchstens 25 % länger (ε), lokal optimal auf 25 % (α). Mit diesen Werten fand das genaue Verfahren in 94,5 % der Fälle eine Alternative.
- **Algorithmus (X-BDV):** Bäume ab s und rückwärts ab t; für jeden Knoten v Länge, geteilten Anteil und Plateau (gemeinsames Stück beider Bäume) in linearer Zeit bestimmen; nach Güte sortieren; ersten Treffer nehmen.
- **T-Test** gegen Zickzack: Stück um v im Abstand T auf beiden Seiten muss selbst kürzester Weg sein. Eine einzige Suche.
- **Für uns:** Die drei Karten entstehen aus drei Budgets, nicht aus Via-Knoten. Nützlich bleiben zwei Regeln: Karte weglassen, wenn sie über 80 % mit einer anderen teilt, und T-Test als Prüfung auf unsinnige Abstecher (auf unseren Kosten, nicht auf der Länge). [A]

## 3. Ferrostar oder eigener Führungskern

**Stand:** 0.61.0 (2026-12-08), BSD-3-Clause, Rust ab 1.88, `uniffi` 0.31.1; monatlich mehrere 0.x-Versionen. (https://github.com/stadiamaps/ferrostar/releases, `common/Cargo.toml`) [Q]

- **API:** `NavigationController` mit `NavState`; Eingabe Ortung, Ausgabe `TripState`. Einstellbar: Schrittwechsel, Abweichung, Zwischenziele, Kursfilter. [Q]
- **Eigener Rust-Kern geht:** `CustomRouteProvider` (Kotlin, eine Methode `getRoutes`) oder `Route` direkt bauen; Hilfen `createRouteFromOsrm…` erwarten OSRM-JSON. (https://github.com/stadiamaps/ferrostar/blob/0.61.0/guide/src/route-providers.md) [Q]
- **Fußgänger:** Abweichung ist ein fester Schwellwert; Vorgaben je Fortbewegungsart sind im Code ein offenes TODO; die Doku rät, die Erkennung zu Fuß eventuell abzuschalten. (`deviation_detection.rs`, `configuring-the-navigation-controller.md`) [Q]
- **Hintergrund:** Vordergrunddienst Typ `location`, ab Android 16 optional Live Update. (`android-foreground-service.md`) [Q]
- **Prozess-Tod:** Schnappschuss in SharedPreferences (`canResume`, `resumeNavigation`). Der Dienst ist `START_NOT_STICKY`, startet also nicht von selbst neu; die App muss das Fortsetzen anstoßen. (`FerrostarForegroundService.kt`, `navigation_session/caching/`) [Q]
- **Abhängigkeiten Android `core`:** OkHttp 5.3.2, JNA 5.18.1, appcompat, kotlinx-datetime/-serialization, minSdk 25. AAR 4,0 MB, `libferrostar.so` arm64 2,8 MB (gzip 0,8 MB). (https://repo1.maven.org/maven2/com/stadiamaps/ferrostar/core/0.61.0/) [M]
- Umfang Rust-Kern: 11 890 Zeilen inklusive Tests und OSRM/Valhalla-Adaptern. [M]

**Urteil [A]:** Nicht einbinden. Der Vertrag App ↔ Kern (JSON, `nav_start`/`nav_fix`) steht; Ferrostar brächte eine zweite native Bibliothek, JNA, OkHttp in einer Offline-App und ein zweites Routenmodell. Nötig sind Einrasten, Fortschritt, Ansage-Zeitpunkte, Abweichung mit Hysterese, Zustand speichern; grob einige hundert Zeilen (Schätzung). Dienst, Sprache und Neustart müssten wir in beiden Fällen selbst gestalten.

**Aus Ferrostar übernehmen:**
- Ortungen mit schlechter Genauigkeit nie als Abweichung werten.
- Vor „abgewichen“ alle *späteren* Schritte prüfen (Abkürzung ist keine Abweichung).
- Schrittwechsel erst nach Hinein *und* Hinaus aus dem Abbiegebereich; für das Ziel eigene Regel, weil man dort stehen bleibt.
- „Abgewichen“ und „neu berechnen“ trennen.
- Zustand beim Schrittwechsel sofort speichern, sonst in Abständen; Schnappschuss mit Höchstalter.
- Aufzeichnen und Abspielen von GPS-Spuren als Testform.

## 4. Rust-Crates
Quelle: crates.io-API `https://crates.io/api/v1/crates/<name>` [Q]; Eignung [A].

| Crate | Version (Datum) | Lizenz | Eignung |
|---|---|---|---|
| osmpbf | 0.3.8 (2025-10-24) | MIT/Apache-2.0 | gut für den Packer, parallel; bringt altes `memmap2` 0.5 mit (harmlos) |
| memmap2 | 0.9.12 (2026-10-21) | MIT/Apache-2.0 | gut für `graph.bin` |
| fst | 0.4.7 (2021-06-06) | Unlicense/MIT | läuft, aber lange keine Version; siehe unten |
| jni | 0.22.5 (2026-12-15) | MIT/Apache-2.0 | gut; Projekt nutzt noch 0.21 |
| uniffi | 0.33.0 (2026-11-25) | **MPL-2.0** | unnötig bei drei Funktionen mit JSON |
| axum | 0.8.9 (2026-04-14) | MIT | gut für den Server |
| tiff | 0.11.3 (2026-02-10) | MIT | liest BigTIFF, LZW, Deflate, ZSTD, Float32/64; GeoTIFF-Tags selbst auswerten |
| geo | 0.34.0 (2026-11-30) | MIT/Apache-2.0 | verzichtbar, viele Abhängigkeiten |
| rstar | 0.14.0 (2026-11-01) | MIT/Apache-2.0 | nur für den Packer erwägen; auf dem Handy genügt ein sortiertes Raster in der Datei |
| serde_json | 1.0.157 (2026-12-07) | MIT/Apache-2.0 | gut |
| proptest | 1.12.0 (2026-10-10) | MIT/Apache-2.0 | gut, nur Tests |

- **fst + Levenshtein:** Doku warnt „experimental“ und vor Dutzenden MB Speicher bis zur festen Grenze, dann Fehler. (https://docs.rs/fst/0.4.7/fst/automaton/struct.Levenshtein.html) [Q] Also: Abstand 1, ab etwa 6 Zeichen höchstens 2, Eingabelänge begrenzen, Fehler als „keine unscharfe Suche“ behandeln, vorher Akzente und Großschreibung normalisieren. [A]
- **MPL-2.0** wirkt nur auf geänderte uniffi-Dateien; alle übrigen Lizenzen verlangen nur Hinweise. Eine Lizenzliste in der App ist trotzdem nötig. [A]
- tiff-Formate: https://github.com/image-rs/image-tiff README [Q]

## 5. Referenz-Router für 200 Paare je Region

| Image (linux/arm64) | Tag | Größe gepackt | Bemerkung |
|---|---|---|---|
| **`ghcr.io/valhalla/valhalla`** | `3.9.3` | 242 MB (entpackt 684 MB) | empfohlen; ein Datensatz für alle Profile |
| `ghcr.io/valhalla/valhalla-scripted` | `3.9.3` | 162 MB | baut Kacheln beim Start selbst |
| `ghcr.io/project-osrm/osrm-backend` | `26.11.0-debian` | 129 MB | je Profil eigener Datensatz (`foot.lua`, `bicycle.lua`) |
| `israelhikingmap/graphhopper` | `11.0` | 143 MB | aus der Community, sucht neuen Betreuer; kein Tag 11.1 gefunden |

`osrm/osrm-backend` auf Docker Hub ist von 2021 und nur amd64. Quellen: Manifeste auf ghcr.io, https://hub.docker.com/v2/repositories/…/tags, https://github.com/IsraelHikingMap/graphhopper-docker-image-push [M]

**Valhalla, geprüfter Ablauf** (Liechtenstein: Kacheln in 2,4 s, danach Routen für Fuß und Rad per HTTP; lokales `latest` meldet 3.9.3-478164b66) [M]:
```bash
D="docker run --rm --user $(id -u):$(id -g) -v $PWD:/d ghcr.io/valhalla/valhalla:3.9.3"
$D valhalla_build_config --mjolnir-tile-dir /d/tiles --mjolnir-tile-extract /d/tiles.tar \
   --mjolnir-admin '' --mjolnir-timezone '' > v.json
$D valhalla_build_tiles -c /d/v.json /d/region.osm.pbf
docker run -d --rm --name umweg-valhalla --user $(id -u):$(id -g) -p 127.0.0.1:8002:8002 -v $PWD:/d \
   ghcr.io/valhalla/valhalla:3.9.3 valhalla_service /d/v.json 2
curl -s http://127.0.0.1:8002/route -d '{"locations":[{"lat":53.55,"lon":9.99},{"lat":53.56,"lon":10.01}],
  "costing":"pedestrian","costing_options":{"pedestrian":{"shortest":true}},"directions_type":"none"}'
```
- Rad: `"costing":"bicycle"`. Antwort: `trip.summary.length` (km), `.time` (s), `legs[].shape` (Polyline, 6 Stellen).
- Ohne `--mjolnir-admin` gelten landesabhängige Zugangsregeln eventuell nicht; für ES/DE besser mit Admin-Datenbank bauen (`valhalla_build_admins`). [A, nicht getestet]
- `summary.cost` enthält `linear_cost_factors` nicht; nicht zum Vergleichen verwenden. [M]

**Fairer Vergleich [A]:** *Länge* bei `shortest:true` gegen unseren kürzesten Weg prüfen (testet Graph und Zugang); *Zeit* getrennt, mit angeglichenem `walking_speed`/`cycling_speed`. Denselben OSM-Auszug für beide verwenden. Paare auf beiden Seiten auf dieselbe Stelle einrasten lassen, sonst misst man das Einrasten. E-Scooter hat keinen Referenzmodus: gegen Rad vergleichen und Abweichungen über Regeln erklären.

**OSRM als Zweitmeinung:** `osrm-extract -p /opt/foot.lua`, `osrm-partition`, `osrm-customize`, `osrm-routed --algorithm mld`; dann `GET /route/v1/foot/{lon},{lat};{lon},{lat}?overview=full&geometries=polyline6`. (https://github.com/Project-OSRM/osrm-backend/blob/v26.11.0/README.md, `docs/http.md`) [Q, nicht getestet]

## 6. Name und Konkurrenz

**„Umweg“ ist belegt:**
- Play Store **„Umweg App“** (`eu.umweg.app`, Umweg Apps): *Motorrad-Navigation* mit Regen-Ausweichen, Offline-Navigation, „landschaftlich schöne Täler“; 10+ Downloads, Stand 26.08.2026. (https://play.google.com/store/apps/details?id=eu.umweg.app) [Q]
- iOS **„Umweg - der Umweg ist das Ziel“** (seit 2026-11-21) und **„Über Umwege: Spazieren gehen“** (seit 2026-04-10; Ziel eingeben, Zeitvorgabe, Rundweg, Rad). (https://itunes.apple.com/search?term=umweg&country=de&entity=software) [Q]
- **https://umweg.app** ist die Seite einer angekündigten Mac-App (Nachfolger für Garmin BaseCamp). [Q] Unsere Paket-ID `app.umweg` ist die Umkehrung dieser fremden Domain. Im Play Store ist sie öffentlich nicht vergeben (404), aber vor einer Veröffentlichung besser ändern; danach geht es nicht mehr. [A]
- Markenregister (DPMA/EUIPO) nicht geprüft [?]. Eine allgemein bekannte Navigationsmarke „Umweg“ wurde nicht gefunden.

**Konkurrenz:**
- **Trail Router** (Android, 10 000+): bevorzugt Parks, Wald, Wasser, meidet Verkehr; Rundtour nach Länge; Regler für Natur, Licht, Steigung. (https://play.google.com/store/apps/details?id=com.trailrouter) [Q]
- **Scenic Routes** (Android, nur Großbritannien, 10+): Malerisch / Beleuchtet / Direkt / Rundweg nach Dauer, Live-Führung. Am ähnlichsten. (https://play.google.com/store/apps/details?id=uk.co.scenicroutes.twa) [Q]
- **komoot Trail View:** Nutzerfotos als Kartenebene im Planer, keine Schönheitsroute. (https://newsroom.komoot.com/216843-komoot-launches-trail-view-a-unique-proprietary-technology-that-brings-maps-to-life/) [S]
- **iOS:** meander (seit 2026-11-24, wählbarer Umweg zu Fuß), Detour (Auto). (iTunes-Suche wie oben) [Q]
- Eine App, die Schönheit je Weg, hartes Zeitbudget, Offline-Rechnung und E-Scooter-Regeln verbindet, wurde nicht gefunden; die Suche war kurz und beweist das nicht.

## 7. Nicht geprüft
- Laufzeit unserer Suche auf dem Handy; alle Literaturzahlen stammen von Servern.
- Volltexte von Lozano & Medaglia, Lu & Shahabi, Souffriau, Verbeeck (nur Abstract oder Sekundärquelle).
- Valhalla-Bau für Hamburg und Dénia; OSRM- und GraphHopper-Images nur im Verzeichnis geprüft.
- Markenrechte.
