# Roadmap

Checkliste für den Ausbau der App (Stand wird mit jedem Push nachgezogen). Die App zeigt nur, was
der Wetterserver liefert; Beispieldaten für `-mock` kommen aus `wetter-mcp/web/fixtures`
(`python scripts/make_mocks.py <wetter-mcp>`, danach Datenschutz-Prüfung mit
`privacy_problems()` aus `web/scripts/record_fixtures.py`).

## Erledigt

- [x] Grundgerüst: aktuelle Temperatur (eigener Sensor > DWD-Station > Modell), 24 Stunden, 16 Tage
- [x] Tab-Leiste: Wetter, Radar, Bericht, Mehr (Startargumente `-tab <name>`, `-screen <name>`)
- [x] Startseite: Banner mit amtlicher DWD-Warnung (`weather_alerts`), Blatt mit allen Warnungen
- [x] Startseite: Regen in den nächsten 2 Stunden (`rain_nowcast`, Satz + 5-Minuten-Balken)
- [x] Mehr → Warnungen (Liste aller Warnungen und Vorabinformationen)
- [x] Letzte Antwort je Pfad im Cache, offline mit „Gespeicherter Stand“
- [x] Radar-Tab: `/api/v1/radar/bilder` (RLE-Klassen) als MapKit-Overlay, Abspielen/Regler,
      „Radar HH:MM“ / „Prognose HH:MM“, Legende in mm/h, 1-km-Kreis am Standort, Ringe 25/50/100 km,
      Umkreis-Satz und Kennzahlen des gezeigten Bilds (`-tab radar`, `-radarFrame N`)
- [x] Bericht-Tab: `/api/v1/wetterbericht?art=heute|wochenende|woche` mit Segmenten, Abschnitts-Chips,
      Kennzahlen, Temperaturkurve, DWD-Zitaten, Warum-Fragen, Fachteil und Stundentabelle;
      Links des Berichts öffnen die passenden App-Seiten (`-tab bericht -option woche`)
- [x] Widgets (WidgetKit-Extension, ohne App Group): klein, mittel, Sperrbildschirm rechteckig,
      rund und einzeilig; Aktualisierung alle 20 Minuten, Vorschau unter Mehr → Widgets (`-screen widgets`)
- [x] Mehr → Warnungen & Gefahren: amtliche Warnungen plus Gefahren-Zeitleiste (`/gefahren/matrix`)
- [x] Mehr → Messwerte: `/messwerte/verlauf?stunden=24|48|72`, heute bisher, Diagramme je Größe, Stationen
- [x] Mehr → Meteogramm: `/meteogramm/modell?modell=icon_d2|arome|ecmwf|gfs`, gestapelte Diagramme
      auf einer Zeitachse mit Nachtschattierung und Wettersymbolen
- [x] Mehr → Modellvergleich (`/modelle/stunden`): Kurven je Modell (abschaltbar), Spanne, Tageswerte
- [x] Mehr → Ensembles: Temperaturfahnen ECMWF/GEFS, Regenrisiko ICON-D2-EPS, Sicherheit je Tag
- [x] Mehr → Trend (`weather_trend`): Tag 8–16, Blöcke, Wochen 2–6
- [x] Mehr → Großwetterlage (`large_scale` + `/grosswetterlage/katalog`): GWL, Ensemble-Lagen, Regime,
      Polarwirbel mit Vorhersage, AO/NAO
- [x] Mehr → Profil (`/profil/sonde`): Temperatur/Taupunkt über der Höhe, Inversionen, Kennwerte, Vergleich ICON-D2
- [x] Mehr → Modellgüte (`/verifikation/auswertung?tage=7|30|90`): Aussagen, Fehler je Modell und Größe
- [x] Mehr → Status (`/status/uebersicht`): Ampel, Kontingent, Quellen, geplante Abrufe
- [x] Profil: Höhenschnitt `/profil/schnitt?modell=icon_d2|ecmwf` (Temperatur über Zeit und Höhe,
      0-°C-Grenze, Grenzschicht, Wolkenbasis), `-screen profil -option icon_d2`
- [x] Startseite: „Jetzt im Detail“ (Wind, Feuchte, Taupunkt, Druck, Wolken, Sicht, Regen, Sonne),
      Umkreis-Satz aus `/radar/umkreis`, Wetterbericht-Anriss, Tagesdetail per Tipp (`-showDay JJJJ-MM-TT`)
- [x] Feinschliff: Pull to refresh auf allen Listen-Seiten (Radar: Knopf + alle 5 Minuten), Haptik
      (Aktualisierung, Tabwechsel, Abspielen), leere Zustände, „kein Niederschlag“ in trockenen Diagrammen,
      VoiceOver-Texte für Stunden, Tage, Diagramme und Karte, Offline-Speicher in den Einstellungen
