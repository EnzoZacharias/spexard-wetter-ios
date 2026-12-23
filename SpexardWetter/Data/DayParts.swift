import Foundation

/// A quarter of a day ("Nachmittag, 12 bis 18 Uhr") taken from the hourly forecast.
struct DayPart: Identifiable {
    enum Kind: Int, CaseIterable {
        case morning = 6, afternoon = 12, evening = 18, night = 24

        var name: String {
            switch self {
            case .morning: return "Vormittag"
            case .afternoon: return "Nachmittag"
            case .evening: return "Abend"
            case .night: return "Nacht"
            }
        }

        var hours: String {
            switch self {
            case .morning: return "6–12 Uhr"
            case .afternoon: return "12–18 Uhr"
            case .evening: return "18–24 Uhr"
            case .night: return "0–6 Uhr"
            }
        }
    }

    let kind: Kind
    /// "12–18 Uhr", for the part that already runs "noch bis 18 Uhr".
    let hours: String
    let symbol: String
    let low: Double
    let high: Double
    /// Sum of the hours in mm.
    let precip: Double?
    /// The same sum of the wettest models: tells "dry in every model" from "a drop in one of them".
    let wettest: Double?
    /// Highest chance of one hour in percent (only while the ensemble reaches).
    let rainProb: Double?
    /// Strongest hourly gust in the mean of the models in km/h.
    let gust: Double?

    var id: Int { kind.rawValue }

    var tempText: String {
        let lo = Fmt.temp(low)
        let hi = Fmt.temp(high)
        return lo == hi ? hi : "\(lo) bis \(hi)"
    }

    /// "1,2 mm", "bis 40 %" (chance without an amount), "kaum Regen" or "trocken".
    var rainText: String {
        if let precip, precip >= 0.1 { return Fmt.precip(precip) }
        if let rainProb { return rainProb >= 10 ? "bis \(Fmt.percent(rainProb))" : "trocken" }
        guard precip != nil, let wettest else { return "–" }
        return wettest >= 0.1 ? "kaum Regen" : "trocken"
    }

    var isWet: Bool { (precip ?? 0) >= 0.1 || (rainProb ?? 0) >= 10 }

    var spoken: String {
        var text = "\(kind.name), \(hours): \(tempText)"
        if let precip, precip >= 0.1 {
            text += ", \(Fmt.precip(precip)) Regen oder Schnee"
        } else {
            text += isWet ? ", Regenrisiko \(rainText)" : (rainText == "–" ? "" : ", \(rainText)")
        }
        if let gust, gust >= 45 { text += ", Böen bis \(Fmt.wind(gust))" }
        return text
    }
}

extension WeatherDerived {
    /// The parts of the day that starts at `day` and the night after it, from `reference` on. Parts
    /// with less than two hours left or without hourly forecast are left out.
    static func dayParts(_ answer: HoursResponse?, day: Date, reference: Date) -> [DayPart] {
        guard let answer else { return [] }
        let h = answer.hours
        let times: [Date?] = (0..<h.time.count).map { Fmt.parse(h.time[$0]) }
        let now = Fmt.calendar.dateInterval(of: .hour, for: reference)?.start ?? reference
        return DayPart.Kind.allCases.compactMap { kind -> DayPart? in
            // by the clock, so that days of 23 or 25 hours fit too
            guard let begin = clockTime(kind.rawValue, after: day), let end = clockTime(kind.rawValue + 6, after: day) else { return nil }
            let start = max(begin, now)
            let hoursLeft = Int(end.timeIntervalSince(start) / 3600)
            guard hoursLeft >= 2 else { return nil }
            var temps: [Double] = []
            var codes: [Int] = []
            var rain: [Double] = []
            var most: [Double] = []
            var chances: [Double] = []
            var gusts: [Double] = []
            for (i, time) in times.enumerated() {
                guard let time, time >= start, time <= end else { continue }
                if let t = h.tC[i] { temps.append(t) }
                guard time > start else { continue }
                // rain, gusts and the symbol of an hour stand at its end
                if let code = h.symbol[i] { codes.append(code) }
                if let mm = h.precipMm[i] { rain.append(mm) }
                if let mm = h.precipMaxMm?[i] { most.append(mm) }
                if let p = h.rainProbPct[i] { chances.append(p) }
                if let g = h.gustKmh?[i] { gusts.append(g) }
            }
            guard temps.count >= hoursLeft, let low = temps.min(), let high = temps.max() else { return nil }
            let sum = rain.isEmpty ? nil : rain.reduce(0, +)
            let middle = start.addingTimeInterval(end.timeIntervalSince(start) / 2)
            return DayPart(
                kind: kind,
                hours: start > begin ? "noch bis \(kind == .night ? 6 : kind.rawValue + 6) Uhr" : kind.hours,
                symbol: WeatherSymbol.name(code: partCode(codes, precip: sum ?? 0), night: isNight(at: middle, sun: answer.sun)),
                low: low,
                high: high,
                precip: sum,
                wettest: most.isEmpty ? nil : most.reduce(0, +),
                rainProb: chances.max(),
                gust: gusts.max()
            )
        }
    }

    /// "18" on the day itself, "30" = 6 o'clock on the next day.
    private static func clockTime(_ hour: Int, after day: Date) -> Date? {
        guard let date = Fmt.calendar.date(byAdding: .day, value: hour / 24, to: Fmt.calendar.startOfDay(for: day)) else { return nil }
        return Fmt.calendar.date(bySettingHour: hour % 24, minute: 0, second: 0, of: date)
    }

    /// The weather of several hours in one code: thunder always, rain or snow when there is an
    /// amount or when it fills half of the hours, else the most frequent sky.
    static func partCode(_ codes: [Int], precip: Double) -> Int? {
        if let thunder = codes.filter({ $0 >= 95 }).max() { return thunder }
        let wet = codes.filter { $0 >= 51 }
        if !wet.isEmpty, precip >= 0.2 || wet.count * 2 >= codes.count { return mostFrequent(wet) }
        return mostFrequent(codes.filter { $0 < 51 }) ?? mostFrequent(codes)
    }

    private static func mostFrequent(_ codes: [Int]) -> Int? {
        Dictionary(grouping: codes, by: { $0 }).max { ($0.value.count, $0.key) < ($1.value.count, $1.key) }?.key
    }
}
