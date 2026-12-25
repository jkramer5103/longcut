# Verkehrsregeln je Profil (DE / ES)

Abruf aller Quellen: **2026-12-25**. Keine Rechtsberatung; konsolidierte Texte sind nichtamtlich.
Markierung: **[Q]** = in der Quelle gelesen, **[A]** = eigene Ableitung für die App, **[?]** = nicht belegt.

## 0. Was die App unbedingt können muss

1. **Stichtag 2027-03-01 (DE, E-Scooter).** Heute gelten noch die strengeren Regeln der eKFV; ab dann zählt „Radverkehr frei“ auch für E-Scooter. Regel als Datumsschalter bauen, nicht als neue App-Version. [Q]
2. **Spanien ist seit 2026-10-01 neu geregelt** (RD 518/2026): Helm, 15 Jahre, außerorts nur noch auf Radwegen o. Ä. [Q]
3. **Dénia ist strenger als das spanische Landesrecht:** E-Scooter nur auf Straßen mit 20/30 km/h; Räder in Fußgängerzonen nur mit Schild. [Q]
4. **Ohne kleine Override-Liste geht es nicht:** Camí Natural/Via Verda Dénia, Montgó, Hamburger Parks und Wald sind aus OSM-Tags allein nicht richtig ableitbar. [A]

## 1. Deutschland

### 1.1 E-Scooter (Elektrokleinstfahrzeug, eKF)