- [x] Radar: Bilder direkt aus den Lauflängen gemalt (nur nasse Pixel), Apple-Karten-Logo bleibt sichtbar,
      Tipp auf die Karte zeigt die Regenrate an der Stelle (Klasse des gezeigten Bilds) und die Entfernung
- [x] Widgets: Tipp öffnet Warnungen (bei Warnung), Radar (bei Regen) oder die Startseite
      (URL-Schema `spexardwetter://<tab oder seite>`); Messzeit im mittleren Widget
- [x] Zweites Widget „Regen in 2 Stunden“ (mittel und Sperrbildschirm): Nowcast-Satz und 5-Minuten-Balken
- [x] Großes Widget (aktuell, nächste Stunden, 6 Tage mit Temperaturbalken); rundes Sperrbildschirm-Widget
      als Skala zwischen Tiefst- und Höchstwert von heute

- [x] Startseite verlinkt weiter: aktuelle Werte → Messwerte, 24 Stunden → Meteogramm, Tage → Trend;
      Mehr-Liste nach Themen gegliedert

- [x] Offline: gespeicherte Antworten erscheinen sofort beim Start (mit ihrem Stand), der Server wird
      danach gefragt; abgelaufene Warnungen aus dem Speicher zeigen kein Banner; Widget-Galerie mit Platzhalter
- [x] Bericht teilen (Text), Gefahren-Zeitleiste ohne Stundenfugen
- [x] 24-Stunden-Leiste: Umschalter Regen (Risiko + Menge) / Wind (Richtungspfeil, Stärke, Böen),
      Sonnenauf- und -untergang zwischen den Stunden

- [x] Radar → „Radar am Standort“ (`rain_nowcast?detail=full`): Standort, ±1 km, ±3 km, Regenphasen,
      Radar gegen ICON-D2 je 15 Minuten (`-tab radar -radarPoint`)
- [x] CI: neuere Pushes ersetzen laufende Builds (concurrency)

- [x] Widget „Verlauf & Live“ (mittel, groß): Messwerte jetzt (Temperatur Sensor > Station > Modell mit
      Quelle und Zeit, Taupunkt, Feuchte, Wind mit Richtung, Böen, Luftdruck, Regen der letzten Stunde,
      Stationen) und 3-Stunden-Spalten aus `/vorhersage/stunden`: Symbol mit Nachtvariante,
      Temperaturkurve, Regen, Wind- und Böenzeile in Beaufort-Farben, Richtungspfeile, dunkle Nachtspalten,
      Wochentag beim Tageswechsel; Tipp öffnet das Meteogramm. Groß: höhere Kurve, Regenzeile immer
      sichtbar (0 = trocken), Regenrisiko-Zeile, Legende passend zu den Zeilen

- [x] `mock_hours` aus dem vollen Fixture `vorhersage__stunden` (Taupunkt, Bewölkung, Modellspanne,
      Sonnenminuten, Basis kurzfrist/global); Verlauf-Widget mit gestrichelter Taupunktlinie und
      Wolkenzeile (groß), Regen/Böen der Spalte = die 3 Stunden danach (Werte gelten für die Stunde davor);
      24-Stunden-Leiste mit Modus „Luft“ (Taupunkt, Bewölkung), Tagesdetail mit Taupunkt und Bewölkung

- [x] Regen-Testszenario nur für Screenshots: `-mock -scenario regen` liest
      `mock_*_szenario_regen.json` (ausgedachte Werte aus `scripts/make_rain_scenario.py`: Regenband im
      Radar, nasser Nowcast, nasse Abendstunden); ohne `-mock` nie benutzt

- [x] Mehr → Karten (`/api/v1/karten` + `/karten/bild`): eigene ICON-D2-Karten für NRW als MapKit-Bild,
      Ebenen-Chips (Niederschlag 1 h / 3 h / seit Laufbeginn als eine Wahl), Zeitregler mit Abspielen,
      Lauf und Gültigkeitszeit, Legende mit den Stufen des Servers, Wert am Standort und höchster Wert im
      Ausschnitt, Tipp auf die Karte nennt die Farbstufe; Knopf im Radar-Tab. Beispieldaten aus einem echten
      Lauf (18 UTC vom 6.11., +0 bis +12 h) mit `scripts/make_map_mocks.py` (`-screen karten -option boeen -mapFrame 1`);
      Satz je Ebene, Orte und Marker (▲/▼) des größten und kleinsten Werts aus dem Katalog
