# Traffic rules per profile (DE / ES)

All sources accessed **2026-12-25**. Not legal advice; consolidated texts are unofficial.
Marking: **[Q]** = read in the source, **[A]** = own inference for the app, **[?]** = not verified.
German and Spanish legal terms and sign names are kept in the original with an English gloss. “Z.” = Zeichen (German traffic sign number).

## 0. What the app absolutely has to handle

1. **Cut-over date 2027-03-01 (DE, e-scooter).** Today the stricter rules of the eKFV (German small electric vehicle ordinance) still apply; from then on “Radverkehr frei” (cycle traffic permitted) also counts for e-scooters. Build the rule as a date switch, not as a new app version. [Q]
2. **Spain has had new rules since 2026-10-01** (RD 518/2026): helmet, age 15, outside built-up areas only on cycle paths or similar. [Q]
3. **Dénia is stricter than Spanish national law:** e-scooters only on 20/30 km/h streets; bikes in pedestrian zones only with a sign. [Q]
4. **It does not work without a small override list:** Camí Natural/Via Verda Dénia, Montgó, Hamburg parks and woodland cannot be derived correctly from OSM tags alone. [A]
5. **German e-scooter in Spain: treat as not permitted for now** (certificate, registration and label are preconditions for riding, see 2.1). Enable the “E-scooter ES” profile only with a clear notice. [A]

## 1. Germany

### 1.1 E-scooter (Elektrokleinstfahrzeug, eKF, small electric vehicle)