**Rechtsstand.** eKFV, zuletzt geändert durch Art. 2 V v. 30.1.2026 (BGBl. 2026 I Nr. 32) (https://www.gesetze-im-internet.de/ekfv/BJNR075610019.html). Verkündet 2026-02-06; Artikel 1 (Technik) gilt seit **2026-04-01**, die übrigen Artikel (Verhalten, Bußgeld, StVO) ab **2027-03-01** (https://www.bmv.de/SharedDocs/DE/Artikel/StV/Strassenverkehr/elektrokleinstfahrzeuge-verordnung-faq-novelle.html). [Q]
Hinweis: Der Wortlaut ab 2027-03-01 stammt hier aus dem Bundesrats-Entwurf (Drs. 535/25) plus Maßgabebeschluss (Drs. 535/25 (B), 2025-12-19); die BGBl.-Fassung selbst wurde nicht gelesen. (https://dserver.bundestag.de/brd/2025/0535-25.pdf , https://dserver.bundestag.de/brd/2025/0535-25B.pdf)

| Thema | bis 2027-02-28 (eKFV §§ 9–13) | ab 2027-03-01 (StVO) |
|---|---|---|
| Innerorts | nur baulicher Radweg, Z. 240, Radteil von Z. 241, Radfahrstreifen, Fahrradstraße; **nur wenn nicht vorhanden**: Fahrbahn oder verkehrsberuhigter Bereich (§ 10 Abs. 1) | wie Radverkehr; Pflicht nur bei Z. 237/240/241 |
| Außerorts | dasselbe plus Seitenstreifen; sonst Fahrbahn (§ 10 Abs. 2) | wie Radverkehr |
| Radweg ohne blaues Schild | **muss** benutzt werden (BMV-FAQ, anders als beim Rad) | darf (§ 2 Abs. 4 StVO) |
| Gehweg / Fußgängerzone „Radverkehr frei“ | **verboten**, nur mit „Elektrokleinstfahrzeuge frei“ (§ 10 Abs. 3) | erlaubt, Schrittgeschwindigkeit |
| Z. 250 (alle Fahrzeuge) | nur schieben (§ 12 Abs. 1) | Entwurf ergänzt eKF beim Schieben |
| Z. 251 / 260 (Kfz-Verbot) | gilt, außer „eKF frei“ (§ 12 Abs. 2) | eKF ausgenommen |
| Z. 254 (Radverbot) | gilt auch für eKF (§ 12 Abs. 3) | gilt auch für eKF |
| Einbahnstraße gegenläufig | **Widerspruch**, siehe unten | frei, wenn für Rad frei |
| Grünpfeil nur Radverkehr | nein | ja |
| Nebeneinander fahren | nein (§ 11 Abs. 1) | ja, wenn niemand behindert wird |
| Parken | wie Fahrrad (§ 11 Abs. 5) | Gehweg/Fußgängerzone erlaubt ohne Behinderung (§ 12 Abs. 4b StVO neu) |

Quellen: eKFV wie oben; BMV-FAQ https://www.bmv.de/SharedDocs/DE/Artikel/StV/Strassenverkehr/elektrokleinstfahrzeuge-verordnung-faq.html ; Novelle-FAQ und Drs. 535/25 wie oben. [Q]

- **Einbahnstraße / Z. 267 heute widersprüchlich.** StVO Anlage 2 Nr. 9.1 und 41.1 lassen eKF beim Zusatzzeichen „Fahrrad frei“ zu; § 12 Abs. 2 eKFV verlangt bei Z. 267 „Elektrokleinstfahrzeuge frei“ (https://www.gesetze-im-internet.de/stvo_2013/BJNR036710013.html). [Q] App: bis 2027-02-28 nicht gegen die Einbahnrichtung. [A]
- **Blinker, neue Bremsen:** nur Neufahrzeuge ab 2027, keine Nachrüstung (Novelle-FAQ). Ohne Blinker Handzeichen (§ 11 Abs. 3). [Q]
- **Gehweg mit ausgeschaltetem Motor** ist ebenfalls verboten (BMV-FAQ). Schieben ist etwas anderes. [Q]
- **Autobahn/Kraftfahrstraße:** nur Kfz mit bauartbedingt über 60 km/h (§ 18 Abs. 1 StVO). [Q]
- **Kommunen** können eKF gezielt verbieten; der Bundesrat fordert ein eigenes Ausnahmeschild in einer Folgenovelle (Drs. 535/25 (B)). Ob beschlossen: [?]
- **Wald/Feldweg:** eKF sind Kraftfahrzeuge (§ 1 eKFV). Bundeseinheitliche Regeln zum Befahren von Wald- und Feldwegen gibt es nicht (WD 7-090/21, https://www.bundestag.de/resource/blob/866106/e13510c38f04741a60a25a99a7398ab8/WD-7-090-21-pdf-data.pdf). [Q] App: `track`/`path` ohne Rad-Beschilderung gesperrt. [A]

### 1.2 Hamburg: Grünanlagen und Wald

- **Parks:** Radfahren auf Wegen erlaubt; verboten abseits der Wege, auf Spielplätzen und auf ausgeschilderten Wegen (§ 1 Abs. 1, Abs. 3 Nr. 7 GrAnlV). **Kraftfahrzeuge** nur auf besonders gekennzeichneten Wegen (Nr. 6). Fassung mit Änderung bis 2019-10-30 (https://lexaris.de/book/version/documentflat/head/1333980); spätere Änderungen: [?]. [Q]
- Die Stadt sagt ausdrücklich: „Autos, Motorräder und E-Scooter gehören nicht in die Parks.“ (https://www.hamburg.de/politik-und-verwaltung/behoerden/bukea/park-knigge-282402) [Q] Der Stichtag 2027 ändert daran nichts Erkennbares, weil es Landesrecht ist. [A]
- **Wald:** Rad nur auf Straßen und Wegen; andere Fahrzeuge nur auf dafür beschilderten Wegen (§ 9 Abs. 1 LWaldG; Textstand 2013-12-02, https://faolex.fao.org/docs/pdf/ger74577.pdf). Bundesrahmen: § 14 BWaldG (https://www.gesetze-im-internet.de/bwaldg/__14.html). [Q]
- **Achtung Pedelec:** § 9 erlaubt nur Radfahren „ohne Motorantrieb“. Die Stadt nennt Mountainbiken mit Elektromotor im Hamburger Wald „überall untersagt“ und bestätigt die Regel zu Waldwegen (https://www.hamburg.de/politik-und-verwaltung/behoerden/bukea/themen/agrarwirtschaft/wald/aktuelle-informationen-und-warnungen-179602). [Q] Frage an den Nutzer: Rad mit oder ohne Motor?
- Niedersachsen und Schleswig-Holstein haben eigene Waldgesetze; aktueller Stand nicht geprüft. [?]

### 1.3 Fahrrad (StVO, Stand 2026-01-30, Quelle wie oben) [Q]

- Radwegpflicht nur bei Z. 237, 240, 241. Rechte Radwege ohne Schild dürfen, linke nur mit „Radverkehr frei“ (§ 2 Abs. 4).
- Gehweg verboten; mit Zusatzzeichen Schrittgeschwindigkeit (Z. 239). Fußgängerzone genauso (Z. 242.1). Kinder bis 8 müssen, bis 10 dürfen auf den Gehweg (§ 2 Abs. 5).
- Z. 250: schieben erlaubt. Z. 254: verboten. Autobahn/Kraftfahrstraße: verboten (§ 18).

### 1.4 Fuß (StVO) [Q]

- Gehweg benutzen; Fahrbahn nur, wenn weder Gehweg noch Seitenstreifen da ist. Außerorts möglichst links gehen (§ 25 Abs. 1). Landstraße ist also erlaubt, aber unschön.
- Autobahn und Kraftfahrstraße nicht betreten; Kraftfahrstraße nur an Kreuzungen queren (§ 18 Abs. 9).
- Reiner Radweg Z. 237: andere Verkehrsarten verboten. Z. 259: Fußverbot.

## 2. Spanien

### 2.1 VMP (E-Scooter) landesweit

Quelle, wenn nicht anders genannt: Reglamento General de Circulación, konsolidiert, letzte Änderung RD 518/2026, **in Kraft seit 2026-10-01** (https://www.boe.es/buscar/act.php?id=BOE-A-2003-23514). [Q]

- **Verboten:** Autopista, autovía und travesía ohne Ausnahme. Interurbane Straßen und Stadttunnel ebenfalls, **außer** vías ciclistas, carriles bici, pistas bici, sendas ciclables und Wege, die für Kfz gesperrt sind – sofern kein Schild es verbietet (Art. 38.4). DGT bestätigt das (https://www.dgt.es/muevete-con-seguridad/viaja-seguro/en-patinete/).
- **Gehweg (acera):** für jedes Fahrzeug verboten. Andere Fußgängerzonen nur, wenn die Gemeinde es per Satzung erlaubt (Art. 152.1).
- **Innerorts bestimmt die Gemeinde**, wo VMP fahren dürfen (Art. 155.1).
- **Radwege:** „andere Fahrzeuge“ brauchen nach dem Verkehrsgesetz die Zulassung der Behörde samt Schild (Anexo I Nr. 74–77, https://www.boe.es/buscar/act.php?id=BOE-A-2015-11722). Das steht in Spannung zu Art. 38.4 → Hinweis in der App.
- **Pflichten:** ab 15 Jahren (155.3), Helm (118.3), nachts reflektierendes oder leuchtendes Element (118.3), Handzeichen (155.4). Licht am Tag erst ab 2027-10-01 (Übergang im RD 518/2026, https://www.boe.es/buscar/doc.php?id=BOE-A-2026-13889).
- **25 km/h** ist die Bauart-Obergrenze (Anexo II/XXI RGV, https://www.boe.es/buscar/act.php?id=BOE-A-1999-1826).
- **Tempo-Standard innerorts:** 20 km/h bei einheitlicher Fläche, **30 km/h bei einer Spur je Richtung**, 50 km/h ab zwei Spuren; travesía 50 (Art. 50).
- **Versicherung:** Pflicht nach Ley 5/2025, disp. adic. 1; in Kraft spätestens seit 2026-01-02 (https://www.boe.es/buscar/act.php?id=BOE-A-2025-15424).
- **Register:** RD 52/2026, in Kraft seit 2026-01-30. Nicht zertifizierte Altgeräte (vor 2024-01-22 verkauft) dürfen nur bis **2027-01-22** fahren (https://www.boe.es/diario_boe/txt.php?id=BOE-A-2026-2140).
- Ob ein deutscher E-Scooter mit ABE und Versicherungsplakette im Spanienurlaub ohne spanisches Zertifikat/Register fahren darf: **[?]** – vor der Reise klären (DGT, Versicherer).

### 2.2 Fahrrad und Fuß landesweit (RGC, Quelle wie 2.1) [Q]

- **Autopista:** Rad verboten. **Autovía:** Rad ab 14 auf dem arcén erlaubt, außer Schild verbietet es (Art. 38.1). App bietet das nie an. [A] „Vía para automóviles“ (S-3) ist nur für Autos (Anexo I Nr. 68).
- Innerorts Fahrbahn; Radweg bevorzugt, Pflicht nur bei R-407a (153.1). Gehweg verboten; übrige Fußgängerzonen erlaubt, soweit die Gemeinde nichts anderes sagt (153.2). Gegen die Einbahn nur mit Schild und bis 30 km/h (153.6).
- Helm außerorts für alle, unter 16 immer (118.2).
- **Fuß:** ohne Gehweg links am arcén, sonst Fahrbahn (122.1); nachts außerorts reflektierend (123.1). Autopista/autovía verboten (125.1).

### 2.3 Dénia

Verkehrssatzung, konsolidierter Text, PDF vom 2022-12-02, am Abruftag auf der Normenseite verlinkt (https://www.denia.es/adjuntos/normativa/ord_transit2022.pdf , https://www.denia.es/va/institucio/normativa/): [Q]

- **VMP nur auf Straßen/Zonen mit 20 und 30 km/h** (Art. 10 bis 3.5). Auf Gehwegen, **Promenaden (passejos)** und Fußgängerzonen „sota cap circumstància“, außer senkrechte **und** waagerechte Beschilderung erlaubt es (3.6). Bußgeld 200 €. Helm und 15 Jahre standen dort schon vorher.
- **Rad:** Fußgängerzonen nur mit ausdrücklichem Schild (Art. 10.9) – strenger als das Landesrecht.
- **Radspuren** ohne Trennung zum Autoverkehr nur für Radfahrer; getrennte Radwege auch für „patins i monopatins“, VMP nicht genannt (Art. 10.10). → unklar für VMP.
- **Polizeichef, 2026-10-02:** Marqués de Campo absteigen und schieben; Calle La Via ebenso Fußgängerzone; Promenade Marineta Cassiana hat beschilderte Mischflächen für Räder und VMP, Fußgänger haben Vorrang (https://marinaalta.es/2026/10/jovi-estruch-los-cambios-van-encaminados-a-proteger-a-los-usuarios-mas-vulnerables/ – Interview, per Zusammenfassung gelesen).
- **Strand:** jedes Fahrzeug auf Strand und Buchten verboten, auch Fahrräder (Art. 42 Strandsatzung, https://www.denia.es/adjuntos/normativa/playas.pdf).
- **Camí Natural / Via Verda (alte Bahntrasse, 6 km bis Els Poblets):** Fuß und Rad erlaubt, max. 20 km/h. Kfz verboten, nur nicht motorisierte Fahrzeuge zugelassen (Ausnahme: E-Fahrzeuge für Behinderte), alles nicht Genannte verboten (Art. 4 und 8; BOP 75, 2011-04-15, https://www.denia.es/adjuntos/normativa/ord_via_verde.pdf). E-Scooter kommen nicht vor → **gesperrt**. [A]
- In OSM ist die Via Verda `highway=footway` + `bicycle=yes`, teils `motor_vehicle=no`; Marineta `footway` + `bicycle=yes`; Marqués de Campo teils `pedestrian`, teils `residential`/`living_street` (Overpass, 2026-12-25). [Q]
- Andere Gemeinden (Xàbia, Ondara, Alicante …) haben eigene Satzungen; nicht geprüft. Andere Vías Verdes der Provinz: [?] für VMP. App nimmt überall die Dénia-Regel. [A]

### 2.4 Montgó und Wald

- **PRUG Montgó** (Decreto 229/2007, Art. 45.4): Radtourismus nur auf „caminos y carreteras“; auf **sendas** und querfeldein „en ningún caso“ (https://mediambient.gva.es/documents/20550900/92729561/1939-2401-2007_14264/bd3e827f-48a5-461a-b46c-84d585a90303). E-Scooter nicht erwähnt. Das PORN (Decreto 180/2002) war nicht abrufbar. [Q]
- **Forstreglement** (Decreto 91/2023, Art. 112–114): senda = unter 2 m, pista = ab 2 m. Fahrzeuge ohne Motor (Pedelec zählt dazu) dürfen auf pistas und sendas, wo nicht verboten; Motorfahrzeuge nie auf sendas; max. 30 km/h; Fußgänger haben Vorrang (https://dogv.gva.es/auto/dogv/docvpub/rlgv/2023/D_2023_091_ca_C_20231229.pdf). [Q]

## 3. Ableitung für das Routing [A]

Legende: **ja** · **schieben** (Schritttempo, hohe Kosten, Hinweis) · **nein**. „DE-neu“ = ab 2027-03-01.

### 3.1 Auswertungsreihenfolge

1. Override-Liste und Gebiete (3.4) → 2. `motorroad=yes`, `motorway*` → 3. genauester Schlüssel des Profils → 4. allgemeiner Schlüssel (`vehicle`, dann `access`) → 5. Standard je `highway`.

- E-Scooter-Schlüssel: `small_electric_vehicle` (dokumentiert, 5 916 weltweit), dann `electric_scooter` (1 504). `kick_scooter`, `scooter` nicht auswerten. (https://wiki.openstreetmap.org/wiki/Key:small_electric_vehicle , https://taginfo.openstreetmap.org/keys/small_electric_vehicle ; 2026-12-25) [Q]
- In Hamburg tragen nur 46 Wege `small_electric_vehicle`, aber 7 500 `footway` + `bicycle=yes` (Overpass, 2026-12-25). [Q] Das Fehlen des Tags ist also der Normalfall; der Stichtag 2027 öffnet viele Wege.
- `bicycle=yes` **nie** ungeprüft auf E-Scooter übertragen. `motor_vehicle=yes` öffnet für E-Scooter nichts.
- `*:conditional` nicht verstanden → strengeren Wert nehmen. Unbekannter Wert → nein.

### 3.2 Standard je `highway` (ohne weitere Tags)

| highway | Fuß | Rad DE | Rad ES | E-Scooter DE | E-Scooter ES |
|---|---|---|---|---|---|
| `motorway(_link)`, alles mit `motorroad=yes` | nein | nein | nein | nein | nein |
| `trunk(_link)` ohne motorroad | nein ohne Gehweg | nein ohne Radweg | nein ohne Radweg | nein ohne Radweg | nein |
| `primary`, `secondary` | ja, hohe Kosten ohne Gehweg | ja, hohe Kosten | ja, hohe Kosten | ja, hohe Kosten | **nein** (travesía-/interurban-Risiko) |
| `tertiary` | ja | ja | ja | ja | nur innerorts, ohne `ref`, `maxspeed` ≤ 30 |
| `unclassified`, `residential` | ja | ja | ja | ja | nur innerorts und `maxspeed` ≤ 30; ohne Tag nur `residential` mit ≤ 1 Spur je Richtung |
| `living_street` | ja | ja | ja | ja | ja |
| `service` | ja | ja | ja | ja | nur innerorts |
| `bicycle_road=yes`, `cyclestreet=yes` | ja | ja | ja | ja | nur innerorts und ≤ 30 |
| `cycleway` | nur mit `foot=yes/designated` | ja | ja | ja | ja, mit Hinweis |
| `pedestrian` | ja | schieben | schieben | schieben | schieben |
| `footway` (auch `footway=sidewalk`) | ja | schieben | schieben | schieben | schieben |
| `path` | ja | ja, geringe Güte | ja; im Montgó nein | nein | nein |
| `track` | ja | ja | ja | nein | nein |
| `bridleway` | nein ohne `foot=yes` | nein | nein | nein | nein |
| `steps` | ja | schieben, nur als Ausnahme | schieben, nur als Ausnahme | nein | nein |

### 3.3 Tags, die den Standard ändern

| Tag | Fuß | Rad | E-Scooter DE bis 2027-02-28 | E-Scooter DE-neu | E-Scooter ES |
|---|---|---|---|---|---|
| `access=no/private` | nein | nein, außer `bicycle=yes…` | nein | nein, außer eigenes Tag | nein |
| `foot=no` / `bicycle=no` | nein | nein, bei `bicycle=no` **schieben** nur wenn Fuß erlaubt | wie Rad (Z. 254) | wie Rad | nein |
| `bicycle=dismount` | – | schieben | schieben | schieben | schieben |
| `vehicle=no` (Z. 250) | – | schieben, außer `bicycle=yes` | schieben | schieben; mit `bicycle=yes` ja | schieben |
| `motor_vehicle=no` auf Straße (Z. 260) | – | – | **nein/schieben** | ja | außerorts nur zusammen mit `highway=cycleway` oder `bicycle=designated` |
| `bicycle=designated` auf `path`/`footway`/`track` (Z. 240/241) | mit `foot=yes/designated` ja | ja | **ja** | ja | ja mit Hinweis; nicht Dénia-Promenade |
| `bicycle=yes` auf `footway`/`pedestrian` | ja | ja, Schritttempo | **schieben** | ja, Schritttempo | **schieben** |
| `bicycle=yes` auf `path` | ja | ja | nein | ja, wenn nicht Park/Wald | nein |
| `small_electric_vehicle=yes/designated/permissive` | – | – | ja | ja | ja |
| `small_electric_vehicle` oder `electric_scooter=no` | – | – | nein | nein | nein |
| `oneway=yes` + `oneway:bicycle=no` | – | gegenläufig ja | gegenläufig **nein** | ja | nein |
| `cycleway(:left/right/both)=track/lane` | – | bevorzugt | **muss** Radanlage nutzen | bevorzugt | innerorts nur wenn Straße selbst ≤ 30; `track` außerorts mit Hinweis |
| `bicycle=use_sidepath` | – | Fahrbahn nein | Fahrbahn nein | Fahrbahn nein | Fahrbahn nein |
| `sidewalk=no/none` außerorts | ja, hohe Kosten, Hinweis „links gehen“ | – | – | – | – |
| `sidewalk:*:bicycle=yes` | – | ja, Schritttempo | nein | ja, Schritttempo | nein |
| `tunnel=yes` innerorts | nur mit Gehweg | ja | ja | ja | nein, außer Radweg |

Beschilderung schlägt Vermutung: `traffic_sign=DE:237/240/241` wie `bicycle=designated`; `DE:239,1022-10` wie `bicycle=yes`; `DE:260`/`DE:250`/`DE:254` wie oben.

### 3.4 Gebiete und Overrides (gehören ins Regionspaket)

| Gebiet | Rad | E-Scooter |
|---|---|---|
| Hamburg, Weg in `leisure=park` | ja auf Wegen, nie auf Spielplätzen | nein bzw. schieben, auch nach 2027; Ausnahme: `highway=cycleway`, `bicycle=designated` oder eigenes E-Scooter-Tag |
| Hamburg, Weg in `landuse=forest`/`natural=wood` | ja auf Wegen; Pedelec Hinweis | nein, außer eigenes E-Scooter-Tag |
| Naturpark Montgó | nur `track` und Straßen, `path`/`footway` nein | nein außer Straßen nach 3.2 |
| Via Verda / Camí Natural Dénia | ja, max. 20 km/h | **nein** |
| Marineta Cassiana | ja, Fußgänger-Vorrang | schieben, bis Beschilderung vor Ort geprüft ist |
| Marqués de Campo, Calle La Via (Dénia) | schieben, außer Schild | schieben |
| Strand (`natural=beach`) | nein | nein |

### 3.5 Bekannte Grenzen

- **Innerorts/außerorts** steht in OSM nicht zuverlässig. Vorschlag: Siedlungsfläche beim Paketbau aus `landuse=residential/commercial/retail/industrial` ableiten; im Zweifel „außerorts“ (für E-Scooter ES strenger). [A]
- **Travesía** hat kein verbreitetes Tag [?]; deshalb `primary/secondary` und alles mit `ref` für E-Scooter ES sperren. Das kostet Routen, vermeidet aber den Verstoß. [A]
- Schilder vor Ort gehen immer vor; Hinweis in der App nötig. [A]

## 4. Offen

- Deutscher E-Scooter vorübergehend in Spanien (Zertifikat, Register, Versicherung).
- VMP auf getrennten Radwegen in Dénia und auf Vías Verdes außerhalb Dénias.
- Aktuelle Fassung GrAnlV/LWaldG Hamburg direkt aus landesrecht-hamburg.de (Seite braucht JavaScript).
- Waldgesetze Niedersachsen/Schleswig-Holstein, Satzungen der Nachbargemeinden von Dénia, PORN Montgó.