- [x] Lernen: Texte aus `/api/v1/glossar` (mitgelieferte Kopie `Resources/glossar.json` für offline), kleiner
      (i)-Knopf an den Profi-Werten (Startseite, Profil, Großwetterlage, Messwerte, Ensembles, Trend, Modellgüte,
      Modellvergleich, Gefahren, Karten), Hinweise „Was heißt das jetzt“ aus `/api/v1/glossar/hinweise` direkt am
      Wert und nur, wenn der Server einen Wert auffällig findet (Schwellen nur auf dem Server); Startseite
      „Gerade auffällig“ mit Sprung zur passenden Seite; Mehr → Lexikon mit Suche (`-screen lexikon -entry cape`)

- [x] Verlauf-Widget: das Spalten-Symbol beschreibt dieselben 3 Stunden wie die Regenzeile (Nebel, Regen,
      Schnee oder Gewitter einer dieser Stunden gewinnt, sonst die mittlere Stunde)

- [x] Hinweise auch an den Meteogramm-Diagrammen (Temperatur: Frost, Bodenfrost, Glätte, Nebel; Wind: Böen, LLJ;
      Wolken: Inversion; Druck: Drucktendenz; CAPE: CAPE, LI), im Tagesdetail (Hinweise, deren `wann` den Tag nennt,
      ohne Großwetterlage), beim Trend (Polarwirbel, NAO, AO) und auf den Karten (Glossar-Ids der Ebene aus dem Katalog);
      großes Widget mit einer Hinweis-Zeile (stärkere zuerst, „+N“ für weitere), Vorschau `-screen widgets -option gross`
- [x] Mehr → Historie (`/api/v1/historie?zeitraum=tage|wochen|monate|jahre`): heute bisher im Garten, Satz zur
      Abweichung vom Normal, Tiefst-bis-Höchst-Balken mit dem Normal 1991–2020 dahinter, Zeitraum-Liste mit Mittel,
      Abweichung und Kenntagen, Rekorde Garten und Station, DWD-Station mit Niederschlag, Böe, Schnee, Bodenfrost,
      Garten gegen Station. Beispieldaten aus dem Endpunkt-Code von v2 (53507af) mit den echten Stundenwerten des
      Gartensensors seit 31.10. und den echten DWD-KL-Zips (`-screen historie -option monate`); Kenntage als
      Lexikon-Chips
- [x] Regen-Szenario auch in Meteogramm (alle vier Modelle), Modellvergleich (`-option precip`) und Regen-Ensemble
      (ICON-D2-EPS, `-screen ensembles -option regen`): dieselben ausgedachten Abendstunden, je Modell anders stark
- [x] Modellvergleich: (i) je Größe und Hinweise am Diagramm (Frost, LLJ, Böen, Inversion/Nebel); Hinweise unter
      Diagrammen zweizeilig, Tipp zeigt den ganzen Text

- [x] PR #1 gemergt (fd16a0a, Build 33 = IPA „latest“); Screenshots von Historie, Regen-Szenario und
      Historie-Widget angesehen

### Nacht 19./20.11.

- [x] Durchsicht der Screenshots von Build 44 (c0e4966): Knopf zur Kurzbefehle-App hieß „SpexardWetter-Kurzbefehle“
      (`CFBundleName` jetzt „Spexard Wetter“; ob der System-Knopf ihn nimmt, zeigt `siri-unten` des nächsten Builds); Zahl und Einheit bleiben in Server- und DWD-Texten zusammen („−0,1 °C“,
      „95 km/h“: Hinweise, Warnungen, Radar-Satz); Schadstoffnamen der Luftqualität werden kleiner statt abgeschnitten
      („Stickstoffdioxid“); Sonnenbogen nennt den Höchststand mit derselben Stelle wie darunter (18,6°); Messwert-Widget
      rund: „77 %“ in einer Zeile, rechteckig/einzeilig „Pollen: keine“; Trend „Tag 8–10“ und „Δ 1,8 K“
- [x] Live-Antworten des Pi (2.0.0.dev7) mit den Beispieldaten verglichen: `/api/v1/umwelt`, `/api/v1/ort`,
      `/api/v1/orte/suche` haben dieselbe Form, soweit die Felder gefüllt waren (`hinweise` und `warnungen` waren leer,
      `source_errors` fehlte); zusätzlich liefert der Server `how_to_read`, `location.lat/lon` und `sources` (in den
      Beispieldaten entfernt, die App liest sie nicht). Keine Änderung am Dekodieren nötig
