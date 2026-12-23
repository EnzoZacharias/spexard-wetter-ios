import Foundation

/// Rules of the app that need no screen, checked with the example answers of the repository
/// (day parts, rain of a day, running warnings, stored answers of places, end of the radar nowcast,
/// texts). Returns what does not hold.
struct RuleCheck {
    let folder: String
    private(set) var count = 0
    private(set) var problems: [String] = []

    init(folder: String) { self.folder = folder }

    func answer<T: Decodable>(_ name: String, as type: T.Type) throws -> T {
        try APIClient.decode(Data(contentsOf: URL(fileURLWithPath: "\(folder)/\(name).json")), as: type)
    }

    mutating func expect<V: Equatable>(_ what: String, _ value: V, _ expected: V) {
        count += 1
        if value != expected { problems.append("\(what): \(value) statt \(expected)") }
    }

    func time(_ text: String) -> Date { Fmt.parse(text) ?? .distantPast }

    mutating func run() throws {
        try pages()
        try dayParts()
        rainOfADay()
        try warnings()
        try places()
        try nowcast()
        try air()
        try history()
        try road()
        try ride()
        try spoken()
        try stationNames()
        try chances()
        try trendWords()
        try radarOutlook()
        try catalogues()
        times()
        texts()
    }

    private mutating func dayParts() throws {
        let dry = try answer("mock_hours", as: HoursResponse.self)
        let wet = try answer("mock_hours_szenario_regen", as: HoursResponse.self)
        let today = time("2026-11-04")
        let evening = WeatherDerived.dayParts(dry, day: today, reference: time("2026-11-04T17:30+01:00"))
        expect("am frühen Abend bleiben Abend und Nacht", evening.map(\.kind), [.evening, .night])
        expect("trockener Abend", evening.first?.isWet, false)
        let afternoon = WeatherDerived.dayParts(wet, day: today, reference: time("2026-11-04T13:30+01:00"))
        expect("der laufende Teil sagt, bis wann er geht", afternoon.first?.hours, "noch bis 18 Uhr")
        expect("Regen am Abend", afternoon.first { $0.kind == .evening }?.isWet, true)
        let later = WeatherDerived.dayParts(dry, day: time("2026-11-06"), reference: time("2026-11-04T17:30+01:00"))
        expect("ohne Regen in allen Modellen trocken", later.first?.rainText, "trocken")
        expect("der Tag beginnt mit seiner Nacht", later.map(\.kind), [.early, .morning, .afternoon, .evening])
        expect("nach Mitternacht läuft zuerst die Nacht", WeatherDerived.dayParts(dry, day: time("2026-11-05"), reference: time("2026-11-05T01:48+01:00")).map(\.hours),
               ["noch bis 6 Uhr", "6–12 Uhr", "12–18 Uhr", "18–24 Uhr"])
        expect("die Nacht nach dem Tag nennt ihr Ziel", evening.map(\.name), ["Abend", "Nacht zu Do"])
        // an hourly sum stands at the end of its hour
        let start = time("2026-11-05")
        let hours = (0..<wet.hours.time.count).filter { i in
            guard let at = Fmt.parse(wet.hours.time[i]) else { return false }
            return at > start && at <= start.addingTimeInterval(24 * 3600)
        }
        let whole = hours.compactMap { wet.hours.precipMm[$0] }.reduce(0, +)
        let parts = WeatherDerived.dayParts(wet, day: start, reference: time("2026-11-04T17:30+01:00")).compactMap(\.precip).reduce(0, +)
        expect("der Regen der Tagesteile ist der des Tages", Fmt.number(parts, decimals: 2), Fmt.number(whole, decimals: 2))
        expect("ein nasses Modell ist nicht trocken", part(precip: 0, wettest: 1.4, chance: 5).rainText, "kaum Regen")
        expect("kleines Risiko ohne nasses Modell", part(precip: 0, wettest: 0, chance: 5).rainText, "trocken")
        expect("Risiko ohne Menge", part(precip: 0, wettest: 1.4, chance: 30).rainText, "bis 30 %")
        expect("ohne Regenwerte", part(precip: nil, wettest: nil, chance: nil).rainText, "–")
        let last = WeatherDerived.dayParts(dry, day: time("2026-11-19"), reference: time("2026-11-04T17:30+01:00"))
        expect("ohne Stundenwerte keine Tagesteile", last.count, 0)
        expect("Gewitter zählt immer", WeatherDerived.partCode([3, 3, 95, 3], precip: 0), 95)
        expect("ein Tropfen macht keinen Regen", WeatherDerived.partCode([61, 3, 3, 3, 3, 3], precip: 0.1), 3)
        expect("Regen mit Menge zählt", WeatherDerived.partCode([61, 61, 3, 3, 3, 3], precip: 1.4), 61)
        let days = WeatherDerived.days(dry, forecast: nil, reference: time("2026-11-04T17:30+01:00"))
        expect("16 Tage ab heute", [days.first?.label, "\(days.count)"], ["Heute", "16"])
    }

    private func part(precip: Double?, wettest: Double?, chance: Double?) -> DayPart {
        DayPart(kind: .morning, leadsTo: nil, hours: "6–12 Uhr", symbol: "cloud.fill", low: 3, high: 5, precip: precip, wettest: wettest, rainProb: chance, gust: nil)
    }