**Legal status.** eKFV, last amended by Art. 2 of the ordinance of 30.1.2026 (BGBl. 2026 I No. 32) (https://www.gesetze-im-internet.de/ekfv/BJNR075610019.html). Promulgated 2026-02-06; Article 1 (technology) has applied since **2026-04-01**, the other articles (conduct, fines, StVO, the road traffic regulations) from **2027-03-01** (https://www.bmv.de/SharedDocs/DE/Artikel/StV/Strassenverkehr/elektrokleinstfahrzeuge-verordnung-faq-novelle.html). [Q]
The promulgated wording from 2027-03-01 (Art. 4 and 5 of the amending ordinance) was read during the cross-check, in the rendering by buzer.de, because recht.bund.de refuses the request with HTTP 403 (https://www.buzer.de/gesetz/17396/a337333.htm , https://www.buzer.de/gesetz/17396/a337334.htm). The core rule is the new § 39(7a) StVO: the “Radverkehr” (cycle traffic) symbol applies to e-scooters accordingly. Explanatory memorandum: Drs. 535/25 and 535/25 (B) (https://dserver.bundestag.de/brd/2025/0535-25.pdf , https://dserver.bundestag.de/brd/2025/0535-25B.pdf)

| Topic | until 2027-02-28 (eKFV §§ 9–13) | from 2027-03-01 (StVO) |
|---|---|---|
| Inside built-up areas | only structurally separate cycle path, Z. 240, cycle part of Z. 241, cycle lane, cycle street; **only if none exists**: carriageway or traffic-calmed area (§ 10(1)) | like cycle traffic; compulsory only with Z. 237/240/241 |
| Outside built-up areas | the same plus hard shoulder; otherwise carriageway (§ 10(2)) | like cycle traffic |
| Cycle path without blue sign | **must** be used, according to the BMV (transport ministry) FAQ the advisory cycle lane (Schutzstreifen) too (unlike for bikes) | may (§ 2(4) StVO) |
| Pavement / pedestrian zone “Radverkehr frei” | **forbidden**, only with “Elektrokleinstfahrzeuge frei” (small electric vehicles permitted) (§ 10(3)) | permitted, walking pace |
| Z. 250 (no vehicles) | push only (§ 12(1)) | push only (Annex 2 No. 28 new); ride with “Radverkehr frei” |
| Z. 251 / 260 (motor vehicle ban) | applies, except with “eKF frei” (§ 12(2)) | eKF exempt |
| Z. 254 (no cycling) | applies to eKF too (§ 12(3)) | applies to eKF too |
| One-way street against the direction | **contradiction**, see below | free if free for bikes |
| Green arrow for cycle traffic only | no | yes |
| Riding side by side | no (§ 11(1)) | yes, if nobody is obstructed |
| Parking | like a bicycle (§ 11(5)) | pavement/pedestrian zone permitted without obstruction (§ 12(4b) StVO new) |

Sources: eKFV as above; BMV FAQ https://www.bmv.de/SharedDocs/DE/Artikel/StV/Strassenverkehr/elektrokleinstfahrzeuge-verordnung-faq.html ; amendment FAQ and Drs. 535/25 as above. [Q]

- **One-way street / Z. 267 (no entry) contradictory today.** StVO Annex 2 No. 9.1 and 41.1 admit eKF with the supplementary sign “Fahrrad frei” (bicycles permitted); § 12(2) eKFV requires “Elektrokleinstfahrzeuge frei” at Z. 267 (https://www.gesetze-im-internet.de/stvo_2013/BJNR036710013.html). The federal government assumes that “Radverkehr frei” at Z. 267 already includes eKF today (reasoning on Art. 4 No. 10, Drs. 535/25). [Q] That speaks for “permitted”, but is not statutory text. App: until 2027-02-28, to be safe, not against the one-way direction. [A]
- **Indicators, new brakes:** only new vehicles from 2027, no retrofitting (amendment FAQ). Without indicators, hand signals (§ 11(3)). [Q]
- **Pavement with the motor switched off** is forbidden as well (BMV FAQ). Pushing is something else. [Q]
- **Autobahn (motorway)/Kraftfahrstraße (motor road):** only motor vehicles with a design speed above 60 km/h (§ 18(1) StVO). [Q]
- **Municipalities** can ban eKF specifically, even on areas opened to bikes, through an additional sign “Verbot für Elektrokleinstfahrzeuge” (no small electric vehicles) (amendment FAQ; reasoning Drs. 535/25). [Q] So the 2027 cut-over does not automatically open every way; `small_electric_vehicle=no` must always win. [A] The sign “Elektrokleinstfahrzeuge ausgenommen” (small electric vehicles exempt) additionally requested by the Bundesrat (Drs. 535/25 (B)): no follow-up amendment found. [?]
- **Forest/field track:** eKF are motor vehicles (§ 1 eKFV). There are no nationwide rules on using forest and field tracks (WD 7-090/21, https://www.bundestag.de/resource/blob/866106/e13510c38f04741a60a25a99a7398ab8/WD-7-090-21-pdf-data.pdf). [Q] App: `track`/`path` blocked without cycle signage. [A]

### 1.2 Hamburg: green spaces and woodland

- **Parks:** cycling on paths permitted; forbidden off the paths, on playgrounds and on signposted paths (§ 1(1), (3) No. 7 GrAnlV, the green spaces ordinance). **Motor vehicles** only on specially marked paths (No. 6). The version with the amendment of 2019-10-30 is the current one on 2026-12-25 (https://www.landesrecht-hamburg.de/bsha/document/jlr-NNLHH00006A44, readable only with JavaScript). [Q]
- The city says explicitly: “Autos, Motorräder und E-Scooter gehören nicht in die Parks.” (Cars, motorcycles and e-scooters do not belong in the parks.) (https://www.hamburg.de/politik-und-verwaltung/behoerden/bukea/park-knigge-282402) [Q] The 2027 cut-over changes nothing discernible about this, because it is state law. [A]
- **Woodland:** bikes only on roads and tracks; other vehicles only on tracks signposted for them (§ 9(1) LWaldG, the state forest act; current version, last amendment 2013-12-02, https://www.landesrecht-hamburg.de/bsha/document/jlr-NNLHH00006DC0NN00000000017). Federal framework: § 14 BWaldG (https://www.gesetze-im-internet.de/bwaldg/__14.html). [Q]
- **Caution, pedelec:** § 9 only permits cycling “ohne Motorantrieb” (without motor drive). The city calls mountain biking with an electric motor in Hamburg woodland “überall untersagt” (forbidden everywhere) and confirms the rule on forest tracks (https://www.hamburg.de/politik-und-verwaltung/behoerden/bukea/themen/agrarwirtschaft/wald/aktuelle-informationen-und-warnungen-179602). [Q] Question for the user: bike with or without motor?
- Niedersachsen and Schleswig-Holstein have their own forest acts; current status not checked. [?]

### 1.3 Bicycle (StVO, as of 2026-01-30, source as above) [Q]

- Cycle paths compulsory only with Z. 237, 240, 241. Right-hand cycle paths without a sign may be used, left-hand ones only with “Radverkehr frei” (§ 2(4)).
- Pavement forbidden; with a supplementary sign, walking pace (Z. 239). Pedestrian zone likewise (Z. 242.1). Children up to 8 must, up to 10 may use the pavement (§ 2(5)).
- Z. 250: pushing permitted. Z. 254: forbidden. Autobahn/Kraftfahrstraße: forbidden (§ 18).

### 1.4 On foot (StVO) [Q]

- Use the pavement; the carriageway only if there is neither pavement nor hard shoulder. Outside built-up areas walk on the left where possible (§ 25(1)). So a country road is permitted, but not pleasant.
- Do not enter the Autobahn or Kraftfahrstraße; cross a Kraftfahrstraße only at junctions (§ 18(9)).
- Pure cycle path Z. 237: other traffic types forbidden. Z. 259: no pedestrians.

## 2. Spain

### 2.1 VMP (vehículo de movilidad personal, e-scooter) nationwide

Source unless stated otherwise: Reglamento General de Circulación (general traffic regulations), consolidated, last amendment RD 518/2026, **in force since 2026-10-01** (https://www.boe.es/buscar/act.php?id=BOE-A-2003-23514). [Q]

- **Forbidden:** autopista (motorway), autovía (dual carriageway) and travesía (through-road inside a town) without exception. Interurban roads and urban tunnels too, **except** vías ciclistas, carriles bici, pistas bici, sendas ciclables (the types of cycle way) and ways closed to motor vehicles – unless a sign forbids it (Art. 38.4). The DGT (traffic authority) confirms this (https://www.dgt.es/muevete-con-seguridad/viaja-seguro/en-patinete/).
- **Pavement (acera):** forbidden for every vehicle. Other pedestrian zones only if the municipality allows it by by-law (Art. 152.1).
- **Inside towns the municipality decides** where VMP may ride (Art. 155.1).
- **Cycle paths:** under the traffic act, “other vehicles” need the authority's admission, for Nos. 74–76 together with a sign (Anexo I Nos. 74–77, https://www.boe.es/buscar/act.php?id=BOE-A-2015-11722). For pista-bici (78) and senda ciclable (79) this addition is absent. This is in tension with Art. 38.4 → notice in the app.
- **Against a one-way street:** for VMP, Art. 155.2 refers to Art. 153.3–7, so also to the permission by sign in 153.6. The text there, however, names only bicycles → the app stays with “no”. [A]
- **Duties:** from age 15 (155.3), helmet (118.3), at night a reflective or luminous element (118.3), hand signals (155.4). Lights during the day only from 2027-10-01 (transition in RD 518/2026, https://www.boe.es/buscar/doc.php?id=BOE-A-2026-13889).
- **25 km/h** is the design speed ceiling (Anexo II/XXI RGV, https://www.boe.es/buscar/act.php?id=BOE-A-1999-1826).
- **Default urban speed limit:** 20 km/h with a single-level surface, **30 km/h with one lane per direction**, 50 km/h from two lanes; travesía 50 (Art. 50).
- **Insurance:** compulsory under Ley 5/2025, disp. adic. 1 (additional provision); in force since 2026-01-02 (disp. final 9.2; earlier only if the regulation had come first – it came only on 2026-01-30) (https://www.boe.es/buscar/act.php?id=BOE-A-2025-15424).
- **Registration:** RD 52/2026, in force since 2026-01-30. Uncertified older devices (sold before 2024-01-22) may only be ridden until **2027-01-22** (https://www.boe.es/diario_boe/txt.php?id=BOE-A-2026-2140).
- **German e-scooter (ABE type approval, insurance sticker) in Spain:** Art. 22 bis RGV requires “para poder circular” (in order to be allowed on the road) a certificate, entry in the register and a label. Certificates from other EU states count only if a mutual recognition agreement is in force (Anexo XXI No. 2.28). The registration application requires DNI or NIE (Spanish ID numbers) from private individuals (RD 52/2026, https://www.boe.es/diario_boe/txt.php?id=BOE-A-2026-2140 ; https://www.boe.es/buscar/act.php?id=BOE-A-1999-1826). [Q] RD 52/2026 contains no exception for tourists, and no agreement with Germany was found. [?] → By the wording **not permitted**, as long as the DGT does not confirm otherwise. [A]

### 2.2 Bicycle and on foot nationwide (RGC, source as in 2.1) [Q]

- **Autopista:** bikes forbidden. **Autovía:** bikes from age 14 permitted on the arcén (hard shoulder), unless a sign forbids it (Art. 38.1). The app never offers this. [A] “Vía para automóviles” (S-3) is for cars only (Anexo I No. 68).
- Inside towns the carriageway; cycle path preferred, compulsory only with R-407a (153.1). Pavement forbidden; other pedestrian zones permitted unless the municipality says otherwise (153.2). Against a one-way street only with a sign and up to 30 km/h (153.6).
- Helmet outside towns for everyone, under 16 always (118.2).
- **On foot:** without a pavement, on the left arcén, otherwise the carriageway (122.1); at night outside towns reflective (123.1). Autopista/autovía forbidden (125.1).

### 2.3 Dénia

Traffic by-law, consolidated text, PDF of 2022-12-02, linked on the by-laws page on the day of access (https://www.denia.es/adjuntos/normativa/ord_transit2022.pdf , https://www.denia.es/va/institucio/normativa/): [Q]

- **VMP only on streets/zones with 20 and 30 km/h** (Art. 10 bis 3.5). On pavements, **promenades (passejos)** and pedestrian zones “sota cap circumstància” (under no circumstances), unless vertical **and** horizontal signage allows it (3.6). Fine €200. Helmet and age 15 were already there before.
- **Bikes:** pedestrian zones only with an explicit sign (Art. 10.9) – stricter than national law.
- **Cycle lanes** without separation from car traffic only for cyclists; separated cycle paths also for “patins i monopatins” (skates and skateboards), VMP not named (Art. 10.10). → unclear for VMP.
- **Police chief, 2026-10-02:** with an e-scooter on Marqués de Campo, dismount and push; Calle La Via (pedestrian zone) similarly; the Marineta Cassiana promenade has signposted shared areas for bikes and VMP, pedestrians have priority (https://marinaalta.es/2026/10/jovi-estruch-los-cambios-van-encaminados-a-proteger-a-los-usuarios-mas-vulnerables/ – interview, read in the original). The legal basis remains the by-law. [Q]
- **Beach:** every vehicle forbidden on beaches and coves, bicycles too (Art. 42 of the beach by-law, https://www.denia.es/adjuntos/normativa/playas.pdf).
- **Camí Natural / Via Verda (greenway on an old railway line, 6 km to Els Poblets):** walking and cycling permitted, max. 20 km/h. Motor vehicles forbidden, only non-motorised vehicles admitted (exception: electric vehicles for disabled people), everything not named is forbidden (Art. 4 and 8; BOP 75, 2011-04-15, https://www.denia.es/adjuntos/normativa/ord_via_verde.pdf). E-scooters do not appear → **blocked**. [A]
- In OSM the Via Verda is `highway=footway` + `bicycle=yes`, partly `motor_vehicle=no`; Marineta `footway` + `bicycle=yes`; Marqués de Campo partly `pedestrian`, partly `residential`/`living_street` (Overpass, 2026-12-25). [Q]
- **Overrides not by name alone:** “Carrer (de) la Via” is partly `pedestrian`, partly `secondary` in OSM; part of it carries `bicycle=yes`. The Marineta is called “Passeig de la Marineta **Casiana**” there (one s) and has stair segments with `bicycle=yes`. (Overpass, 2026-12-25) [Q] → Use way IDs or area plus `highway` type. [A]
- Other municipalities (Xàbia, Ondara, Alicante …) have their own by-laws; not checked. Other Vías Verdes (greenways) of the province: [?] for VMP. The app applies the Dénia rule everywhere. [A]

### 2.4 Montgó and woodland

- **PRUG Montgó** (the natural park's use and management plan, Decreto 229/2007, Art. 45.4): cycle tourism only on “caminos y carreteras” (tracks and roads); on **sendas** (footpaths) and cross-country “en ningún caso” (in no case) (https://mediambient.gva.es/documents/20550900/92729561/1939-2401-2007_14264/bd3e827f-48a5-461a-b46c-84d585a90303). E-scooters not mentioned. The PORN (natural resources plan, Decreto 180/2002) could not be retrieved. [Q]
- **Forest regulations** (Decreto 91/2023, Art. 112–114): senda = under 2 m, pista = from 2 m. Vehicles without a motor (pedelecs count as such) may use pistas and sendas where not forbidden; motor vehicles never on sendas; max. 30 km/h; pedestrians have priority (https://dogv.gva.es/auto/dogv/docvpub/rlgv/2023/D_2023_091_ca_C_20231229.pdf). [Q]

## 3. Derivation for routing [A]

Legend: **yes** · **push** (walking pace, high cost, notice) · **no**. “DE-new” = from 2027-03-01.

### 3.1 Evaluation order

1. Override list and areas (3.4) → 2. `motorroad=yes`, `motorway*` → 3. most specific key of the profile → 4. general key (`vehicle`, then `access`) → 5. default per `highway`.

- E-scooter keys: `small_electric_vehicle` (documented, 5,916 worldwide), then `electric_scooter` (1,504). Further values of `small_electric_vehicle`: `discouraged` (116), `dismount` (103), `only` (77); the wiki does not explain them, proposal: no / push / yes [A]. Do not evaluate `kick_scooter`, `scooter`. (https://wiki.openstreetmap.org/wiki/Key:small_electric_vehicle , https://taginfo.openstreetmap.org/keys/small_electric_vehicle ; 2026-12-25) [Q]
- In Hamburg only 48 ways carry `small_electric_vehicle`, but 7,500 `footway` + `bicycle=yes` (Overpass, 2026-12-25). [Q] So the absence of the tag is the normal case; the 2027 cut-over opens many ways.
- **Never** carry `bicycle=yes` over to e-scooters unchecked. `motor_vehicle=yes` opens nothing for e-scooters.
- `*:conditional` not understood → take the stricter value. Unknown value → no.

### 3.2 Default per `highway` (without further tags)

| highway | Foot | Bike DE | Bike ES | E-scooter DE | E-scooter ES |
|---|---|---|---|---|---|
| `motorway(_link)`, everything with `motorroad=yes` | no | no | no | no | no |
| `trunk(_link)` without motorroad | no without pavement | no without cycle path | no without cycle path | no without cycle path | no |
| `primary`, `secondary` | yes, high cost without pavement | yes, high cost | yes, high cost | yes, high cost | **no** (travesía/interurban risk) |
| `tertiary` | yes | yes | yes | yes | only inside towns, without `ref`, `maxspeed` ≤ 30 |
| `unclassified`, `residential` | yes | yes | yes | yes | only inside towns and `maxspeed` ≤ 30; without the tag only `residential` with ≤ 1 lane per direction |
| `living_street` | yes | yes | yes | yes | yes |
| `service` | yes | yes | yes | yes | only inside towns |
| `bicycle_road=yes`, `cyclestreet=yes` | yes | yes | yes | yes | only inside towns and ≤ 30 |
| `cycleway` | only with `foot=yes/designated` | yes | yes | yes | yes, with notice |
| `pedestrian` | yes | push | push | push | push |
| `footway` (also `footway=sidewalk`) | yes | push | push | push | push |
| `path` | yes | yes, low quality | yes; in the Montgó no | no | no |
| `track` | yes | yes | yes | no | no |
| `bridleway` | no without `foot=yes` | no | no | no | no |
| `steps` | yes | push, only as an exception | push, only as an exception | no | no |

### 3.3 Tags that change the default

| Tag | Foot | Bike | E-scooter DE until 2027-02-28 | E-scooter DE-new | E-scooter ES |
|---|---|---|---|---|---|
| `access=no/private` | no | no, except `bicycle=yes…` | no | no, except own tag | no |
| `foot=no` / `bicycle=no` | no | no, with `bicycle=no` **push** only if walking is permitted | like bike (Z. 254) | like bike | no |
| `bicycle=dismount` | – | push | push | push | push |
| `vehicle=no` (Z. 250) | – | push, except `bicycle=yes` | push | push; with `bicycle=yes` yes | push |
| `motor_vehicle=no` on a road (Z. 260) | – | – | **no/push** | yes | outside towns only together with `highway=cycleway` or `bicycle=designated` |
| `bicycle=designated` on `path`/`footway`/`track` (Z. 240/241) | with `foot=yes/designated` yes | yes | **yes** | yes | yes with notice; not the Dénia promenade |
| `bicycle=yes` on `footway`/`pedestrian` | yes | yes, walking pace | **push** | yes, walking pace | **push** |
| `bicycle=yes` on `path` | yes | yes | no | yes, if not park/woodland | no |
| `small_electric_vehicle=yes/designated/permissive` | – | – | yes | yes | yes |
| `small_electric_vehicle` or `electric_scooter=no` | – | – | no | no | no |
| `oneway=yes` + `oneway:bicycle=no` | – | contraflow yes | contraflow **no** | yes | no |
| `cycleway(:left/right/both)=track/lane` | – | preferred | **must** use the cycle facility | preferred | inside towns only if the road itself ≤ 30; `track` outside towns with notice |
| `bicycle=use_sidepath` | – | carriageway no | carriageway no | carriageway no | carriageway no |
| `sidewalk=no/none` outside towns | yes, high cost, notice “walk on the left” | – | – | – | – |
| `sidewalk:*:bicycle=yes` | – | yes, walking pace | no | yes, walking pace | no |
| `tunnel=yes` inside towns | only with pavement | yes | yes | yes | no, except cycle path |

Signage beats guessing: `traffic_sign=DE:237/240/241` like `bicycle=designated`; `DE:239,1022-10` like `bicycle=yes`; `DE:260`/`DE:250`/`DE:254` as above.

### 3.4 Areas and overrides (belong in the region package)

| Area | Bike | E-scooter |
|---|---|---|
| Hamburg, way in `leisure=park` | yes on paths, never on playgrounds | no or push, even after 2027; exception: `highway=cycleway`, `bicycle=designated` or own e-scooter tag |
| Hamburg, way in `landuse=forest`/`natural=wood` | yes on tracks; pedelec notice | no, except own e-scooter tag |
| Montgó natural park | only `track` and roads, `path`/`footway` no | no except roads per 3.2 |
| Via Verda / Camí Natural Dénia | yes, max. 20 km/h | **no** |
| Marineta Cassiana | yes, pedestrian priority | push, until the signage has been checked on site |
| Marqués de Campo, Calle La Via (Dénia), only `highway=pedestrian` | push, except with a sign | push |
| Beach (`natural=beach`) | no | no |

### 3.5 Known limits

- **Inside/outside built-up areas** is not reliably in OSM. Proposal: derive the settlement area during the package build from `landuse=residential/commercial/retail/industrial`; in doubt “outside” (stricter for e-scooter ES). [A]
- **Travesía** has no widespread tag [?]; therefore block `primary/secondary` and everything with `ref` for e-scooter ES. That costs routes, but avoids the violation. [A]
- Signs on site always take precedence; a notice in the app is needed. [A]

## 4. Open

- German e-scooter temporarily in Spain: written information from the DGT (recognition agreement, tourists) and from the insurer.
- VMP on separated cycle paths in Dénia and on Vías Verdes outside Dénia.
- Forest acts of Niedersachsen/Schleswig-Holstein, by-laws of Dénia's neighbouring municipalities, PORN Montgó.

## Cross-check 2026-12-25

**Checked and confirmed (primary text, accessed 2026-12-25):**
1. Cut-over date 2027-03-01: Art. 5(2) of the amending ordinance (buzer.de) and BMV FAQ.
2. “Radverkehr frei” applies to e-scooters from then on: § 39(7a) StVO new; Z. 251/260 exempt eKF (Annex 2 Nos. 29, 34 new).
3. Today's rules eKFV §§ 10–12, pavement/pedestrian zone only with “eKF frei” (gesetze-im-internet.de, BMV FAQ).
4. Hamburg: GrAnlV § 1(3) Nos. 6/7 and LWaldG § 9, both in the current official version; park etiquette page on e-scooters.
5. Spain: RGC Art. 38.4, 50, 118, 152, 153, 155 in the version from 2026-10-01; lights during the day from 2027-10-01 (RD 518/2026).
6. RD 52/2026: in force 2026-01-30, older devices until 2027-01-22; Ley 5/2025: insurance obligation from 2026-01-02.
7. Dénia: by-law Art. 10.9, 10.10, 10 bis; still linked on the by-laws page on the day of access. Via Verda by-law Art. 4 and 8, beach by-law Art. 42.
8. PRUG Montgó Art. 45.4 and Decreto 91/2023 Art. 112–114 (wording).
9. OSM: `small_electric_vehicle` 5,916, `electric_scooter` 1,504 (Taginfo); Hamburg 7,500 `footway` + `bicycle=yes` (Overpass).

**Corrected or added:**
- The text from 2027 no longer rests only on the draft, but on the promulgated version.
- One-way street: the federal government's interpretation already speaks for “permitted” today; the app default stays cautious.
- A municipal e-scooter ban is possible already now, not only after a follow-up amendment.
- Advisory cycle lanes today fall under the compulsory use for e-scooters (BMV FAQ).
- German e-scooter in Spain: from “open” to “not permitted by the wording”.
- Cycle paths Spain: the admission addition is absent for pista-bici and senda ciclable; one-way reference Art. 155.2 added.
- Dénia: name overrides are unreliable (spelling, same name on main roads).
- Hamburg: 48 instead of 46 ways with `small_electric_vehicle` (area via ISO3166-2=DE-HH).
- Hamburg sources switched to landesrecht-hamburg.de.

**Not verifiable / not checked:**
- BGBl. 2026 I No. 32 in the original (recht.bund.de: HTTP 403); buzer.de is unofficial.
- Germany–Spain recognition agreement for e-scooters, exception for tourists.
- Follow-up amendment with the sign “Elektrokleinstfahrzeuge ausgenommen”: none found, absence is not proof.
- Whether the Dénia by-law has been amended since 2022: no indication found, BOP Alicante (provincial gazette) not searched.
- Whether the PRUG Montgó (2007) still applies unchanged; PORN still not read.
- WD expert report 7-090/21 and § 14 BWaldG were not checked again.