- [x] Feinschliff Historie: Balken von kalt (unten) nach warm (oben) eingefärbt, Legende passend dazu; bei wenigen
      Zeiträumen (2 Monate, 3 Jahre) schmale Balken und jede Beschriftung mittig unter dem Balken („Okt“ fehlte);
      „Was heißt das jetzt“ unter „Heute bisher“ nur noch für Hinweise, die heute betreffen
- [x] Historie-Widget mittel: größere Werte, Monat mit Mittel und Normal („Ø 7,1°, Normal 8,0° (−0,9 K)“)
- [x] Lexikon: Titel nur der Kurzname („CAPE“), der ganze Begriff steht als Überschrift im Text
- [x] Diagramme: keine Punktreihe mehr auf der Nulllinie (Modellvergleich „höchster“, Regen-Ensemble
      „stärkster Lauf“, Böen); Punkt-Reihen in der Legende als Punkt
- [x] CI: Aufwärm-Start vor dem ersten Screenshot (Systemmitteilung verdeckte die Warnung)
- [x] Siri & Kurzbefehle (App Intents, ohne Entwicklerkonto): „Spexard Wetter Garten“ (Gartensensor jetzt, heute
      Tiefst/Höchst), „… Regen“ (Nowcast-Satz), „… Warnungen“ (DWD, Stufe, bis wann), „Wie ist das Wetter bei Spexard
      Wetter?“; Antworten mit Stand, offline mit Hinweis; als Aktionen in der Kurzbefehle-App mit Text als Ergebnis;
      Mehr → Siri & Kurzbefehle zeigt Sätze und aktuelle Antworten (`-screen siri`); Entwicklungssprache Deutsch;
      CI schreibt die erkannten Sätze nach `build-appintents.log`
- [x] Interaktive Widgets: Uhrzeit in Mittel/Groß, „Verlauf & Live“ und Historie ist ein Knopf zum Neuladen
- [x] Messwerte: Diagramme fehlten (die Schlüssel der Stationsreihen kommen je nach iOS-Version mit oder ohne
      Umbenennung an); jetzt werden beide Schreibweisen gesucht
- [x] Startseiten-Karte Umwelt mit Biowetter der nächsten Tageshälfte (stärkste Stufe, in wie vielen der sechs Bereiche)
      und Tageslänge (`-scrollUmwelt`); andere Orte zeigen die Frost- und Böen-Hinweise des Servers (`hinweise` von `/ort`),
      den nächsten Regen in Worten (Regel der Webseite) und den Radar-Nowcast am Ort (`nowcast`, Satz wie zu Hause;
      Screenshot `ort`);
      Orte-Knopf ohne eigene Kapsel (das Glas der Leiste reicht); Testszenario `belastung` auch mit „hoher Gefährdung“
      im Biowetter samt Hinweis (`belastung-biowetter`)
- [x] Umwelt: Biowetter des DWD (Gefahrenindizes für Wetterfühlige, NRW) je Tageshälfte als Chips, sechs Formkreise
      mit Farbe der Stufe und dem Wortlaut des DWD, thermische Belastung, Empfehlungen, Hinweis bei „hoher Gefährdung“;
      Sonnenbogen sagt nachts, wann die Sonne aufgeht; Beispieldaten und Lexikon von v2 (9da6d34)
- [x] Widget „Ort nach Wahl“ (neue Art `SpexardOrt`, App-Intent-Parameter `PlaceEntity` mit der Ortssuche des Servers
      im Widget-Editor; Ort, Breite/Länge mit 2 Stellen und Region stecken in der Id, daher ohne App Group):
      klein, mittel (5 Stunden im 3-Stunden-Takt), Sperrbildschirm; Modellwert jetzt, Max/Min, erste Warnung der Gemeinde;
      stündlich neu; Vorschau unter Mehr → Widgets mit dem ersten Ort aus „Meine Orte“ (`-screen widgets -option ort`)
- [x] Widget „Messwert“ auch mit Luftqualität (UBA-Index), Pollen heute (stärkste Art und weitere), UV-Index heute
      (und morgen) und Mond (Beleuchtung, Phase) aus `/api/v1/umwelt`; Siri „Spexard Wetter Pollen“ / „Wie ist die Luft
      bei Spexard Wetter?“ sagt Luft, Pollen, UV, Sonne und Mond; bei altem Server sagt Siri, dass er ein Update braucht