    private func day(chance: Double?, amount: Double?) -> DayItem {
        DayItem(id: "2026-11-05", date: time("2026-11-05"), label: "Morgen", dateLabel: "5.11.", symbol: "cloud.fill",
                tmin: 3, tmax: 9, rainProb: chance, confidence: nil, modelMm: amount)
    }

    private mutating func rainOfADay() {
        expect("Risiko und Menge", day(chance: 94, amount: 3.2).rainWords, "Regen 94 %, etwa 3,2 mm")
        expect("Menge ohne Risiko", day(chance: nil, amount: 1.1).rainWords, "Regen etwa 1,1 mm")
        expect("Menge bei kleinem Risiko", day(chance: 8, amount: 0.6).rainWords, "Regen etwa 0,6 mm")
        expect("weder Risiko noch Menge", day(chance: 5, amount: 0).rainWords, "Kein Regen zu erwarten")
        expect("ohne Regenwerte kein Satz", day(chance: nil, amount: nil).rainWords, nil)
    }

    private mutating func warnings() throws {
        let block = try answer("mock_alerts", as: AlertsResponse.self).warnungen
        expect("beide Meldungen laufen", block?.running(at: time("2026-11-04T17:30+01:00")).warnings.count, 1)
        let next = block?.running(at: time("2026-11-05T12:00+01:00"))
        expect("die abgelaufene Warnung fällt weg", next?.warnings.count, 0)
        expect("die Vorabinformation bleibt", next?.preWarnings.count, 1)
        expect("vor dem Beginn", block?.preWarnings.first?.whenText(reference: time("2026-11-04T17:30+01:00")), "ab morgen 10:43 Uhr")
        expect("nach dem Beginn zählt das Ende", next?.preWarnings.first?.whenText(reference: time("2026-11-05T12:00+01:00")), "bis heute 22:43 Uhr")
        expect("und sie läuft", next?.preWarnings.first?.statusText(reference: time("2026-11-05T12:00+01:00")), "aktiv")
        expect("eine ist abgelaufen", next?.endedCount, 1)
        let stand = time("2026-11-04T17:35+01:00")
        let later = time("2026-11-07T12:00+01:00")
        let over = block?.running(at: later)
        expect("alle sind abgelaufen", [over?.totalCount, over?.endedCount], [0, 2])
        expect("Abgelaufenes ist nicht nie dagewesen", StoredWarnings.sentence(ended: 2, stand: stand, reference: later),
               "Die 2 letzten bekannten Meldungen (Stand Mi 4.11. 17:35 Uhr) sind inzwischen abgelaufen.")
        expect("damals keine", StoredWarnings.sentence(ended: 0, stand: stand, reference: later), "Zuletzt (Mi 4.11. 17:35 Uhr) gab es keine.")
    }

    /// The answer for another place as the widget sees it hours after the load.
    private mutating func places() throws {
        let file = try Data(contentsOf: URL(fileURLWithPath: "\(folder)/mock_ort.json"))
        var json = try JSONSerialization.jsonObject(with: file) as? [String: Any] ?? [:]
        json["warnungen"] = [["ereignis": "STURMBÖEN", "stufe": 2, "status": "aktiv", "schlagzeile": "Amtliche WARNUNG vor STURMBÖEN", "ende": "2026-11-20T02:30+01:00"]]
        let answer = try APIClient.decode(JSONSerialization.data(withJSONObject: json), as: PlaceForecastResponse.self)
        func widget(_ at: String) -> PlaceWidgetData? { PlaceWidgetData(answer, name: "Ort", offline: true, at: time(at)) }
        let fresh = widget("2026-11-20T00:20+01:00")
        expect("jetzt gilt der Wert des Servers", [fresh?.temp, answer.jetzt?.temperaturC], [answer.jetzt?.temperaturC, 4.5])
        expect("die laufende Warnung steht im Widget", fresh?.warningTitle, "Amtliche Warnung vor Sturmböen")
        let later = widget("2026-11-20T03:10+01:00")
        expect("die abgelaufene fällt weg", later?.warningTitle, nil)
        expect("der Wert rückt mit der Stunde weiter", later?.time, time("2026-11-20T03:00+01:00"))
        expect("nur Stunden ab jetzt", later?.hours.first?.id, time("2026-11-20T03:00+01:00"))
        expect("Höchstwert des neuen Tages", widget("2026-11-21T09:00+01:00")?.max, answer.tage?[1].maxC)
        expect("nach zwei Tagen sagt die Antwort nichts mehr", widget("2026-11-23T00:00+01:00") == nil, true)
        expect("vergangene Tage fehlen in der Liste", answer.dayItems(reference: time("2026-11-22T10:00+01:00")).first?.id, "2026-11-22")
    }

    private mutating func nowcast() throws {
        let rain = try answer("mock_nowcast_szenario_regen", as: NowcastResponse.self)
        expect("Regen in Sicht", rain.bringsRain, true)
        expect("das Radar gilt noch", rain.isOver(at: time("2026-11-04T18:00+01:00")), false)
        expect("das Radar ist vorbei", rain.isOver(at: time("2026-11-04T20:30+01:00")), true)
    }

