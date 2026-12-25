# Auftrag: Umweg

Eine Android-App für den schöneren Weg, zu Fuß und mit Fahrrad oder E-Scooter. Kein Auto, kein Motorrad. Kein Prototyp.
Bereinigte Fassung des ursprünglichen Auftrags, ohne private Angaben.

## Entschieden vom Auftraggeber
- **Schönheit** wird automatisch von einer KI bewertet. Nur beim ersten Start gibt es ein paar Vorlieben. Keine Regler im Alltag.
- **Berechnung** auf dem Handy ohne Internet. Der eigene Server ergänzt nur lange Strecken.
- **Startregionen:** Dénia (Costa Blanca) und Hamburg. Beide müssen richtig gut funktionieren.
- **Code:** privates GitHub-Repo. Lizenz MITNC-1.0; Daten unter ODbL behalten ihre Lizenz.

## Kern
1. Ziel suchen oder auf der Karte wählen, schönste Route bekommen, Schritt für Schritt geführt werden (Karte, Sprache, Vibration, Neuberechnung, Bildschirm aus).
2. KI bewertet jeden Weg, berücksichtigt Vorlieben und lernt still dazu.
3. Alles offline, sobald eine Region geladen ist: Karte, Suche, Routing, Führung.
4. Durchgehend Material 3 Expressive.

## Besonderes, in dieser Reihenfolge
1. **Umweg mit Maß:** drei Karten „Schönste“, „Ausgewogen“, „Direkt“ mit Mehrzeit; optional „Ich muss um … da sein“.
2. **„Warum schön?“:** Erklärung nur aus echten Daten; Linie nach Schönheit gefärbt.
3. **Einfach raus:** Rundweg über 30 / 60 / 90 Minuten.
4. **Tageszeit zählt:** Sonnenstand offline; Schatten im Sommer, Sonnenuntergang am Aussichtspunkt, nachts beleuchtet und belebt.
5. **Handy in der Tasche:** Sprache und unterscheidbare Vibrationsmuster, Hinweis vor schönen Punkten.
6. **Lernen ohne Fragebogen:** Ein-Tipp-Rückmeldung, Abweichungen, Abbrüche; lokal und zurücksetzbar.
7. **Rückblick:** Karte, Höhepunkte, Strecke; lokal gespeichert.
8. **Teilen:** Link oder GPX, Start und Ziel kürzbar, kein Konto.
9. **Android-Extras:** Live-Benachrichtigung, Widget „Einfach raus“, `geo:`-Links.

Erst der Kern in hoher Qualität, dann die Liste von oben nach unten. Lieber weglassen als halbfertig; Fehlendes steht ehrlich im Bericht.

## Sicherheit geht vor Schönheit
- Nur erlaubte und passierbare Wege: Zugangsregeln, Privatwege, Treppen fürs Rad, Militär und Hafen, `sac_scale`, Autobahnen.
- E-Scooter als eigenes Profil nach den Regeln in Spanien und Deutschland, mit Quelle und Datum.
- Gefährliche Straßen ohne Geh- oder Radweg hart abwerten. Nachts keine abgelegenen Klippen- oder Bergwege.

## Server und Privatsphäre
- Server nur an `127.0.0.1` und im Tailnet. Öffentlich erst nach Zustimmung, dann mit Begrenzung der Anfragen.
- Der Server speichert keine Standorte und keine Routen. Die App sendet nur, wenn lokal nichts geht, und zeigt das an.
- Keine Tracker. Keine privaten Adressen im Repo; Testpunkte sind öffentliche Orte.

## Design
Federnde Bewegung, verwandelnde Formen, betonte Typografie, Button-Gruppen, schwebende Werkzeugleiste, wellige Fortschrittsanzeige, dynamische Farben. Kartenstil folgt dem Farbschema, hell und dunkel. Das Erscheinen der schönen Route ist ein besonderer Moment. Führung auf einen Blick lesbar, in der Sonne, mit einer Hand. Eigenes Icon mit Themed Icon. Barrierefrei (TalkBack, 200 % Schrift, reduzierte Bewegung, nie nur Farbe). Deutsch, Englisch, Spanisch.

## Fertig heißt
- **Routing:** Eigenschaftstests (nur erlaubte Wege, Budget eingehalten, auf kleinen Graphen gleich gut wie vollständige Suche). Je 200 Zufallspaare pro Region: direkte Route gegen einen etablierten Router verglichen, große Abweichungen erklärt.
- **Schönheit:** auf räumlich getrennten Testdaten gemessen und gegen eine einfache Regel verglichen. Ist die Regel besser, gilt die Regel. Mindestens 20 Routen je Region angesehen und beurteilt.
- **Führung:** verrauschte GPS-Spuren mit Abweichung, GPS-Ausfall, Anruf, Bildschirm aus, beendetem Prozess.
- **Tempo:** Ziel unter 2 s für 10 km auf dem Handy; gemessener Wert wird genannt. Akkuverbrauch gemessen.
- **Oberfläche:** jeder Bildschirm hell, dunkel, große Schrift, quer; auch Leer-, Lade- und Fehlerzustände.
- **Auslieferung:** signierte Release-APK auf dem Handy, offline geprüft. Schlüssel nur außerhalb des Repos.
- **Prüfung:** unabhängige Reviews für Korrektheit, Sicherheit/Privatsphäre und Design; bestätigte Fehler behoben.
- Keine Zahl ohne Messung.