- [x] Andere Orte (`/api/v1/orte/suche`, `/api/v1/ort`): Knopf „Orte“ oben links im Wetter-Tab, Liste mit Heimat,
      „Meine Orte“ (nur UserDefaults, Wischen zum Löschen) und Suche erst beim Absenden (Stern = merken); ein gewählter
      Ort ersetzt den Wetter-Tab durch die Lite-Ansicht: Modellwert der laufenden Stunde (ausdrücklich keine Messung,
      mit Modellhöhe), Warnungen der Gemeinde (DWD via Bright Sky), 48 Stunden (Regen/Wind), 16 Tage, „Zurück zu Spexard“;
      Widgets und Siri bleiben bei Spexard; Beispieldaten aus den echten Fixtures (Bad Salzuflen), `-place`, `-placeSearch`
- [x] Umwelt & Himmel (`/api/v1/umwelt`, Mehr → Umwelt & Himmel und Karte auf der Startseite): Sonne mit Tagesbogen,
      Tageslänge und Änderung zu gestern, bürgerlicher Dämmerung, Höchststand und 7 Tagen; Mond mit Phase (Symbol),
      Beleuchtung, Alter, Auf-/Untergang in Zeitfolge und nächsten Hauptphasen; Luftqualität (UBA-Index in UBA-Farben,
      Schadstoffe mit Klasse, 24-Stunden-Diagramm); Pollenflug (nur fliegende Arten als Tabelle heute/morgen/Tag 3,
      sonst „keine Belastung“) und UV-Index (WHO-Farben); Hinweise des Servers direkt an der Karte; Lexikon-Knöpfe
      (`pollenflug`, `uv_index`, `luftqualitaet`, `feinstaub`, `ozon`, `stickstoffdioxid`, `tageslaenge`, `daemmerung`,
      `sonnenhoehe`, `mondphase`); „Gerade auffällig“ springt zu Umwelt; Beispieldaten aus dem echten Endpunkt-Code
      (`mock_umwelt`), Testszenario `-scenario belastung` mit ausgedachten Werten
- [x] Neues Widget „Messwert“ (einstellbar per App Intent, neue Art `SpexardMesswert`): klein, Sperrbildschirm rund,
      rechteckig und einzeilig; Wert der DWD-Station (Böen: stärkste der letzten Stunde), Station, Uhrzeit, Modellwert
      ICON-D2 daneben, Zusatz (Taupunkt: Spread, Wind/Böen: Richtung und Beaufort); Vorschau `-screen widgets -option messwert`
- [x] Nachtarbeit 22./23.12.2026, Bestand der App:
  - [x] Antworten des aktuellen Servers: Beispieldaten erneuert, Historie liest `sensor_unplausibel` und lässt solche Tage
        aus Rekorden und Diagrammen; `scripts/decode-check` liest vor jedem Bau alle Beispielantworten mit den Typen der App
        und prüft Regeln ohne Oberfläche (Tagesteile, laufende Warnungen, Ende des Radars, Texte)
  - [x] Fehlertexte sagen, warum ein gespeicherter Stand da steht (offline, Server ausgelastet, Serverfehler, nicht lesbar);
        nach einem Wechsel der Auswahl bleibt nie der Wert der alten Auswahl stehen; offene Seiten laden bei Rückkehr neu
  - [x] Tageslook mit genügend Kontrast, Schrift auf Farbplaketten (Luft, Pollen, UV) dunkel oder weiß je nach Farbe
  - [x] Diagramme: Werte unter dem Finger mit Ablesezeile und leichtem Tick, gemeinsame Zeit für alle Diagramme einer Seite,
        auch in Ensemblefahne, Trend, Historie, Polarwirbel und Bericht
  - [x] Startseite: Tage aus den Leitwerten des Servers (`tage`), 7 Tage und „Alle 16 Tage“, Regenkarte einzeilig bei
        Trockenheit, 48 Stunden mit durchgehender Temperaturlinie, „Kurze Startseite“ in den Einstellungen,
        Tag als Bild teilen; Tagesansicht mit Nacht, Vormittag, Nachmittag und Abend (zusammen der ganze Tag, danach
        „Nacht zu Do“) und Knöpfen zum Tag davor und danach
  - [x] Umwelt: Luft der nächsten Tage mit Saharastaub (`luft_vorhersage`); Historie: Sätze des Servers zu Starkregen,
        Sonne und Heizen, laufender Monat mit „bis 03.11.“
  - [x] Warnungen: Abgelaufenes fällt weg, aus gespeicherten Antworten wird keine Entwarnung; Warnungen, die nur anderswo
        im Kreis gelten (`/api/v1/gefahren/kreis`)
  - [x] Widgets rücken zwischen zwei Abrufen stündlich weiter; neues Widget „Wetterbericht“ (mittel, groß, Sperrbildschirm)
  - [x] Siri liest den Wetterbericht vor und beantwortet „morgen“; Lautsprecher-Knopf im Bericht liest den ganzen Text vor
  - [x] Vertikalschnitt mit unterscheidbaren Linien, Großwetterlage ohne Kürzel zeigt die Zeile des DWD, Lexikon mit 70 Einträgen
  - [x] Gespeicherte Antworten: abgelaufene Warnungen heißen „inzwischen abgelaufen“ statt „gab es keine“, auch bei anderen
        Orten keine Entwarnung; das Ort-Widget rückt stündlich weiter; ein ausgefallener Teil der Startseite wird allein
        und immer seltener nachgefragt, eine korrigierte Server-Adresse gilt sofort
  - [x] Regenmenge eines Tages auch ohne Regenwahrscheinlichkeit (letzte Tage, kleine Mengen) in Liste, Tag, Bild und Siri
  - [x] CI: Test-Builds haben keine eingebaute Server-Adresse
  - [x] CI: Startargumente `-time <ISO>`, `-finger <ISO>`, `-einfach`, `-tagBild`, `-einstellungen`, Szenarien `sensor` und `uebergang`, Bilder mit großer Schrift

