# Spexard Wetter – iPhone-App

Native SwiftUI-App für den eigenen Wetterserver
([Wetter-MCP v2](https://github.com/EnzoZacharias/wetter-mcp), läuft als Home-Assistant-App).
Die App zeigt nur, was der Server liefert (keine eigene Meteorologie, nur Darstellung):

- **Wetter**: amtliche DWD-Warnung als Banner, aktuelle Temperatur (eigener Außensensor vor der
  DWD-Station und dem Modell), Regen in den nächsten 2 Stunden (Radar-Nowcast), 48 Stunden mit
  Temperaturlinie, Regen/Wind/Luft und Sonnenauf- und -untergang, 16 Tage (Tippen öffnet den Tag mit
  Vormittag bis Nacht, allen Modellen und dem Ensemble; der Tag lässt sich als Bild teilen),
  Wetterbericht-Anriss, aktuelle Details; kürzer mit Einstellungen → „Kurze Startseite“
- **Radar**: DWD-Radar und Nowcast als animierte Karte mit Legende, Umkreis-Satz, Regenrate unter
  dem Finger und „Radar am Standort“
- **Bericht**: Wetterbericht für heute, das Wochenende und die Woche, auf Wunsch vorgelesen
- **Andere Orte** (`/api/v1/orte/suche`, `/api/v1/ort`): „Orte“ oben links im Wetter-Tab; Suche (erst beim Absenden),
  Favoriten nur auf dem Gerät; für andere Orte eine schlanke Ansicht (Modellwert jetzt, nächster Regen, Radar-Nowcast,
  Warnungen und Hinweise der Gemeinde, 48 Stunden, 16 Tage). Spexard behält alles; Widgets und Siri zeigen weiter Spexard, außer dem Widget
  „Ort nach Wahl“ (klein, mittel, Sperrbildschirm; Ort per „Widget bearbeiten“ mit der Suche des Servers)
- **Umwelt & Himmel** (`/api/v1/umwelt`): Sonne (Bogen über den Tag, Tageslänge und Änderung, bürgerliche
  Dämmerung, Höchststand, 7 Tage), Mond (Phase, Beleuchtung, Auf-/Untergang, nächste Hauptphasen),
  Luftqualität der UBA-Station mit Schadstoffen und 24 Stunden, Luft und Saharastaub der nächsten Tage (Copernicus), Pollenflug (DWD, Ostwestfalen), UV-Index (DWD) und
  Biowetter für Wetterfühlige (DWD, je Tageshälfte);
  auf der Startseite als Karte, sobald der Server den Endpunkt hat
- **Karten** (Knopf im Radar-Tab, unter Mehr und über den Titel jeder Karte): Regenmenge (gefallen in 1 Stunde bis
  30 Tagen), Satellit (Wolken, nachts Nebel), Messwertkarte (rund 290 DWD-Stationen), Modellkarten (ICON-D2 für NRW) und
  Wetterkarte Europa (Isobaren, Hochs und Tiefs)
- **Regen im Blick** (Live-Aktivität): Countdown bis zum Regen auf dem Sperrbildschirm und in der Dynamic Island, gestartet
  auf der Regenkarte oder mit dem Kurzbefehl „Regen im Blick behalten“; ohne Push, „Neu laden“ holt das nächste Radarbild
- **Kontrollzentrum** (iOS 18): Knopf „Regen in 2 Stunden“, auch für den Sperrbildschirm und die Aktionstaste
- **Beste Zeit**: die besten Stunden für Spaziergang, Rennrad, Laufen, Wäsche und Sterne mit Begründung, kurz auf der
  Startseite; dazu alles, was heute und morgen auffällt
- **Boden und Wasser**: Muss ich gießen, ist der Boden gefroren, wie warm ist er in fünf Tiefen; Pegel von Dalke, Ölbach,
  Ems und Lutter
- **Zugweg**: Karte mit dem Weg der Luft, die in den nächsten 48 Stunden ankommt, in drei Höhen, mit Unsicherheit
- **Einordnung**: Ist das normal? Der letzte Tag, die letzten zwölf Monate, der Monat seit 1881 und die Klimastreifen
- **Straße & Winter**: Fahrbahntemperatur und Glätte, Schneehöhe, weiße Weihnacht; bei Glätte auch auf der Startseite
- **Lauf für Lauf**: Ändern die Modelle ihre Vorhersage von Lauf zu Lauf? Dazu das KI-Modell AIFS des ECMWF
- **Mehr**: alle Karten, Straße & Winter, Warnungen & Gefahren, Umwelt & Himmel, Messwerte (mit Vergleich zu gestern), Historie (Gartensensor
  und DWD-Stationen je Tag, Woche, Monat, Jahr), Meteogramm, Modellvergleich, Ensembles, Trend,
  Großwetterlage, DWD-Berichte im Wortlaut, Profil (Radiosonde, Skew-T, Hodograph und Höhenschnitt), Modellgüte, Lexikon, Server-Status
- **Lernen**: (i) an den Profi-Werten öffnet die Erklärung des Servers; ist ein Wert gerade auffällig,
  steht direkt daneben „Was heißt das jetzt“ (Schwellen nur auf dem Server, `/api/v1/glossar/hinweise`)
- **Widgets**: klein, mittel, groß (mit Hinweis-Zeile), Sperrbildschirm (rechteckig, rund, einzeilig),
  „Verlauf & Live“, „Regen in 2 Stunden“, „Regenmenge“ (gefallen und üblich), „Wetterbericht“ und „Historie Garten“
- **Siri & Kurzbefehle**: „Hey Siri, Spexard Wetter Garten“ (Temperatur im Garten), „… Regen“ (Radar-Nowcast),
  „… Warnungen“ (DWD), „… Pollen“ (Luft, Pollen, UV, Sonne, Mond), „… morgen“, „… Bericht“, „… Glätte“ (Straßenwetter),
  „… Regenmenge“, „… Rennrad“ und „Wie ist das Wetter bei Spexard Wetter?“; dieselben Aktionen in der Kurzbefehle-App, die
  Sätze und die aktuellen Antworten unter Mehr → Siri & Kurzbefehle
- **Widgets aktualisieren**: die Uhrzeit im Widget antippen lädt alle Widgets neu (iOS 17)
- **Widget „Messwert“** (klein, Sperrbildschirm): eine Messgröße nach Wahl (Temperatur, Taupunkt, Luftfeuchte, Wind,
  Böen, Luftdruck, Regen der letzten Stunde, Sichtweite, dazu Luftqualität, Pollen, UV-Index und Mond aus
  `/api/v1/umwelt`) mit Station, Uhrzeit und dem Modellwert daneben; die Größe wählt man mit „Widget bearbeiten“
- Offline: die letzte Antwort jeder Seite bleibt gespeichert (höchstens 30 Tage) und erscheint mit ihrem Stand

Der Stand der Arbeit steht in [docs/ROADMAP.md](docs/ROADMAP.md).

Die App enthält keine Standortdaten und keine Geheimnisse. Sie spricht nur mit der eingestellten
Server-Adresse. „Mein Standort“ fragt das iPhone nur auf Tippen und nur ungefähr, schickt die Stelle auf zwei
Nachkommastellen gerundet an diesen Server und speichert sie nicht.

## Bauen ohne Mac

GitHub Actions baut bei jedem Push auf `main` (macOS-Runner, Xcode, Projekt aus `project.yml`
per [XcodeGen](https://github.com/yonaskolb/XcodeGen)):

1. Simulator-Build, danach Screenshots mit Beispieldaten (`-mock`): Artefakt `screenshots-and-logs`.
2. Unsignierte `SpexardWetter.ipa` für das iPhone: Release **latest**
   (`https://github.com/EnzoZacharias/spexard-wetter-ios/releases/latest/download/SpexardWetter.ipa`).

Die eingebaute Server-Adresse kommt aus dem Repository-Secret `API_BASE_URL`, sonst aus der gleichnamigen
Variable (GitHub verdeckt nur Secrets in Protokollen). Nur der Build von `main` bekommt sie, Test-Builds anderer Zweige
fragen beim ersten Start nach der Adresse. Ist beides leer, trägt man sie in der App unter Einstellungen ein; dort lässt
sie sich auch jederzeit ändern.

## Installieren (kostenlos, ohne Entwicklerkonto)

Mit [AltStore](https://altstore.io) (AltServer auf einem Windows-PC, normale Apple-ID):

1. AltServer einrichten und AltStore aufs iPhone bringen (einmalig, per Kabel).
2. Auf dem iPhone den Entwicklermodus einschalten: Einstellungen → Datenschutz & Sicherheit.
3. Auf dem iPhone `SpexardWetter.ipa` aus dem Release laden → Teilen → AltStore.

Ohne Entwicklerkonto gilt die Signatur 7 Tage. AltStore verlängert sie automatisch, wenn iPhone und PC
mit AltServer im selben WLAN sind.

## Lokal entwickeln (mit Mac)

```bash
brew install xcodegen
xcodegen generate
open SpexardWetter.xcodeproj
```

Ohne Xcode prüft `scripts/decode-check/run.sh` (Swift genügt), ob die App alle Beispielantworten lesen kann; der Ordner
darf auch frische Antworten eines Servers enthalten. Für die Bilder in CI gibt es außerdem `-time <ISO>` (Uhrzeit der App),
`-finger <ISO>` (gewählte Stunde in den Diagrammen), `-quer <Titel>` (dieses Diagramm im Querformat),
`-einfach` (kurze Startseite), `-tagBild` (mit `-showDay`),
`-einstellungen`, `-offline <Stunden>` (die Beispiele als so alte gespeicherte Antworten) und die Szenarien `sensor` und `uebergang` aus `scripts/make_sensor_scenario.py`.

Startargument `-mock` lädt die Beispieldaten aus `SpexardWetter/Resources/mock_*.json`
(erzeugt mit `python scripts/make_mocks.py <wetter-mcp>` aus den Fixtures der Webseite). Für die
Screenshots in CI: `-tab radar|bericht|mehr`, `-screen <seite>` (z. B. `messwerte`, `meteogramm`),
`-option <wert>` (z. B. `ecmwf`, `woche`, `gross`/`historie` für das große bzw. das Historie-Widget unter `-screen widgets`),
`-place` (der Beispielort als gewählter Ort), `-placeSearch "Bad Salzuflen"` (Ortsliste mit Treffern),
`-screen siri` (Siri-Sätze mit den Antworten aus den Beispieldaten), `-screen umwelt` (`-scrollBottom`, `-option pollen`;
`-scenario belastung` = ausgedachte Pollen-, UV- und Luftwerte aus `scripts/make_environment_scenario.py`), `-scrollDays`, `-showDay 2026-11-05`, `-radarFrame N`,
`-radarPoint`, `-scrollBottom`, `-mapFrame N` (Karten, Wetterkarte), `-mapZoom 2` (Wetterkarte), `-mapPoint 51.30,7.00`
(getippte Stelle der Regenmenge), `-station <id>` (Messwertkarte), `-scenario nacht` (Nebelbild), `-scenario glaette`
(ausgedachte Glätte, dazu die Weihnachtskarte), `-scrollTo winter|rennrad`, `-screen bestezeit -showBriefing`, `-scrollAt 0.5` (Mitte einer langen Seite), `-scenario frost`
und `trocken` (Boden), `-screen zugweg -option unten|mitte|oben|fehlt` (`fehlt` = der Server kennt die Seite noch nicht), `-rainActivity`
(startet den Regen-Countdown, mit `-scenario regen`), `-myLocation` (fragt sofort den Standort ab, in CI steht der
Simulator in Osnabrück), `-scenario ausfall` (der DWD liefert keine Fahrbahntemperatur), `-offline 17` (als wäre der Server
weg und die Beispieldaten der gespeicherte Stand von vor 17 Stunden), `-time <ISO>` (Uhrzeit für Rennrad-Fenster, Straße und Messwertkarte).
Die Beispieldaten dieser Seiten kommen aus
`python scripts/make_page_mocks.py <wetter-mcp> [weather_alerts-Antwort]` (einzelne Teile mit `--only soil air_path`); die Satellitenbilder darin sind von EUMETSAT (Meteosat). Die Karten-Beispieldaten kommen aus einem echten
Lauf, den der Server-Code verarbeitet hat: `python scripts/make_map_mocks.py <karten.json> <Laufordner>`.
