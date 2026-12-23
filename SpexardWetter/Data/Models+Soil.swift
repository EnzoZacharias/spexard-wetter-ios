import Foundation

// MARK: - /api/v1/boden

/// Soil and rivers: what the DWD calculates for the ground (watering, frost, warmth) and the levels
/// of the small rivers around. All sentences and limits come from the server.
struct SoilResponse: Decodable {
    struct Station: Decodable {
        let name: String?
        @Lenient var entfernungKm: Double?
    }

    struct Watering: Decodable {
        /// "ja" | "bald" | "nein" | "unbekannt"
        let antwort: String?
        let satz: String?
    }

    struct Frost: Decodable {
        let gefroren: Bool?
        @Lenient var tiefeCm: Double?
        let satz: String?
    }

    struct Depth: Decodable, Identifiable {
        let cm: Int
        @Lenient var tempC: Double?

        var id: Int { cm }
        var label: String { cm == 100 ? "1 m" : "\(cm) cm" }
    }

    struct Warmth: Decodable {
        let satz: String?
        let tiefen: [Depth]?
    }

    struct Water: Decodable {
        /// Share of the water plants can use, in the upper 60 cm.
        @Lenient var sandPct: Double?
        @Lenient var lehmPct: Double?
        let klasse: String?
        @Lenient var verdunstung7tMm: Double?
    }

    /// Class of the DWD from `abPct` up to (not including) `bisPct`.
    struct WaterClass: Decodable, Identifiable {
        let abPct: Double
        let bisPct: Double?
        let name: String

        var id: Double { abPct }
    }

    struct DayValue: Decodable {
        let datum: String
        let wert: Double
    }

    struct Year: Decodable {
        @Lenient var trockenster: DayValue?
        @Lenient var tiefsterFrost: DayValue?
    }

    /// One value per day since 1 January.
    struct Course: Decodable {
        let datum: [String]
        let sandPct: Series<Double>?
        let lehmPct: Series<Double>?
        let t5C: Series<Double>?
        let t100C: Series<Double>?
        let frostCm: Series<Double>?
    }

    struct OutlookDay: Decodable, Identifiable {
        let datum: String
        let minC: Double
        let maxC: Double

        var id: String { datum }
    }

    /// Model value of another depth, not to be joined with the values of the DWD.
    struct Outlook: Decodable {
        let tiefeCm: Int?
        let satz: String?
        let tage: [OutlookDay]?
        let hinweis: String?
    }

    struct Soil: Decodable {
        let station: Station?
        let hinweis: String?
        let tag: String?
        let alterTage: Int?
        let satz: String?
        let giessen: Watering?
        let frost: Frost?
        let waerme: Warmth?
        let wasser: Water?
        let klassen: [WaterClass]?
        let jahr: Year?
        let verlauf: Course?
        @Lenient var ausblick: Outlook?
    }

    struct Trend: Decodable {
        /// "steigt" | "fällt" | "gleich"
        let wort: String
        @Lenient var aenderungCm: Double?
        let stunden: Int?
    }

    /// Long-term levels: mean low, mean and mean high water, official information levels (Ems).
    struct Marks: Decodable {
        let mnwCm: Double
        let mwCm: Double
        let mhwCm: Double
        let infoCm: [Double]?
    }

    struct Week: Decodable {
        let minCm: Double
        let maxCm: Double
    }

    struct GaugeCourse: Decodable {
        let beginn: String
        let schrittMin: Int
        let cm: Series<Double>
    }

    struct Gauge: Decodable, Identifiable {
        let id: String
        let gewaesser: String
        let pegel: String?
        @Lenient var entfernungKm: Double?
        /// "ok" | "alt" (older than 3 hours) | "still" | "fehlt"
        let status: String?
        @Lenient var standCm: Double?
        let standText: String?
        let satz: String?
        let vergleich: String?
        @Lenient var trend: Trend?
        /// Official flood class, only for the Ems above its mean high water.
        let klasse: String?
        @Lenient var marken: Marks?
        @Lenient var woche: Week?
        @Lenient var verlauf: GaugeCourse?
    }

    struct Portal: Decodable {
        let text: String?
        let link: String?
    }

    struct Gauges: Decodable {
        let satz: String?
        let orte: [Gauge]?
        let amtlich: Portal?
    }