### Nacht 22./23.12.

- [x] Startseite geordnet: Glätte und Regen oben, dann Stunden, Tage und Bericht, danach was auffällt, die Werte von jetzt,
      die beste Zeit, Weihnachten und Umwelt; jede Aussage nur einmal (Glätte steht bei der amtlichen Warnung, sonst in der Zeile
      zur Straße, sonst als Hinweis: `GlossaryNotes.once`)
- [x] Neue Seiten wie die alten: Farben am Tag, neu laden beim Zurückkehren, Grund für einen gespeicherten Stand; fehlt ein
      Kartenbild, steht dort warum, mit „Noch einmal“
- [x] Siri: Glätte auf der Straße, Regenmenge und Rennrad (damit sind die zehn möglichen Sätze belegt); die Suche des iPhones
      findet die Seiten auch unter „Glätte“, „Pollen“, „Isobaren“ und ähnlichen Wörtern
- [x] Warnungen & Gefahren: Chancen für Böen und Regen, tiefster Wert am Boden und Sonne für drei Tage (`/tools/local_hazards`)
- [x] Diagramme im Querformat: Knopf neben der Einheit, das Bild wird gedreht, nicht die App (geht auch mit gesperrter Drehung;
      `-quer <Titel>`)
- [x] Widget „Regenmenge“ (klein, mittel, Sperrbildschirm): gefallen und üblich in 7 und 30 Tagen (`-screen widgets -option regen`)
- [x] Prüfung ohne Simulator: jede Beispielantwort hat ihren Typ (fehlt er, bricht die CI ab), dazu Regeln für Glätte,
      Rennrad, Siri-Sätze, Stationsnamen und die Beispielbilder
- [x] Alle Karten hängen zusammen: Knopf „Karten“ im Radar-Tab und Tipp auf den Titel jeder Kartenseite öffnen die anderen
      (Regenradar, Regenmenge, Satellit, Messwertkarte, Modellkarten, Wetterkarte Europa)
- [x] Mehr → Regenmenge (`/api/v1/regenmenge`, `/regenmenge/bild`, `/regenmenge/ort`): gefallener Regen in 1 h, 24 h, 7 und
      30 Tagen auf der NRW-Karte, Summen an der getippten Stelle, üblicher Wert 1991 bis 2020 mit Anteil, Radar neben dem
      Regenmesser (`-screen regenmenge -option 30d -mapPoint 51.30,7.00`)
- [x] Mehr → Satellit (`/api/v1/satellit`): Meteosat-Bild mit Film der letzten Stunden, nachts das Nebelbild mit Farben
      (`-screen satellit -option nebel -scenario nacht`)
- [x] Mehr → Messwertkarte (`/api/v1/messkarte`): rund 290 DWD-Stationen, neun Größen, Ranglisten, Blatt je Station mit
      allen Werten, Liste aller Stationen mit Suche (`-screen messkarte -option wind`, `-station <id>`)
- [x] Mehr → Wetterkarte Europa (`/api/v1/druckkarte`): Isobaren, Hochs und Tiefs, Höhe der 500-hPa-Fläche und Weg der Luft
      für fünf Tage, mit zwei Fingern größer (`-screen wetterkarte -mapFrame 2 -mapZoom 2`)
- [x] Mehr → Straße & Winter (`/api/v1/strasse`, `/api/v1/winter`): Fahrbahntemperatur und Zustand je Station für 48 Stunden,
      Schneehöhe, weiße Weihnacht; auf der Startseite eine Zeile bei Glätte oder Frost auf der Straße und vom 1. bis 26.12.
      die Weihnachtskarte, bei den Warnungen der Satz zur Straße (`-scenario glaette`)
