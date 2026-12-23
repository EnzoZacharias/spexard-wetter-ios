import Foundation

// MARK: - /api/v1/klima

/// Is that normal? The newest day among 109 years, the last month since 1881, the last twelve months
/// against the usual span and one mean temperature per year since 1881.
struct ClimateResponse: Decodable {
    struct Extreme: Decodable {
        let wertC: Double
        let jahr: Int
    }

    /// The calendar day at the old station (daily highs of all years around this date).
    struct Today: Decodable {
        let datum: String?
        let jahre: Int?
        @Lenient var p10C: Double?
        @Lenient var p50C: Double?
        @Lenient var p90C: Double?
        @Lenient var rekordHoch: Extreme?
        @Lenient var rekordTief: Extreme?
        let satz: String?
        let rekordSatz: String?
    }

    /// The newest measured day of a station of today.
    struct Day: Decodable {
        let datum: String?
        let station: String?
        @Lenient var hochC: Double?
        @Lenient var tiefC: Double?
        /// "kalt" | "normal" | "warm"
        let klasse: String?
        let satz: String?
    }

    /// Place of a month among all years.
    struct Rank: Decodable {
        let wert: Double
        let einheit: String?
        let seit: Int?
        let jahre: Int
        /// 1 = warmest, wettest, sunniest.
        let rangVonOben: Int
        let text: String?

        /// 0 = coldest, driest or least sunny year, 1 = the other end.
        var position: Double {
            jahre > 1 ? min(max(Double(jahre - rangVonOben) / Double(jahre - 1), 0), 1) : 0.5
        }
    }

    struct Month: Decodable {
        let name: String?
        let gebiet: String?
        @Lenient var temperatur: Rank?
        @Lenient var niederschlag: Rank?
        @Lenient var sonne: Rank?
        let satz: String?
    }

    /// Daily highs of the last 365 days with the usual span of each date.
    struct Year: Decodable {
        let von: String
        let hochC: Series<Double>
        let p10C: Series<Double>
        let p90C: Series<Double>
    }

    struct Reference: Decodable {
        let von: Int
        let bis: Int
        let mittelC: Double
    }

    /// Mean temperature of every year from `von` on.
    struct Stripes: Decodable {
        let von: Int
        let mittelC: [Double]
        let bezug: Reference
        let satz: String?
    }

    let generatedAt: String?
    @Lenient var heute: Today?
    @Lenient var tag: Day?
    @Lenient var monat: Month?
    @Lenient var jahr: Year?
    @Lenient var streifen: Stripes?
    let hinweis: String?
    let sourceErrors: [SourceProblem]?
    let attribution: [String]?
}

extension Endpoint {
    static let climate = Endpoint(path: "/api/v1/klima", mock: "mock_klima")
}

enum ClimateWords {
    struct Day: Identifiable, Equatable {
        /// Noon of the day.
        let date: Date
        let high: Double?
        let low10: Double
        let high90: Double

        var id: Date { date }
    }

    static func days(_ year: ClimateResponse.Year?) -> [Day] {
        guard let year, let start = Fmt.parse(year.von) else { return [] }
        return year.p10C.values.indices.compactMap { i in
            guard let low = year.p10C[i], let high = year.p90C[i],
                  let day = Fmt.calendar.date(byAdding: .day, value: i, to: start) else { return nil }
            return Day(date: day.addingTimeInterval(12 * 3600), high: year.hochC[i], low10: low, high90: high)
        }
    }

    /// "An 71 von 364 Tagen war es wärmer als dieser Bereich, an 9 kälter."
    static func outside(_ days: [Day]) -> String? {
        let known = days.filter { $0.high != nil }
        guard !known.isEmpty else { return nil }
        let warm = known.filter { ($0.high ?? 0) > $0.high90 }.count
        let cold = known.filter { ($0.high ?? 0) < $0.low10 }.count
        return "An \(warm) von \(known.count) Tagen war es wärmer als dieser Bereich, an \(cold) kälter."
    }

    /// A limit in whole degrees, a half rounded to the even number like in the sentences of the server
    /// ("zwischen 6 und 14 °C" for 5.5 and 14.5).
    static func whole(_ value: Double) -> String { Fmt.temp(value.rounded(.toNearestOrEven)) }

    /// "11,3 °C", "105 mm", "130 Stunden"
    static func value(_ rank: ClimateResponse.Rank) -> String {
        switch rank.einheit {
        case "h": return Fmt.value(rank.wert, 0, "Stunden")
        case "°C": return Fmt.value(rank.wert, 1, "°C")
        default: return Fmt.value(rank.wert, 0, rank.einheit ?? "")
        }
    }

    /// "2025: 11,0 °C, 1,8 K wärmer als 1961 bis 1990"
    static func stripe(_ stripes: ClimateResponse.Stripes, at index: Int) -> String {
        guard stripes.mittelC.indices.contains(index) else { return "" }
        let mean = stripes.mittelC[index]
        let difference = ((mean - stripes.bezug.mittelC) * 10).rounded() / 10
        let year = "\(stripes.von + index): \(Fmt.value(mean, 1, "°C"))"
        if difference == 0 { return "\(year), so warm wie \(stripes.bezug.von) bis \(stripes.bezug.bis)" }
        return "\(year), \(Fmt.value(abs(difference), 1, "K")) \(difference > 0 ? "wärmer" : "kälter") als \(stripes.bezug.von) bis \(stripes.bezug.bis)"
    }
}