## Erweiterung vom 25.12.2026 (geht dem Obigen vor)
- **Name Longcut**, Paket `io.github.norobb.longcut`. Hauptsprache Englisch, dazu de, es, ca, fr, it, pt, nl, pl, tr. International, nicht nur zwei Regionen.
- **Eigene Designsprache** „Fingerpost“ (`DESIGN-LANGUAGE.md`), auf Material 3 Expressive gebaut. Nichts darf generisch oder maschinell wirken.
- **Auto als vierte Art unterwegs:** schöne Fahrten mit Tempolimits, Einbahnen, Abbiegeverboten. Fahrrad ohne Motor.
- **Kein Server.** Alles rechnet auf dem Gerät. Regionspakete liegen als Downloads bei GitHub.
- **Erster Start:** Fragen, die den Geschmack wirklich treffen (Bildpaare statt Regler), danach ein Tutorial zum Mitmachen.
- **KI-Dienste freiwillig, mit eigenem Schlüssel:** Gemini, OpenAI, Anthropic und jeder OpenAI-kompatible Dienst. Wunsch in eigenen Worten wird zu einer Anfrage; Routenbeschreibung nur aus Routendaten. Ohne Schlüssel fehlt nichts vom Kern.
- **Website** auf GitHub Pages mit dem echten Rechenkern im Browser, **README** zum Anklicken, Logo und Marke.
- **Abschluss:** ein unabhängiger Agent benutzt App und Website wie ein normaler Mensch. Test im Emulator auf dem Laptop.

## Erweiterung vom 25.12.2026, abends (geht dem Obigen vor)
- **Karte aus dem Netz:** Die Karte kann beim Ansehen gestreamt werden, statt Speicher auf dem Handy zu belegen. Herunterladen für offline bleibt möglich. Anbieter noch offen, Recherche läuft.
- **Schöne Stimmen:** Sprachführung mit natürlicher Stimme, männlich und weiblich wählbar.
- **Klügere Ansagen:** Nicht immer den ganzen Straßennamen sagen. Name nur, wo er hilft (Auto in der Stadt, zu Fuß an bestimmten Stellen). Auf der Autobahn nur die Ausfahrtnummer.
- **Ansicht an der Abbiegung:** Nähert man sich mit dem Auto, wechselt die Karte in die Draufsicht und zoomt heran. Dazu 3D-Gebäude.
- **Das Beste der anderen:** gute Ideen aus Waze, Google Maps und Apple Karten übernehmen und verbinden, soweit sie ohne eigenen Server und ohne Tracking gehen.
- **Alles kostenlos:** Weder App noch Nutzer dürfen für etwas zahlen müssen. Eigene API-Schlüssel sind in Ordnung, wenn die Einführung Schritt für Schritt zeigt, wie jeder einen kostenlosen bekommt; überspringen geht immer.

## Erweiterung vom 25.12.2026, 18:30 Uhr (geht dem Obigen vor)
- **Wirklich der schönste Weg:** „Schönste“ darf spürbar länger sein und muss sichtbar anders verlaufen. Prüfstein Castell de Dénia: am Meer entlang, nicht an der Straße.
- **Geschäfte:** Läden, Lokale und Dienste aus OpenStreetMap suchen, auf der Karte antippen, Öffnungszeiten sehen, hinführen lassen. Offline.
- **Verkehr, Baustellen, Sperrungen:** aus freien, amtlichen Quellen direkt vom Handy, nur wenn eingeschaltet. Die Route weicht Sperrungen aus und rechnet Staus ein. Wo es keine Quelle gibt, sagt die App das; ein eigener kostenloser Schlüssel (z. B. TomTom) füllt Lücken.
- **Blitzer:** feste Blitzer im Regionspaket, Warnung mit Abstand, erlaubtem und gefahrenem Tempo wie bei bekannten Blitzer-Apps. Rechtslage je Land beachten: ab Werk aus, wo es Fahrenden verboten ist, mit klarer Erklärung.
- **Android Auto.**
- **Symbol** auch in runder Maske ausgewogen; Zeichen noch einmal überarbeiten.
- **Website** schöner und zum Anfassen, im Geist der Hauptwebsite. Die Karte ist sofort da, ohne Ladeknopf, mit New York.
- Fertiger Quellstand kommt nach `~/Projects`, Builds und Daten bleiben unter `~/build`.

Festlegungen dazu:
- Blitzer stehen als eigener Abschnitt in `graph.bin`. Läden stehen in `search.bin`.
- Verkehrsmeldungen gehen als Liste in die Routenanfrage: `live: [{line: [[lat, lon], …], closed: bool, delay_s: f64}]`. Der Kern ordnet sie den Kanten zu; die App holt sie nur.
- OSM-Werte und Rasterwerte bleiben in einer Datei. Jede Quelle steht mit Lizenz im Paket. Höhen aus OSM werden nicht mit dem Höhenmodell gemischt.