- [x] Mehr → Lauf für Lauf (`/api/v1/modelle/laeufe`, `/api/v1/modelle/ki`): die letzten fünf Läufe von ECMWF, GFS und ICON je
      Tag, größter Sprung umrandet; darunter das KI-Modell AIFS neben ECMWF
- [x] Live-Aktivität „Regen im Blick“ (`Shared/RainActivity.swift`, ohne Push): Start auf der Regenkarte, unter „Radar am
      Standort“ oder als Aktion der Kurzbefehle-App; Countdown, 5-Minuten-Balken, Zeit des Radarbilds, „Neu laden“ ohne die
      App zu öffnen; nach 45 Minuten „veraltet“ (`-scenario regen -rainActivity`)
- [x] Startseite: Rennrad-Fenster heute und morgen (`weather_briefing`), Tipp öffnet beide Tage mit Einschränkungen,
      Auffälligkeiten und der Einschätzung des DWD (`-scrollTo rennrad`, `-showBriefing`)
- [x] Orte → „Mein Standort“: einmal fragen, ungefähre Stelle, zwei Nachkommastellen, nichts speichern (`-myLocation`; weder
      im Speicher der App noch in dem des Systems)
- [x] Knopf „Regen in 2 Stunden“ fürs Kontrollzentrum (iOS 18), Tipp öffnet das Regenradar; beim Öffnen der App und mit
      „Widgets aktualisieren“ fragt er neu
- [x] Profil → Skew-T & Hodograph (`/profil/sonde`): Temperatur und Taupunkt der Sonde schräg über dem Druck, Weg der
      Bodenluft mit Auftriebsfläche, Adiabaten vom Server, Windfiedern; Tipp zeigt die Werte einer Schicht
      (`-screen skewt -option 850`, Hodograph mit `-scrollBottom`)
- [x] Mehr → DWD-Berichte (`weather_alerts?detail=full`): Synoptische Übersicht Kurzfrist und Mittelfrist, Bericht für NRW
      im Wortlaut, auch von der Großwetterlage aus (`-screen dwdberichte -option nrw`); alle Kapitel des Berichts, auch solche
      mit neuer Überschrift, Sturm, Schnee und Glätte schon aufgeklappt (`-option mittelfrist -scrollBottom`)
- [x] Fällt eine Quelle aus, sagen Straße & Winter, Regenmenge, Lauf für Lauf, DWD-Berichte, Satellit, Messwertkarte,
      Wetterkarte und das Rennrad-Blatt, welche und warum (`UI/SourceProblemsView.swift`, `-scenario ausfall`);
      das Rennrad-Fenster nennt seine Tage nach dem Datum und zeigt einen gespeicherten Stand als solchen
      (`-offline 17 -time 2026-11-05T10:30+01:00`)
- [x] Suche des iPhones findet alle Seiten und die Lexikon-Begriffe (`App/SpotlightIndex.swift`)
- [x] Beispieldaten dazu aus den Fixtures der Webseite: `python scripts/make_page_mocks.py <wetter-mcp>`
- [x] Mehr → Beste Zeit (`/api/v1/beste-zeit`): Spaziergang, Rennrad, Laufen, Wäsche und Sterne mit Zeit, Begründung, weiteren
      Zeiten und den Grenzen dahinter; die Karte der Startseite nimmt dieselbe Antwort, das Blatt „Was heute und morgen
      auffällt“ hängt jetzt an der Rennrad-Karte dort (`-screen bestezeit -showBriefing`)
- [x] Mehr → Boden und Wasser (`/api/v1/boden`): Gießen, Frost im Boden, Bodentemperatur in fünf Tiefen, Verlauf seit 1. Januar
      für Sand und Lehm, Vorschau auf sieben Tage, vier Pegel mit Wochenkurve (`-screen boden -scenario frost|trocken`)
- [x] Mehr → Zugweg (`/api/v1/zugweg`): Apple-Karte mit dem Weg der Luft in drei Höhen, Regler und Tipp für die Stunde der
      Ankunft, Kreis der Unsicherheit, Regen auf dem Weg, Herkunft der Luftmasse; freundlicher Hinweis, solange der Server die
      Seite nicht kennt (`-screen zugweg -option fehlt`) oder noch rechnet (`-scenario leer`); ohne Verbindung mit Tag und
      Uhrzeit des Abrufs statt „jetzt“, angekommene Luft fällt weg (`-time 2026-11-05T10:30+01:00 -offline 17`)
