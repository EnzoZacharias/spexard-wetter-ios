import Foundation

/// Rules of the app that need no screen, checked with the example answers of the repository
/// (day parts, running warnings, end of the radar nowcast, texts). Returns what does not hold.
struct RuleCheck {
    let folder: String
    private(set) var count = 0
    private(set) var problems: [String] = []

    init(folder: String) { self.folder = folder }

    private func answer<T: Decodable>(_ name: String, as type: T.Type) throws -> T {
        try APIClient.decode(Data(contentsOf: URL(fileURLWithPath: "\(folder)/\(name).json")), as: type)
    }

    private mutating func expect<V: Equatable>(_ what: String, _ value: V, _ expected: V) {
        count += 1
        if value != expected { problems.append("\(what): \(value) statt \(expected)") }
    }

    private func time(_ text: String) -> Date { Fmt.parse(text) ?? .distantPast }

    mutating func run() throws {
        try dayParts()
        try warnings()
        try nowcast()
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
        let last = WeatherDerived.dayParts(dry, day: time("2026-11-19"), reference: time("2026-11-04T17:30+01:00"))
        expect("ohne Stundenwerte keine Tagesteile", last.count, 0)
        expect("Gewitter zählt immer", WeatherDerived.partCode([3, 3, 95, 3], precip: 0), 95)
        expect("ein Tropfen macht keinen Regen", WeatherDerived.partCode([61, 3, 3, 3, 3, 3], precip: 0.1), 3)
        expect("Regen mit Menge zählt", WeatherDerived.partCode([61, 61, 3, 3, 3, 3], precip: 1.4), 61)
        let days = WeatherDerived.days(dry, forecast: nil, reference: time("2026-11-04T17:30+01:00"))
        expect("16 Tage ab heute", [days.first?.label, "\(days.count)"], ["Heute", "16"])
    }

    private mutating func warnings() throws {
        let block = try answer("mock_alerts", as: AlertsResponse.self).warnungen
        expect("beide Meldungen laufen", block?.running(at: time("2026-11-04T17:30+01:00")).warnings.count, 1)
        let next = block?.running(at: time("2026-11-05T12:00+01:00"))
        expect("die abgelaufene Warnung fällt weg", next?.warnings.count, 0)
        expect("die Vorabinformation bleibt", next?.preWarnings.count, 1)
    }

    private mutating func nowcast() throws {
        let rain = try answer("mock_nowcast_szenario_regen", as: NowcastResponse.self)
        expect("Regen in Sicht", rain.bringsRain, true)
        expect("das Radar gilt noch", rain.isOver(at: time("2026-11-04T18:00+01:00")), false)
        expect("das Radar ist vorbei", rain.isOver(at: time("2026-11-04T20:30+01:00")), true)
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