    /// The air of the next days: past days fall away, and the model's notes stay off the measured values.
    private mutating func air() throws {
        let answer = try answer("mock_umwelt", as: EnvironmentResponse.self)
        let evening = time("2026-11-19T23:30+01:00")
        expect("vier Tage Luft", answer.luftVorhersage?.days(at: evening).count, 4)
        expect("die schlechteste Stunde", answer.luftVorhersage?.days(at: evening).last?.worst, "Feinstaub PM₂,₅ gegen 23\u{00A0}Uhr")
        expect("die Sätze gelten am Tag der Antwort", answer.airSentencesHold(at: evening), true)
        let later = time("2026-11-22T09:00+01:00")
        expect("vergangene Tage fallen weg", answer.luftVorhersage?.days(at: later).first?.datum, "2026-11-22")
        expect("alte Sätze mit heute und morgen gelten nicht mehr", answer.airSentencesHold(at: later), false)
        let text = #"{"hinweise":[{"id":"x","bezug":"umwelt.luft","text":"a"},{"id":"y","bezug":"umwelt.luft_vorhersage","text":"b"}]}"#
        let notes = try APIClient.decoder.decode(EnvironmentResponse.self, from: Data(text.utf8))
        expect("Hinweis zur Messung", notes.notes(for: "luft").map(\.text), ["a"])
        expect("Hinweis zur Vorhersage", notes.notes(for: "luft_vorhersage").map(\.text), ["b"])
    }

    private mutating func history() throws {
        let station = try answer("mock_historie_monate", as: HistoryResponse.self).station
        expect("Satz zum Heizen", station?.heizen?.satz?.contains("Gradtage"), true)
        expect("Satz zur Sonne", station?.sonne?.satz?.isEmpty, false)
        expect("der laufende Monat sagt, wie weit er reicht", station?.perioden?.last?.umfang, "bis 03.11.")
    }