    let generatedAt: String?
    let boden: Soil?
    let pegel: Gauges?
    let sourceErrors: [SourceProblem]?
    let attribution: [String]?
}

extension Endpoint {
    static let soil = Endpoint(path: "/api/v1/boden", mock: "mock_boden")
}

/// Rows and texts of the soil screen that need no view.
enum SoilWords {
    struct Point: Identifiable, Equatable {
        let date: Date
        let value: Double

        var id: Date { date }
    }

    /// One point per day at noon, the newest `last` days.
    static func points(_ days: [String], _ values: Series<Double>?, last: Int = .max) -> [Point] {
        let from = last >= days.count ? 0 : days.count - last
        return (from..<days.count).compactMap { i in
            guard let start = Fmt.parse(days[i]), let value = values?[i] else { return nil }
            return Point(date: start.addingTimeInterval(12 * 3600), value: value)
        }
    }

    /// Hourly values of a gauge.
    static func points(_ course: SoilResponse.GaugeCourse?) -> [Point] {
        guard let course, let start = Fmt.parse(course.beginn) else { return [] }
        return course.cm.values.enumerated().compactMap { i, cm in
            cm.map { Point(date: start.addingTimeInterval(Double(i * course.schrittMin * 60)), value: $0) }
        }
    }

    /// "Letzter berechneter Tag: Di 3.11." and, from two days on, how old it is.
    static func stand(_ soil: SoilResponse.Soil) -> String? {
        guard let day = Fmt.parse(soil.tag) else { return nil }
        let text = "Letzter berechneter Tag: \(Fmt.weekdayShort(day)) \(Fmt.dayMonth(day))"
        guard let age = soil.alterTage, age >= 2 else { return text }
        return "\(text), \(age) Tage alt."
    }

    /// Driest day and deepest frost of the year. The server names the driest day of sandy soil only: for
    /// another kind it comes from its `points`, like there from 30 days on.
    static func year(_ year: SoilResponse.Year?, other points: [Point]? = nil) -> String? {
        var parts: [String] = []
        if let dry = driest(year, other: points) {
            parts.append("Am trockensten war es dieses Jahr am \(Fmt.dayMonth(dry.date)) mit \(Fmt.percent(dry.value)).")
        }
        if let frost = year?.tiefsterFrost, let day = Fmt.parse(frost.datum) {
            parts.append("Am tiefsten gefroren war der Boden am \(Fmt.dayMonth(day)): \(Fmt.value(frost.wert, 0, "cm")).")
        }
        return parts.isEmpty ? nil : parts.joined(separator: " ")
    }

    private static func driest(_ year: SoilResponse.Year?, other points: [Point]?) -> Point? {
        if let points { return points.count >= 30 ? points.min { $0.value < $1.value } : nil }
        guard let dry = year?.trockenster, let day = Fmt.parse(dry.datum) else { return nil }
        return Point(date: day, value: dry.wert)
    }

    /// "steigt, 6 cm in 6 Stunden"; a level that stays needs no number.
    static func trend(_ trend: SoilResponse.Trend?) -> String? {
        guard let trend else { return nil }
        let hours = "\(trend.stunden ?? 6) Stunden"
        guard trend.wort != "gleich", let change = trend.aenderungCm else { return "seit \(hours) gleich" }
        return "\(trend.wort), \(Fmt.value(abs(change), 0, "cm")) in \(hours)"
    }

    /// The official levels of the Ems.
    static func officialLevels(_ marks: SoilResponse.Marks?) -> String? {
        guard let info = marks?.infoCm, info.count >= 3 else { return nil }
        let levels = info.prefix(3).enumerated().map { "\(Fmt.value($1, 0, "cm")) (Stufe\u{00A0}\($0 + 1))" }
        return Fmt.keepUnits("Das Land informiert hier ab \(levels[0]), \(levels[1]) und \(levels[2]).")
    }

    /// Place of a level on a bar from mean low (0) over the mean (half) to mean high water (1), so that
    /// brooks and rivers can be read the same way.
    static func place(_ level: Double, _ marks: SoilResponse.Marks) -> Double {
        func part(_ from: Double, _ to: Double) -> Double { to > from ? (level - from) / (to - from) : 0 }
        let at = level <= marks.mwCm ? part(marks.mnwCm, marks.mwCm) / 2 : 0.5 + part(marks.mwCm, marks.mhwCm) / 2
        return min(max(at, 0), 1)
    }
}
