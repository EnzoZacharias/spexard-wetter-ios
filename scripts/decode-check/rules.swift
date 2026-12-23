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
        let gauges = answer.pegel?.orte ?? []
        expect("Pegel", gauges.map(\.gewaesser), ["Dalke", "Ölbach", "Ems", "Lutter"])
        expect("steht", SoilWords.trend(gauges.first?.trend), "seit 6 Stunden gleich")
        let ems = gauges.first { $0.id == "ems" }
        expect("fällt", SoilWords.trend(ems?.trend).map { $0.replacingOccurrences(of: "\u{00A0}", with: " ") }, "fällt, 6 cm in 6 Stunden")
        expect("nur die Ems hat Informationswerte", gauges.filter { SoilWords.officialLevels($0.marken) != nil }.map(\.id), ["ems"])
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
        expect("Himmelsrichtung in Worten", BestTimeWords.reason("Hinweg gegen den Wind Richtung O, Rückweg mit Rückenwind"), "Hinweg gegen den Wind Richtung Ost, Rückweg mit Rückenwind")
        let line = BestTimeWords.split("Sa: Regenrisiko bis 70 %")
        expect("Tag und Grund", [line.day, line.why], ["Sa", "Regenrisiko bis 70 %"])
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

    private mutating func yesterday() throws {
        let answer = try answer("mock_messwerte_48", as: MeasurementsResponse.self)
        let now = time("2026-11-04T20:40+01:00")
        let against = AgainstYesterday(answer, reference: now)
        expect("Vergleich um 20 Uhr", against?.hour, time("2026-11-04T20:00+01:00"))
        let warmth = against?.rows.first { $0.id == "temperature_c" }
        expect("gegen gestern", warmth.map { [$0.change, $0.detail].map { $0.replacingOccurrences(of: "\u{00A0}", with: " ") } }, ["2,0 Grad kälter", "heute 5,4 °C, gestern 7,4 °C"])
        expect("ein alter Messwert ist nicht jetzt", AgainstYesterday(answer, reference: time("2026-11-04T22:00+01:00")) == nil, true)
        let short = try self.answer("mock_messwerte_24", as: MeasurementsResponse.self)
        let hours = short.time.map { Fmt.parse($0) }
        let before = AgainstYesterday.dayBefore(answer, of: hours)
        expect("der Vortag zu jeder Stunde", before.compactMap { $0 }.count, 24)
        expect("und zur letzten der Wert von gestern", before.last, 7.4)
        expect("24 Stunden reichen nicht bis gestern", AgainstYesterday(short, reference: APIClient.reference(short.generatedAt)) == nil, true)
    }
}
