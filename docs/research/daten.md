# Daten und Lizenzen

Stand und Abrufdatum aller Quellen: **2026-12-25**, sofern nicht anders vermerkt. „Gemessen“ = eigener HEAD-/Range-/API-Aufruf an die genannte URL. „Einschätzung“ = eigene Schlussfolgerung, keine Rechtsberatung.

## 1. ScenicOrNot

- **Herkunft:** 2009–2015 mySociety, seither Data Science Lab, Warwick Business School. Die alte Adresse antwortet mit HTTP 410 und verweist auf den neuen Ort. (https://scenic.mysociety.org/ ; https://scenicornot.datasciencelab.co.uk/faq)
- **Download:** `https://scenicornot.datasciencelab.co.uk/votes.tsv` funktioniert: HTTP 200, 206 bei Range, 19.543.619 Bytes, Last-Modified 2015-07-26 (gemessen). SHA-256 `8ea907a0098f351f91b2e684304324b6ce214d446999a3a53c835beb0e5682d4` (gemessen). Ersatz: Wayback-Kopie vom 2023-12-06 vorhanden, HEAD 200, Inhalt nicht vollständig geprüft (https://web.archive.org/web/20231206133418/http://scenicornot.datasciencelab.co.uk/votes.tsv)
- **Lizenz:** „Open Database Licence“ (ODbL), Link auf opendatacommons.org/licenses/odbl/. Eine Versionsnummer nennt die FAQ nicht. (https://scenicornot.datasciencelab.co.uk/faq)
- **Vorgeschriebener Quellentext:** nicht belegt. Einschätzung: Mustertext aus ODbL 4.3 nehmen: „Contains information from ScenicOrNot, which is made available here under the Open Database License (ODbL).“ mit beiden Links (https://opendatacommons.org/licenses/odbl/1-0/)
- **Format** (gemessen): TSV mit Kopfzeile, 7 Spalten: `ID, Lat, Lon, Average, Variance, Votes, Geograph URI`. `Votes` ist kommagetrennt, `Variance` ist die Populationsvarianz. Beispiel: `1  51.7026  -2.20985  4.1111  1.8765  4,5,3,5,1,4,4,5,6  http://www.geograph.org.uk/photo/7`
- **Umfang** (gemessen): 212.212 Fotos, 1.536.054 Stimmen, mindestens 3 je Foto. Lat 49,87–60,86, Lon −8,77–1,76. Nur Großbritannien, ein Foto je 1-km-Quadrat, Stimmen bis Februar 2015 (FAQ).
- **Skala:** 1–10 (mySociety-Seite). Mittelwert der Fotomittel 4,42; nur 490 Fotos haben ein Mittel von 9 oder mehr (gemessen). Die Verteilung ist schief.
- **Geograph-Fotos:** CC BY-SA 2.0. Weitergabe und Bearbeitung auch kommerziell, mit Nennung des Fotografen und gleicher Lizenz für Bearbeitungen. Live-Seite sperrt Skripte (403/Cloudflare), daher Wayback-Stände: https://web.archive.org/web/20260315142613/https://www.geograph.org.uk/faq3.php?q=licence (2026-03-15), https://web.archive.org/web/20260101160954/https://www.geograph.org.uk/help/freedom (2026-01-01)
- Einschätzung: Zur Kalibrierung genügen Koordinate und Note. Ohne Fotos entstehen keine BY-SA-Pflichten.

## 2. Copernicus DEM GLO-30

- **URL-Schema:** `https://copernicus-dem-30m.s3.amazonaws.com/Copernicus_DSM_COG_10_{N|S}dd_00_{E|W}ddd_00_DEM/<gleicher Name>.tif`. Name = Südwestecke. Die `10` ist das Kürzel für GLO-30 und bedeutet nicht Meter. (https://copernicus-dem-30m.s3.amazonaws.com/readme.html)
- **Kachel:** 1°×1°, COG, Float32 (DGED-Quelle), DEFLATE. Höhe 3600 px; Breite 3600 px bei 0–50° Breite, **2400 px bei 50–60°** (Hamburg, GB bis 60° N). Meer ohne Kachel = 0 m. (readme; https://dataspace.copernicus.eu/explore-data/data-collections/copernicus-contributing-missions/collections-description/COP-DEM)

| Kachel | Größe (gemessen) |
|---|---|
| N38_00_W001_00 (Costa Blanca West) | 32,7 MB |
| N38_00_E000_00 (Costa Blanca Ost) | 1,9 MB |
| N53_00_E009_00 (Hamburg West) | 34,4 MB |
| N53_00_E010_00 (Hamburg Ost) | 33,5 MB |

- **Oberflächenmodell (DSM):** enthält Gebäude und Bewuchs. Vertikal < 4 m absolut (90 %), relativ < 2 m bei Hang ≤ 20 %. Höhenbezug EGM2008. (CDSE-Seite oben) Einschätzung: Steigungen brauchen Glättung; Baumhöhe nicht noch einmal ungeprüft addieren.
- **AWS-Spiegel ist älter:** Registry nennt die Ausgabe 2021, Dateien vom 2022-05-09 (gemessen). Bei CDSE gibt es 2024_1 (Juli 2024) mit „Spain tiles infilling“, Download nur mit kostenlosem Konto. Ob die Costa-Blanca-Kacheln betroffen sind: nicht belegt. (https://github.com/awslabs/open-data-registry/blob/main/datasets/copernicus-dem.yaml ; CDSE-Seite)
- **Lizenz:** „Licence for the use of the Copernicus WorldDEM-30“: kostenlos, weltweit, unbefristet; Vervielfältigung, Verbreitung, Bearbeitung und Kombination erlaubt (Art. 4, 5). (https://docs.sentinel-hub.com/api/latest/static/files/data/dem/resources/license/License-COPDEM-30.pdf)
- **Pflichttext bei bearbeiteten Daten (Art. 6b), wörtlich:**
  > produced using Copernicus WorldDEM-30 © DLR e.V. 2010-2014 and © Airbus Defence and Space GmbH 2014-2018 provided under COPERNICUS by the European Union and ESA; all rights reserved
- Unverändert weitergegeben (Art. 6a): gleicher Text ohne „produced using Copernicus WorldDEM-30“.
- **Haftungssatz (Art. 6c), auch in Übersetzung zulässig:**
  > The organisations in charge of the Copernicus programme by law or by delegation do not incur any liability for any use of the Copernicus WorldDEM-30
- Kein Eindruck amtlicher Billigung (6d); wer Weitergaberechte einräumt, muss Empfänger an diese Pflichten binden (6e).

## 3. ESA WorldCover 2021 v200

- **URL-Schema:** `https://esa-worldcover.s3.eu-central-1.amazonaws.com/v200/2021/map/ESA_WorldCover_10m_2021_v200_{N|S}dd{E|W}ddd_Map.tif`. 3°×3°-Kacheln, Name = Südwestecke (Vielfache von 3), COG, EPSG:4326, 10 m, 11 Klassen. (https://esa-worldcover.s3.eu-central-1.amazonaws.com/readme.html ; https://esa-worldcover.org/en/data-access)

| Kachel | Gebiet | Größe (gemessen) |
|---|---|---|
| N36W003 | Costa Blanca westlich Lon 0 | 85,4 MB |
| N36E000 | Costa Blanca östlich Lon 0 | 29,6 MB |
| N51E009 | Hamburg | 85,5 MB |
| N54E009 | Schleswig-Holstein nördlich 54° | 59,4 MB |

- **Lizenz:** CC BY 4.0. (https://esa-worldcover.org/en/data-access ; https://zenodo.org/records/7254221)
- **Quellenangabe auf Karten, wörtlich:** `© ESA WorldCover project 2021 / Contains modified Copernicus Sentinel data (2021) processed by ESA WorldCover consortium`. Zitat: Zanaga et al. 2022, https://doi.org/10.5281/zenodo.7254221
- Gesamtgenauigkeit 76,7 % (data-access-Seite). Einschätzung: OSM-Flächen bevorzugen, WorldCover füllt Lücken; einzelne Straßenbäume daraus nicht ableiten.

## 4. Baumhöhe für Schatten

| Produkt | Auflösung | Lizenz | Bezug |
|---|---|---|---|
| Meta/WRI v1 (2024) | ~1 m | CC BY 4.0 | `forests/v1/alsgedi_global_v6_float/chm/{Quadkey z9}.tif` |
| Meta/WRI v2 (März 2026) | ~1,19 m | CC BY 4.0 | `forests/v2/global/dinov3_global_chm_v2_ml3/chm/{Quadkey z10}.tif` |
| **Meta v2, 10-m-Ableitung** (Aug. 2026) | 9,55 m Rasterweite (EPSG:3857) | keine eigene Angabe im README; Quelle CC BY 4.0 | `.../dinov3_global_chm_v2_ml3_10m_mean/chm/{Quadkey z7}.tif` oder `..._10m_p95/...` |
| ETH 2020 | 10 m | CC BY 4.0 | 3°-Kacheln, libdrive.ethz.ch |

Basis für Meta: `https://dataforgood-fb-data.s3.amazonaws.com/`. Quellen: https://github.com/awslabs/open-data-registry/blob/main/datasets/dataforgood-fb-forests.yaml und `.../dataforgood-fb-forestsv2.yaml`, `forests/v1/readme.txt`, `forests/v2/global/dinov3_global_chm_v2_ml3_10m_mean/README.md` im Bucket.

Kachelgrößen (alle gemessen):

| Gebiet | v1 z9 | v2 z10 | v2 10 m z7 mean / p95 | ETH 3° |
|---|---|---|---|---|
| Costa Blanca, Lon < 0 | `033111311` 263 MB | `0331113111` 167 MB, Nachbar `0331113110` 183 MB | `0331113` 138 / 187 MB | N36W003 150 MB |
| Costa Blanca, Lon ≥ 0 | `122000200` 57 MB | `1220002000` 56 MB | `1220002` 3,8 / 8,6 MB | N36E000 43 MB |
| Hamburg (10; 53,55) | `120201312` 465 MB | `1202013120` 215 MB | `1202013` 309 / 322 MB | N51E009 353 MB |
| Hamburg West (9,8) | `120201303` 328 MB | `1202013031` 118 MB | in `1202013` enthalten | in N51E009 enthalten |

- Alles COG in EPSG:3857 (Meta), also per Range/`/vsicurl/` nur den Ausschnitt lesen (README).
- **v2-10-m-Eigenheiten:** uint8 in Metern, NoData 255; Wasser ist gültige 0. `mean` ist nicht mit v1-p95 vergleichbar. README nennt „imagery dates from 2019“, die Registry „Source imagery © 2016 Vantor“; Datum je Kachel in `metadata/<quadkey>.geojson`.
- Genauigkeit laut Meta: R² 0,53 auf 0,86 (https://ai.meta.com/blog/world-resources-institute-dino-canopy-height-maps-v2/ , 2026-03-10; Herstellerangabe). Paper: https://arxiv.org/abs/2603.06382
- **Zitat v2:** „Meta and World Resources Institute (WRI) - 2026. Version 2 High Resolution Canopy Height Maps (CHMv2). Source imagery for CHM © 2016 Vantor. Accessed DAY MONTH YEAR.“
- **ETH:** Lizenz und Zitat Lang et al. 2023, https://doi.org/10.1038/s41559-023-02206-6 (https://langnico.github.io/globalcanopyheight/). Die Links aus dem amtlichen Kachelindex liefern derzeit **0 Bytes**; dieser Weg geht samt Range (gemessen): `https://libdrive.ethz.ch/public.php/dav/files/cO8or7iOe5dT2Rt/3deg_cogs/ETH_GlobalCanopyHeight_10m_2020_N51E009_Map.tif`
- Einschätzung: v2 10 m p95 als Start; für Baumreihen an Straßen die 1-m-Fassung nur entlang der Wege auslesen. Eignung für Straßenschatten ist nicht gemessen.

## 5. OpenStreetMap / Geofabrik

Alle gemessen, Datenstand 2026-12-24, erzeugt 2026-12-25:

| Region | URL unter `https://download.geofabrik.de/europe/` | Größe |
|---|---|---|
| Comunitat Valenciana | `spain/valencia/valencia-latest.osm.pbf` | 142,7 MB |
| Hamburg | `germany/hamburg/hamburg-latest.osm.pbf` | 54,5 MB |
| Schleswig-Holstein | `germany/schleswig-holstein/schleswig-holstein-latest.osm.pbf` | 160,1 MB |
| Niedersachsen (mit Bremen) | `germany/niedersachsen/niedersachsen-latest.osm.pbf` | 512,9 MB |
| Great Britain | `great-britain/great-britain-latest.osm.pbf` | 2.220,0 MB |
| England | `united-kingdom/england/england-latest.osm.pbf` | 1.730,4 MB |

- **`comunidad-valenciana` gibt es nicht (404)**, `great-britain/england` ebenfalls 404. Die alten Kurzpfade leiten per 301 auf die neuen Unterordner um; `-latest` leitet per 307 auf die Datei mit Datum. Downloader muss Weiterleitungen folgen. Verlässlich ist https://download.geofabrik.de/index-v1.json
- „valencia“ deckt Lon −1,53 bis 1,69, Lat 37,84 bis 40,79 ab, also auch Alicante (index-v1.json).
- Für wiederholbare Builds die datierte Datei nehmen; alte Stände werden nach einer Weile gelöscht (https://download.geofabrik.de/technical.html). `robots.txt` sperrt `*.osm.pbf` für allgemeine Robots (https://download.geofabrik.de/robots.txt): Paketbau lädt einzeln und selten, die App nie direkt.

### Pflichten für die App (Kartenansicht, Routing)

Quelle: OSMF Attribution Guidelines, beschlossen 2021-06-25, Fassung vom 2026-09-10, https://osmfoundation.org/wiki/Licence/Attribution_Guidelines

- „© OpenStreetMap“ oder „© OpenStreetMap contributors“ in einer Kartenecke, neben der Karte oder als Startbildschirm/Pop-up. Ohne Zutun des Nutzers sichtbar.
- Darf nach 5 Sekunden, bei Kartenbewegung oder per Wegklicken einklappen; danach über (i) oder „Über“ auffindbar.
- ODbL muss erkennbar sein, am einfachsten durch Link auf openstreetmap.org/copyright.
- Auch Routing-Engine und Apps, die sie einbauen, müssen OSM nennen; einzelne Fahranweisungen nicht.

### Regionspaket (aus OSM abgeleitete Datenbank)

Quelle: ODbL 1.0, https://opendatacommons.org/licenses/odbl/1-0/

- Veröffentlicht = Weitergabe an andere Personen. Rein eigene Nutzung löst Share-Alike nicht aus (Definition „Publicly“, 4.5c).
- **Lizenz:** abgeleitete Datenbank nur unter ODbL (oder späterer/kompatibler) weitergeben (4.4). Extraktion eines wesentlichen Teils zählt dazu (4.4b).
- **Hinweise:** Lizenztext oder URI in der Datenbank **und** in der Dokumentation, bestehende Hinweise erhalten; geht das im Dateiformat nicht, in einem naheliegenden Verzeichnis (4.2). OSMF nennt Readme, Daten oder Metadaten.
- **Offenlegung:** die ganze abgeleitete Datenbank maschinenlesbar anbieten **oder** eine Datei mit allen Änderungen bzw. der Methode samt zusätzlicher Inhalte; im Internet kostenlos (4.6). Gilt auch, wenn nur ein daraus erzeugtes Werk veröffentlicht wird.
- **Keine Zusatzbeschränkungen**, kein technischer Schutz ohne gleich zugängliche freie Kopie (4.7, 4.8).
- **Mischen mit anderen Daten:** getrennt bleibt eine „Collective Database“, Share-Alike dann nur für den OSM-Teil. Bedingung je Eigenschaft: innerhalb einer Region entweder ganz aus OSM oder ganz ohne OSM. (https://osmfoundation.org/wiki/Licence/Community_Guidelines/Collective_Database_Guideline_Guideline , 2016-06-17)
- Reine Umformung von OSM-Daten ohne Fremddaten wäre „trivial transformation“, dieses Papier ist aber nur ein **Vorschlag** und passt nicht, sobald DEM/WorldCover einfließen. (https://osmfoundation.org/wiki/Licence/Community_Guidelines/Trivial_Transformations_-_Guideline)

**Einschätzung, Folgen für das Projekt**

1. Regionspaket komplett unter ODbL 1.0 stellen. Die MITNC-1.0 (nichtkommerziell) darf nur für den Programmcode gelten, **nicht** für das Paket.
2. Ein Schönheitswert je Kante aus OSM **und** DEM/WorldCover/Baumhöhe ist sehr wahrscheinlich Teil der abgeleiteten Datenbank.
3. CC BY 4.0 (WorldCover, Baumhöhe) verlangt Nennung, Link, Änderungshinweis; die Lizenz des Ergebnisses darf Empfänger nicht daran hindern (https://creativecommons.org/licenses/by/4.0/legalcode.en , 3(a)). Hinweise mitliefern.
4. Restrisiko: ODbL 4.4d/4.8 verbietet unverträgliche Zusatzinhalte und Beschränkungen, Copernicus Art. 6e verlangt Weiterreichen eigener Pflichten. Eine amtliche Aussage zur Verträglichkeit wurde nicht gefunden (nicht belegt). Vorsichtig: Höhe und Baumhöhe als eigene Dateien/Tabellen, nur abgeleitete Kennzahlen je Kante.
5. ScenicOrNot nicht ins Paket legen, nur Modellgewichte daraus. OSMF verlangt bei Modellen aus OSM-Trainingsdaten eine Nennung in der Dokumentation und sieht Vorhersagen frei von ODbL; Übertragung auf ScenicOrNot ist nur eine Analogie. Quelle trotzdem nennen. Wird das Trainingsset (ScenicOrNot + OSM-Merkmale) veröffentlicht, dann unter ODbL.

**Was wo stehen muss (Vorschlag)**

- Karte: „© OpenStreetMap“, Link auf openstreetmap.org/copyright.
- Downloaddialog/Release-Seite: „Dieses Regionspaket enthält Informationen aus OpenStreetMap und steht unter der Open Database License (ODbL) 1.0“, beide Links, OSM-Datenstand, Link zu Bau-Skript und Quellversionen.
- Im Paket: Metadaten mit `license`, `license_url`, `attribution`, `osm_timestamp`, `source_urls`, `build_commit`; dazu `LICENSE`/`NOTICE` mit allen Texten aus 2–4.
- „Über > Datenquellen“ offline lesbar: OSM, Copernicus-Text samt Haftungssatz, WorldCover, Meta/WRI oder ETH, ScenicOrNot.

## 6. Wikimedia Commons Geosearch als Prüfquelle

- **Aufruf:** `https://commons.wikimedia.org/w/api.php?action=query&list=geosearch&gscoord=LAT|LON&gsradius=…&gslimit=…&gsnamespace=6&format=json` (Namensraum 6 = Dateien, Standard ist 0). Radius 10–10.000 m, höchstens 500 Treffer (Bots 5.000). (gemessen per `action=paraminfo`; https://www.mediawiki.org/wiki/Extension:GeoData)
- `gsbbox=oben|links|unten|rechts` geht auch; Fläche höchstens 4·(10 km)² = 400 km², sonst Fehler `toobig` (https://github.com/wikimedia/mediawiki-extensions-GeoData/blob/master/includes/Api/QueryGeoSearch.php). Kein Weiterblättern beobachtet: bei 500 Treffern Kachel teilen.
- **Limits (neu 2026, können sich ändern):** 10 Anfragen/min ohne Kennung, **200/min mit regelkonformem User-Agent**, 2.000/min für angemeldete etablierte Konten. (https://www.mediawiki.org/wiki/Wikimedia_APIs/Rate_limits)
- **Robot Policy, Action-API ohne Anmeldung:** 1 Anfrage gleichzeitig, unter 5/s; dauert eine länger als 1 s, danach 5 s warten; gzip; `Retry-After` beachten. (https://wikitech.wikimedia.org/wiki/Robot_policy)
- **User-Agent** mit Kontakt (E-Mail, URL oder Wiki-Nutzer) verlangt; allgemeine wie `curl` können gesperrt werden. (https://foundation.wikimedia.org/wiki/Policy:Wikimedia_Foundation_User-Agent_Policy) Eine Projekt-URL genügt, keine private Adresse nötig.
- **In der Praxis:** mehrfach `cirrussearch-too-busy-error` als Fehler im JSON-Text, nach einigen Sekunden erfolgreich (gemessen). Also Fehlertext prüfen, warten, Ergebnis speichern.
- **Lizenz:** je Datei verschieden (CC BY, CC BY-SA, gemeinfrei …); Wikimedia gibt keine Gewähr. (https://commons.wikimedia.org/wiki/Commons:Reusing_content_outside_Wikimedia) Lizenz und Urheber über `prop=imageinfo&iiprop=extmetadata`. Einschätzung: Nur Zählen/Auswerten im Paketbau ohne Bilder ist unkritisch; Fotos in der App bräuchten Nennung je Bild.
- **Aussagekraft (gemessen):** Umkreis 5 km um 38,733/0,215 (Jávea/Granadella): 96 Dateien, 0 direkt in „Quality images“ oder „Featured pictures“. Box 38,70–38,85/0,05–0,25: 500, also abgeschnitten. Bei 38,8/0,1 stehen ISS-Weltraumfotos mit runden Koordinaten vorn: solche Dateien ausfiltern.
- Einschätzung: Fotodichte misst Bekanntheit und Zugänglichkeit, nicht Schönheit. Nur als Plausibilitätsprobe, nach verschiedenen Fotografen statt Dateien zählen, und nicht zugleich als Merkmal im Modell nutzen, sonst ist die Prüfung nicht unabhängig.

## Offen / nicht belegt

- ODbL-Versionsnummer und gewünschter Quellentext bei ScenicOrNot.
- Verträglichkeit Copernicus-DEM-Lizenz mit ODbL bei Verschmelzung.
- Eigene Lizenzangabe der 10-m-Ableitung von CHMv2.
- Ob CDSE 2024_1 die Costa-Blanca-Kacheln ändert.
- Genauigkeit der Baumhöhe für Straßenschatten in Zielgebieten.
