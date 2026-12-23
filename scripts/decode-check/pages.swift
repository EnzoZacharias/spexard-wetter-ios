import Foundation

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
        expect("Entfernungen ohne falsche Genauigkeit", [4, 43, 201, 1234].map { AirPathWords.roundKm($0) }, [10, 40, 200, 1200])
        expect("noch nichts berechnet", try self.answer("mock_zugweg_szenario_leer", as: AirPathResponse.self).hoehen.count, 0)
    }

    private mutating func climate() throws {
        let answer = try answer("mock_klima", as: ClimateResponse.self)
        let days = ClimateWords.days(answer.jahr)
        expect("ein Jahr", days.count, 365)
        expect("der erste Tag", days.first?.date, time("2025-11-04T12:00+01:00"))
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
        expect("24 Stunden reichen nicht bis gestern", AgainstYesterday(short, reference: APIClient.reference(short.generatedAt)) == nil, true)
    }
}