    /// Ice on the road is said once: by the road forecast, not by the point forecast too.
    private mutating func road() throws {
        let icy = try answer("mock_strasse_szenario_glaette", as: RoadResponse.self)
        expect("Glätte in Sicht", [icy.hinweis?.word, icy.hinweis?.when], ["Glatteis möglich", "Mi 20 bis Do 10 Uhr"])
        expect("Glätte ohne Wiederholung", icy.hinweis?.details, "Brücke am Autobahnkreuz Bielefeld, Fahrbahn bis −0,6 °C.")
        expect("Glätte ist eine Achtung", icy.hinweis?.isIce, true)
        expect("die Glätte ist vorbei", icy.hinweis?.isOver(at: time("2026-12-24T11:00+01:00")), true)
        expect("ohne Quelle keine Stunden", try answer("mock_strasse_szenario_ausfall", as: RoadResponse.self).hours.count, 0)

        func notes(_ json: String) throws -> [GlossaryNote] {
            try APIClient.decoder.decode(GlossaryNotesResponse.self, from: Data(#"{"hinweise":[\#(json)]}"#.utf8)).hinweise
        }
        let ice = #"{"id":"glaette","stufe":"hinweis","text":"a","wann":"Do 24.12. 04–06 Uhr"}"#
        let ground = #"{"id":"bodenfrost","text":"b","wann":"Do 24.12. 05–06 Uhr"}"#
        let air = #"{"id":"frost","text":"c","wann":"morgen"}"#
        func street(_ level: String) -> String { #"{"id":"strassentemperatur","stufe":"\#(level)","text":"d","wann":"Mi 23.12. 20 Uhr bis Do 24.12. 10 Uhr"}"# }
        expect("die Straße spricht für die Glätte", GlossaryNotes.once(try notes([ice, ground, street("achtung")].joined(separator: ","))).map(\.id), ["bodenfrost", "strassentemperatur"])
        expect("nur Frost auf der Straße sagt nichts zur Glätte", GlossaryNotes.once(try notes([ice, street("hinweis")].joined(separator: ","))).map(\.id), ["glaette", "strassentemperatur"])
        let all = try notes([ice, ground, air].joined(separator: ","))
        let day = GlossaryNotes.notes(all, onDay: time("2026-12-24"), generatedAt: time("2026-12-23T17:00+01:00"))
        expect("Luftfrost sagt es auch für den Boden", day.map(\.id), ["glaette", "frost"])

        func block(_ event: String) throws -> WarningBlock {
            try APIClient.decoder.decode(WarningBlock.self, from: Data(#"{"status":"1 Warnung","warnungen":[{"ereignis":"\#(event)"}]}"#.utf8))
        }
        expect("amtliche Warnung vor Glätte", [try block("GLÄTTE").warnsOfIce, try block("GLATTEIS").warnsOfIce, try block("FROST").warnsOfIce], [true, true, false])
    }

    /// The cycling window: a day whose sun has set needs no row while another day is there.
    private mutating func ride() throws {
        let data = try answer("mock_briefing", as: BriefingResponse.self)
        expect("heute und morgen", data.openDays.count, 2)
        let today = data.openDays.first
        expect("am Mittag ist es hell", today?.isDark(reference: time("2026-11-04T13:00+01:00")), false)
        expect("nach Sonnenuntergang ist der Tag vorbei", today?.isDark(reference: time("2026-11-04T17:00+01:00")), true)
        expect("abends zählt morgen", data.rideDays.map(\.datum), ["2026-11-05"])
        expect("der Grund des Servers", today?.noWindow, "Tageslicht für diesen Tag bereits vorbei.")
        expect("Windrichtung in Worten", BriefingWords.directionsInWords("Hinweg gegen den Wind Richtung O, Rückweg mit Rückenwind"),
               "Hinweg gegen den Wind Richtung Ost, Rückweg mit Rückenwind")
    }

    /// What Siri says about the road, the rain of the last days and the cycling window.
    private mutating func spoken() throws {
        let stand = time("2026-11-04T17:43+01:00")
        let calm = SiriAnswers.road(try answer("mock_strasse", as: RoadResponse.self), stand: stand, offline: false)
        expect("Straße ohne Zeichen, die eine Stimme verschluckt", calm.contains("\u{2212}") || calm.contains("°"), false)
        expect("Straße: ein Satz", calm.isEmpty, false)
        expect("Straße ohne Quelle", SiriAnswers.road(try answer("mock_strasse_szenario_ausfall", as: RoadResponse.self), stand: stand, offline: false),
               "Das Straßenwetter des DWD ist gerade nicht verfügbar.")
        expect("Wochentag und Stunde gesprochen", SiriAnswers.spokenText("Glatteis möglich, Mi 20 bis Do 09 Uhr, am kältesten Do 01 Uhr mit −3,5 °C, hell ab 07:27 Uhr"),
               "Glatteis möglich, Mittwoch 20 bis Donnerstag 9 Uhr, am kältesten Donnerstag 1 Uhr mit minus 3,5 Grad, hell ab 07:27 Uhr")
        expect("Regenmengen", SiriAnswers.rainSums(try answer("mock_regenmenge", as: RainSumsResponse.self), stand: stand, offline: false),
               "In den letzten 24 Stunden ist in Spexard kein Niederschlag gefallen. In den letzten 7 Tagen sind in Spexard 1,4\u{00A0}mm gefallen, üblich sind etwa 16\u{00A0}mm.")
        let ride = SiriAnswers.ride(try answer("mock_briefing", as: BriefingResponse.self), stand: stand, offline: false)
        expect("Rennrad", ride, "Morgen passt es von 07:27 bis 16:51 Uhr: Ost 13 km/h, Böen bis 28 km/h. Hinweg gegen den Wind Richtung Ost, Rückweg mit Rückenwind.")
    }

    /// What the radar page says about the next hour.
    private mutating func radarOutlook() throws {
        let dry = try answer("mock_radar", as: RadarResponse.self).umkreis
        if let later = dry?.in60Min {
            expect("Regen zieht ab", RadarWords.outlook(later, trend: dry?.trend), "In einer Stunde (20:20) liegt der nächste Niederschlag 51 km südöstlich, er entfernt sich.")
        }
        let rain = try answer("mock_radar_szenario_regen", as: RadarResponse.self).umkreis
        if let later = rain?.in60Min {
            expect("Regen kommt an", RadarWords.outlook(later, trend: rain?.trend), "In einer Stunde (20:20) liegt Niederschlag über dem Standort.")
        }
    }

    /// The trend gives its confidence as a sentence, with an older server as before.
    private mutating func trendWords() throws {
        let trend = try answer("mock_trend", as: TrendResponse.self)
        expect("Konfidenz als Satz", trend.blocks?.first?.confidence?.text, "Nur eine grobe Richtung, kein Wetter für einzelne Tage.")
        let old = try JSONDecoder().decode(TrendResponse.Confidence.self, from: Data(#"{"level":"niedrig","why":"einig (Δ 1.8 K)"}"#.utf8))
        expect("ohne Satz mit Komma", old.text?.replacingOccurrences(of: "\u{00A0}", with: " "), "einig (Δ 1,8 K)")
    }

    /// The chances per day begin with today, also in a stored answer.
    private mutating func chances() throws {
        let data = try answer("mock_local_hazards", as: HazardChancesResponse.self)
        expect("Aufzählung", ["", "Nebel", "Nebel und Böen", "Nebel, Böen und Schnee"], [[], ["Nebel"], ["Nebel", "Böen"], ["Nebel", "Böen", "Schnee"]].map(Fmt.list))
        expect("drei Tage", data.openDays(reference: time("2026-11-04T17:43+01:00")).map(\.pBoeGe46kmhPct), [23, 6, 4])
        expect("gestern zählt nicht mehr", data.openDays(reference: time("2026-11-05T09:00+01:00")).first?.t5cmMinC, -0.1)
        expect("Station in Worten", data.station?.name, "Gütersloh/Ems")
    }

    /// The raw names of the DWD lists, everywhere they are read.
    private mutating func stationNames() throws {
        expect("Stationsnamen", ["GUETERSLOH/EMS", "Guetersloh/Ems", "Delbrueck", "Lippspringe, Bad", "Coesfeld", "Soest"].map(StationName.tidy),
               ["Gütersloh/Ems", "Gütersloh/Ems", "Delbrück", "Bad Lippspringe", "Coesfeld", "Soest"])
        let now = try answer("mock_now", as: WeatherNow.self).now
        expect("Stationen der aktuellen Werte", [now?.windSpeedKmh?.station, now?.precipitationMm?.station, now?.pressureMslHpa?.station],
               ["Gütersloh/Ems", "Delbrück", "Bad Lippspringe"])
        expect("ohne Station bleibt sie leer", try APIClient.decoder.decode(WeatherNow.Pair.self, from: Data(#"{"model":1}"#.utf8)).station, nil)
    }

    /// The catalogues and the example pictures belong together.
    private mutating func catalogues() throws {
        func has(_ name: String) -> Bool { FileManager.default.fileExists(atPath: "\(folder)/\(name)") }
        let chart = try answer("mock_druckkarte", as: PressureChartResponse.self)
        expect("jede Wetterkarte hat ihre Linien", chart.frames.filter { !has("\(chart.endpoint($0)?.mock ?? "").json") }.map(\.zeit), [])
        for name in ["mock_satellit", "mock_satellit_szenario_nacht"] {
            let space = try answer(name, as: SatelliteResponse.self)
            let images = space.produkte.flatMap { p in p.zeiten.map { SatelliteResponse.mockName(product: p.id, time: $0) } }
            expect("jede Aufnahme hat ihr Bild (\(name))", images.filter { !has("\($0).jpg") }, [])
        }
        let rain = try answer("mock_regenmenge", as: RainSumsResponse.self)
        expect("jeder Zeitraum hat seine Karte", rain.zeitraeume.filter { !has("mock_regenmenge_\($0.id).png") }.map(\.id), [])
        for quantity in RunQuantity.allCases {
            expect("Läufe für \(quantity.label)", try answer("mock_laeufe_\(quantity.rawValue)", as: RunsResponse.self).groesse, quantity.rawValue)
        }
        let stations = try answer("mock_messkarte", as: StationMapResponse.self)
        let ids = Set(stations.stationen.map(\.id))
        expect("jede Station einer Rangliste ist auf der Karte", stations.groessen.flatMap { $0.listen ?? [] }.flatMap(\.ids).filter { !ids.contains($0) }, [])
    }

    /// The fast reading of a time gives the same moment as the system's formatter.
    private mutating func times() {
        let slow = ISO8601DateFormatter()
        for text in ["2026-11-04T17:00+01:00", "2026-12-31T23:59+01:00", "2028-02-29T00:00+01:00", "2027-03-01T06:30-05:00",
                     "2026-07-01T00:15+02:00", "2000-02-29T12:00+00:00", "1991-01-01T00:00+01:00"] {
            let full = String(text.prefix(16)) + ":00" + String(text.suffix(6))
            expect("Zeit \(text)", Fmt.stamp(text), slow.date(from: full))
            expect("Zeit \(full)", Fmt.stamp(full), slow.date(from: full))
        }
        expect("Weltzeit", Fmt.stamp("2026-11-04T18:11Z"), slow.date(from: "2026-11-04T18:11:00Z"))
        for text in ["2026-11-04", "2026-02-30T10:00+01:00", "2026-11-04T17:00", "2026-13-01T00:00Z", "2026-11-04T17:00+0100", "heute um 17:00 Uhr!"] {
            expect("keine Zeit: \(text)", Fmt.stamp(text), nil)
        }
    }

    private mutating func texts() {
        expect("erster Satz", Fmt.firstSentence("Nächster Niederschlag 44 km südlich. Nur Einzelechos."), "Nächster Niederschlag 44 km südlich.")
        expect("ein Satz bleibt ganz", Fmt.firstSentence("Kein Niederschlag im Umkreis."), "Kein Niederschlag im Umkreis.")
        expect("Zahl und Einheit bleiben zusammen", Fmt.keepUnits("über 2500 J/kg"), "über 2500\u{00A0}J/\u{2060}kg")
        expect("ein Bereich bleibt zusammen", Fmt.keepUnits("Sonne 07:25–16:52 Uhr, mild – Regen"), "Sonne 07:25–\u{2060}16:52 Uhr, mild – Regen")
    }
}

/// Rules of the pages soil, best hours, air path and climate, and of the comparison with yesterday.
extension RuleCheck {
    mutating func pages() throws {
        try soil()
        try bestTime()
        try airPath()
        try climate()
        try yesterday()
    }

    private mutating func soil() throws {
        let answer = try answer("mock_boden", as: SoilResponse.self)
        let soil = answer.boden
        expect("fünf Tiefen", soil?.waerme?.tiefen?.map(\.label), ["5 cm", "10 cm", "20 cm", "50 cm", "1 m"])
        expect("Lehm und Sand", [soil?.wasser?.sandPct, soil?.wasser?.lehmPct], [96, 115])
        let days = soil?.verlauf?.datum ?? []
        let water = SoilWords.points(days, soil?.verlauf?.sandPct)
        expect("ein Punkt je Tag", water.count, days.count)
        expect("der letzte Tag ist der berechnete", water.last?.date, time("2026-11-03T12:00+01:00"))
        expect("nur die letzten Tage", SoilWords.points(days, soil?.verlauf?.t5C, last: 90).count, 90)
        expect("Stand", soil.flatMap { SoilWords.stand($0) }, "Letzter berechneter Tag: Di 3.11.")
        expect("Satz zum Jahr", SoilWords.year(soil?.jahr)?.hasPrefix("Am trockensten war es dieses Jahr am 14.8. mit 16"), true)
        let loam = SoilWords.points(days, soil?.verlauf?.lehmPct)
        expect("Satz zum Jahr für Lehmboden", SoilWords.year(soil?.jahr, other: loam)?.hasPrefix("Am trockensten war es dieses Jahr am 15.8. mit 39"), true)
        expect("ein junges Jahr hat noch keinen trockensten Tag", SoilWords.year(nil, other: Array(loam.prefix(29))), nil)
        let gauges = answer.pegel?.orte ?? []
        expect("Pegel", gauges.map(\.gewaesser), ["Dalke", "Ölbach", "Ems", "Lutter"])
        expect("steht", SoilWords.trend(gauges.first?.trend), "seit 6 Stunden gleich")
        let ems = gauges.first { $0.id == "ems" }
        expect("fällt", SoilWords.trend(ems?.trend).map { $0.replacingOccurrences(of: "\u{00A0}", with: " ") }, "fällt, 6 cm in 6 Stunden")
        expect("nur die Ems hat Informationswerte", gauges.filter { SoilWords.officialLevels($0.marken) != nil }.map(\.id), ["ems"])
        expect("Stufe und Wert bleiben zusammen", SoilWords.officialLevels(ems?.marken)?.contains("cm (Stufe\u{00A0}2) und"), true)
        expect("Kurve einer Woche", SoilWords.points(ems?.verlauf).count, 168)
        if let marks = ems?.marken {
            expect("Mittel in der Mitte", SoilWords.place(marks.mwCm, marks), 0.5)
            expect("über dem Hochwasser am Rand", SoilWords.place(marks.mhwCm + 50, marks), 1)
            expect("unter dem Niedrigwasser am Rand", SoilWords.place(marks.mnwCm - 50, marks), 0)
        }
        let frost = try self.answer("mock_boden_szenario_frost", as: SoilResponse.self).boden
        expect("gefroren", frost?.frost?.gefroren, true)
        expect("Frosttiefe", SoilWords.points(frost?.verlauf?.datum ?? [], frost?.verlauf?.frostCm).map(\.value).max(), 12)
    }

    private mutating func bestTime() throws {
        let answer = try answer("mock_beste_zeit", as: BestTimeResponse.self)
        expect("fünf Tätigkeiten", answer.taetigkeiten.map(\.id), ["spaziergang", "rennrad", "laufen", "waesche", "sterne"])
        expect("das Rennrad zuerst", answer.bikeFirst.map(\.id), ["rennrad", "spaziergang", "laufen", "waesche", "sterne"])
        let now = time("2026-11-04T17:43+01:00")
        let bike = answer.taetigkeiten.first { $0.id == BestTimeWords.bike }
        expect("morgen", bike?.open(at: now).first.flatMap { BestTimeWords.day($0, reference: now) }, "Morgen")
        let after = time("2026-11-12T00:00+01:00")
        expect("vorbei ist vorbei", bike?.open(at: after).count, 0)
        expect("und das steht da", bike?.closedText(at: after), "Die besten Zeiten sind schon vorbei.")
        expect("und kurz auf der Startseite", bike?.closedWord(at: after), "schon vorbei")
        func empty(_ text: String?) -> BestTimeResponse.Activity {
            BestTimeResponse.Activity(id: "laufen", name: "Laufen", satz: text, fenster: [], andereTage: nil, regel: nil)
        }
        expect("nicht bewertet ist nicht schlecht", [empty("Dafür fehlen gerade Daten."), empty(nil), empty("Bis Sonntag zu warm, über 25 °C.")].map { $0.closedWord(at: now) },
               ["keine Daten", "keine Daten", "kein gutes Fenster"])
        expect("Himmelsrichtung in Worten", BestTimeWords.reason("Hinweg gegen den Wind Richtung O, Rückweg mit Rückenwind"), "Hinweg gegen den Wind Richtung Ost, Rückweg mit Rückenwind")
        let line = BestTimeWords.split("Sa: Regenrisiko bis 70 %")
        expect("Tag und Grund", [line.day, line.why], ["Sa", "Regenrisiko bis 70 %"])
    }

    /// The example answer with rain on the way of one height only.
    private func rainOnTheWay(in id: String) throws -> AirPathResponse {
        let file = try Data(contentsOf: URL(fileURLWithPath: "\(folder)/mock_zugweg.json"))
        var json = try JSONSerialization.jsonObject(with: file) as? [String: Any] ?? [:]
        json["hoehen"] = (json["hoehen"] as? [[String: Any]])?.map { height -> [String: Any] in
            var height = height
            if height["id"] as? String == id { height["regen_auf_dem_weg"] = ["satz": "Es regnet."] }
            return height
        }
        return try APIClient.decode(JSONSerialization.data(withJSONObject: json), as: AirPathResponse.self)
    }

    private mutating func airPath() throws {
        let answer = try answer("mock_zugweg", as: AirPathResponse.self)
        let now = time("2026-11-04T17:43+01:00")
        expect("drei Höhen", answer.hoehen.map(\.label), ["750 m", "1,5 km", "3 km"])
        guard let height = answer.hoehen.first(where: { $0.id == AirPathWords.firstHeight }) else { return expect("mittlere Höhe", false, true) }
        let points = height.coming(at: now)
        expect("48 Stunden", points.count, 48)
        let first = AirPathWords.firstIndex(points, reference: now)
        expect("die erste Stunde ist sechs voraus", points[first].zeit, "2026-11-05T00:00+01:00")
        expect("Ankunft in Worten", points[first].arrival.map { [AirPathWords.hour($0, reference: now), AirPathWords.ahead($0, reference: now)] }, ["Do 0\u{00A0}Uhr", "in 6 Stunden"])
        expect("vergangene Stunden fallen weg", height.coming(at: time("2026-11-05T12:30+01:00")).first?.zeit, "2026-11-05T13:00+01:00")
        expect("eine abgelaufene Antwort hat keine", height.coming(at: time("2026-11-08T12:30+01:00")).count, 0)
        let home = AirPathShape.Spot(lat: 51.9, lon: 8.4)
        let lines = AirPathShape.lines(points, home: home)
        expect("der Weg beginnt hier", lines.first?.first, home)
        let torn = points.filter { $0.abgerissen == true }.count
        expect("jeder Abriss beginnt eine Linie", lines.count <= torn + 1, true)
        expect("der Weg einer Stunde endet hier", AirPathShape.way(points[first]).last, home)
        if let box = AirPathShape.opening(points, home: home, reference: now) {
            expect("die Karte zeigt den Ort", box.south < home.lat && box.north > home.lat && box.west < home.lon && box.east > home.lon, true)
            expect("und beginnt nicht beim halben Kontinent", box.east - box.west < 25, true)
        } else {
            expect("Ausschnitt", false, true)
        }
        expect("andere Höhen derselben Stunde", AirPathWords.others(answer.hoehen, except: height.id, at: points[first].zeit).map(\.height.id), ["unten", "oben"])
        expect("Art der Luft nur einmal", (answer.luftmasse ?? []).map { AirPathWords.massText($0).hasSuffix("\($0.art ?? "").") }, [false, false, false])
        expect("Satz ohne Art endet richtig", answer.luftmasse?.last.map { AirPathWords.massText($0).hasSuffix("Sie zog nur über Land.") }, true)
        expect("Modell und Lauf", [AirPathWords.run("GFS Lauf 12 UTC"), AirPathWords.run(nil)], ["GFS (Lauf 12 UTC)", "GFS"])
        expect("Entfernungen ohne falsche Genauigkeit", [4, 43, 201, 1234].map { AirPathWords.roundKm($0) }, [10, 40, 200, 1200])
        let dry = "Die Luft der nächsten 24 Stunden in 750 m Höhe zieht gerade nirgends durch Niederschlag."
        expect("ohne Regen auf dem Weg", answer.hoehen.first.map { AirPathWords.rain(answer, $0) }, dry)
        let wet = try rainOnTheWay(in: "oben")
        expect("Regen nur in 3 km Höhe", wet.hoehen.map { AirPathWords.rain(wet, $0) }.enumerated().filter { $0.offset != 1 }.map(\.element),
               ["\(dry) In 3 km Höhe ist das anders: Wähle sie über der Karte.", "Es regnet."])
        expect("dort und bei der Ankunft", AirPathWords.warmth(answer, height, points[first], stored: false).map { $0.replacingOccurrences(of: "\u{00A0}", with: " ") },
               "Die Luft, die hier in 1,5 km Höhe ankommt, hat dort 0 °C, bei der Ankunft 4 °C. Unterwegs ändert sich das: Sinkt Luft, wird sie wärmer, steigt sie, wird sie kälter.")
        expect("gleich warm braucht keinen Grund", AirPathWords.warmth(answer, height, points[0], stored: false)?.hasSuffix("etwa genauso viel."), true)
        // a stored answer of yesterday
        let next = time("2026-11-05T10:30+01:00")
        let later = height.coming(at: next)
        func plain(_ text: String?) -> String? { text?.replacingOccurrences(of: "\u{00A0}", with: " ") }
        expect("mit Verbindung der Satz des Servers", AirPathWords.sentence(points[first], told: nil, reference: now), points[first].satz)
        let stored = later.compactMap { plain(AirPathWords.sentence($0, told: answer.told, reference: next)) }
        expect("ohne Verbindung zählt der Tag von heute", stored.first?.hasPrefix("Was um 11 Uhr hier ist, lag gestern um 17:43 Uhr "), true)
        expect("und morgen ist morgen", stored.last?.hasPrefix("Was morgen um 17 Uhr hier ist, lag gestern um 17:43 Uhr "), true)
        expect("kein altes Jetzt", [stored.count, stored.filter { $0.contains("jetzt") }.count], [later.count, 0])
        let masses = AirPathWords.masses(answer.luftmasse, stored: true, reference: next)
        expect("angekommene Luft fällt weg", masses.map(\.inH), [24, 48])
        expect("ihr Weg zählt ab der Ankunft", masses.first.map { plain(AirPathWords.massWay($0)) },
               "Ihr Weg: 3 Tage vor der Ankunft über der Ostsee, 2 Tage vor der Ankunft über Belarus, 1 Tag vor der Ankunft über Tschechien.")
        expect("mit Verbindung bleibt alle Luft", AirPathWords.masses(answer.luftmasse, stored: false, reference: next).count, 3)
        expect("Rest der Kurve", plain(AirPathWords.warmthLeft([(next, 5.4), (time("2026-11-06T18:00+01:00"), 5.2)], reference: next)),
               "In 1,5 km Höhe hat die Luft um 10:30 Uhr 5 °C und morgen um 18 Uhr 5 °C.")
        expect("andere Höhen", plain(AirPathWords.othersText(AirPathWords.others(answer.hoehen, except: height.id, at: points[0].zeit), stored: false)),
               "Zur selben Stunde kommt in anderen Höhen andere Luft an. Sie ist jetzt 15 km im Osten (750 m Höhe) und 15 km im Osten (3 km Höhe).")
        expect("noch nichts berechnet", try self.answer("mock_zugweg_szenario_leer", as: AirPathResponse.self).hoehen.count, 0)
    }

    private mutating func climate() throws {
        let answer = try answer("mock_klima", as: ClimateResponse.self)
        let days = ClimateWords.days(answer.jahr)
        expect("ein Jahr", days.count, 365)
        expect("der erste Tag", days.first?.date, time("2025-11-04T12:00+01:00"))
        expect("Grenzen wie im Satz des Servers", [answer.heute?.p10C, answer.heute?.p90C].map { $0.map { ClimateWords.whole($0) } }, ["6°", "14°"])
        expect("Tage außerhalb", ClimateWords.outside(days)?.hasSuffix("kälter."), true)
        expect("Platz 21 von 146 liegt weit oben", (answer.monat?.temperatur?.position ?? 0) > 0.8, true)
        if let stripes = answer.streifen {
            let last = ClimateWords.stripe(stripes, at: stripes.mittelC.count - 1).replacingOccurrences(of: "\u{00A0}", with: " ")
            expect("letztes Jahr", last, "2025: 10,9 °C, 1,7 K wärmer als 1961 bis 1990")
        }
        expect("Sonnenschein in Stunden", answer.monat?.sonne.map { ClimateWords.value($0).hasSuffix("Stunden") }, true)
    }

    /// The comparison of the example answer with this air pressure yesterday and today at 20 o'clock.
    private func pressure(_ yesterday: Double, _ today: Double) throws -> String? {
        let file = try Data(contentsOf: URL(fileURLWithPath: "\(folder)/mock_messwerte_48.json"))
        var json = try JSONSerialization.jsonObject(with: file) as? [String: Any] ?? [:]
        let times = json["time"] as? [String] ?? []
        json["stations"] = (json["stations"] as? [[String: Any]])?.map { station -> [String: Any] in
            var station = station
            var series = station["series"] as? [String: Any] ?? [:]
            guard series["pressure_msl_hpa"] != nil else { return station }
            series["pressure_msl_hpa"] = times.map { $0.hasPrefix("2026-11-04T20:00") ? today : yesterday }
            station["series"] = series
            return station
        }
        let answer = try APIClient.decode(JSONSerialization.data(withJSONObject: json), as: MeasurementsResponse.self)
        let row = AgainstYesterday(answer, reference: time("2026-11-04T20:40+01:00"))?.rows.first { $0.id == "pressure_msl_hpa" }
        return row.map { "\($0.change), \($0.detail)".replacingOccurrences(of: "\u{00A0}", with: " ") }
    }

    private mutating func yesterday() throws {
        let answer = try answer("mock_messwerte_48", as: MeasurementsResponse.self)
        let now = time("2026-11-04T20:40+01:00")
        let against = AgainstYesterday(answer, reference: now)
        expect("Vergleich um 20 Uhr", against?.hour, time("2026-11-04T20:00+01:00"))
        let warmth = against?.rows.first { $0.id == "temperature_c" }
        expect("gegen gestern", warmth.map { [$0.change, $0.detail].map { $0.replacingOccurrences(of: "\u{00A0}", with: " ") } }, ["2,0 Grad kälter", "heute 5,4 °C, gestern 7,4 °C"])
        expect("Unterschied der gezeigten Werte", try [(1005.4, 1005.8), (1006.1, 1007.5)].map { try pressure($0.0, $0.1) },
               ["1 hPa höher, heute 1006 hPa, gestern 1005 hPa", "2 hPa höher, heute 1008 hPa, gestern 1006 hPa"])
        expect("ein alter Messwert ist nicht jetzt", AgainstYesterday(answer, reference: time("2026-11-04T22:00+01:00")) == nil, true)
        let short = try self.answer("mock_messwerte_24", as: MeasurementsResponse.self)
        let hours = short.time.map { Fmt.parse($0) }
        let before = AgainstYesterday.dayBefore(answer, of: hours)
        expect("der Vortag zu jeder Stunde", before.compactMap { $0 }.count, 24)
        expect("und zur letzten der Wert von gestern", before.last, 7.4)
        expect("24 Stunden reichen nicht bis gestern", AgainstYesterday(short, reference: APIClient.reference(short.generatedAt)) == nil, true)
    }
}