- [x] Mehr → Einordnung (`/api/v1/klima`), auch oben in der Historie: Tag, zwölf Monate, Monat und Klimastreifen
- [x] Messwerte: Vergleich mit gestern um dieselbe Stunde an derselben Station (`Data/Models+Yesterday.swift`)
- [x] Zeitachse der Diagramme an einer Stelle (`ChartAxes.times`): keine angeschnittene Stunde am rechten Rand; im Januar
      stehen unter den Verläufen seit Neujahr Tage statt Monate; am Rand der Zugweg-Karte keine halbe Uhrzeit

## Als Nächstes

- [ ] `API_BASE_URL` als Repository-Secret statt als Variable ablegen (der Build nimmt das Secret zuerst)
- [ ] „Mein Standort“ und den Knopf im Kontrollzentrum auf dem Gerät prüfen
- [ ] „Regen im Blick“ auf dem Gerät prüfen (Sperrbildschirm, Dynamic Island, „Neu laden“, Aktion in einer Automation)
- [ ] Neue Karten und Straße & Winter auf dem Gerät prüfen (Tippen auf Stationen, Zoomen der Wetterkarte, Film des
      Satelliten im Mobilfunk: je Bild etwa 75 KB)

- [ ] Widget „Historie Garten“ (klein, mittel, Sperrbildschirm; `/api/v1/historie?zeitraum=monate`, alle 30 Minuten)
      auf dem Gerät prüfen
- [ ] Historie: sobald der Pi `/api/v1/historie` hat, die echte Antwort mit den Beispieldaten vergleichen;
      Historie-Widget ist da (siehe oben)
- [ ] Andere Orte auf dem Gerät prüfen (der Pi hat `/api/v1/ort` seit 2.0.0.dev7; Tageskontingent 25 Orte; 503-Text erscheint in der Liste)
- [ ] Widget „Ort nach Wahl“ auf dem Gerät prüfen (Suche im Widget-Editor ab 3 Buchstaben, sucht beim Tippen; der Server
      erlaubt 60 Suchen je Tag und Besucher; Aktualisierung stündlich)
- [ ] Umwelt & Himmel auf dem Gerät prüfen (der Pi hat `/api/v1/umwelt` seit 2.0.0.dev7, Form wie die Beispieldaten);
      das mitgelieferte Lexikon hat die neuen Einträge
- [ ] Zugweg auf dem Gerät prüfen: Regler ziehen, Film, Tipp auf einen Punkt der Karte; Boden und Einordnung mit dem Finger
- [ ] Zugweg-Karte: Liegt die gewählte Stunde knapp östlich, verdeckt ihr Punkt den Namen „Spexard“
- [ ] Querformat auch für die eigenen Diagramme (Boden, Pegel, Einordnung, Straße, Trend, Historie, Polarwirbel, Skew-T)
- [ ] Lexikon: zwei (i)-Knöpfe nebeneinander bei Ensembles und
      Modellgüte (gewollt: zwei Begriffe), evtl. als ein Knopf mit Auswahl
- [ ] Auf dem Gerät prüfen, was der Simulator nicht zeigt: Tick und Ablesezeile unter dem Finger, Rasten der Stundenleiste,
      „Tag als Bild teilen“, Widget „Wetterbericht“, Siri „morgen“ und „Wetterbericht“
- [ ] Widgets auf einem echten Gerät prüfen (Platzbedarf, Aktualisierung, Tippziele, Neuladen-Knopf)
- [ ] Widget „Messwert“ auf dem Gerät prüfen (Einstellung „Widget bearbeiten“, Aktualisierung)
- [ ] Siri auf dem Gerät prüfen (Siri-Sprache Deutsch; „Spexard“ muss Siri verstehen, sonst eigenen Kurzbefehl anlegen)
- [ ] Offline-Verhalten auf dem Gerät prüfen (Server nicht erreichbar)

## Hinweise

- Kein Mac: jeder Push auf `main` baut in GitHub Actions, macht Screenshots (`-mock`) und
  veröffentlicht die unsignierte IPA als Release `latest`.
- Keine Adressen und keine genauen Koordinaten ins Repository (öffentlich).
- Die Beispieldaten für Umwelt und das Lexikon stammen aus `wetter-mcp` v2 9da6d34, die für Orte (mit Nowcast) aus
  c837207, alle geprüft mit `privacy_problems()`; die IPA braucht für diese Seiten den Server-Stand v2 auf dem Pi.
- Neue Blöcke des Servers (`biowetter`, `hinweise`, `nowcast`) liest die App nachsichtig: Passt ein Block nicht,
  fehlt nur er, nicht die ganze Seite.
