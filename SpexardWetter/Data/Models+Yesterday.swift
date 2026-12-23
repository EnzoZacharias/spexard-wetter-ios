import Foundation

/// "2,0 Grad kälter als gestern um diese Zeit": two readings of one station at the same full hour.
/// Never the own sensor against a station or two stations, that would compare places instead of days.
struct AgainstYesterday: Equatable {
    struct Row: Equatable, Identifiable {
        let id: String
        let label: String
        /// "2,0 Grad kälter"
        let change: String
        /// "heute 3,2 °C, gestern 5,2 °C"
        let detail: String
        let station: String
    }

    let hour: Date
    let rows: [Row]

    /// "Station Bielefeld-Deppendorf (Temperatur, Taupunkt), Guetersloh/Ems (Wind)"
    var stations: String {
        var names: [String] = []
        for row in rows where !names.contains(row.station) { names.append(row.station) }
        let parts = names.map { name in "\(name) (\(rows.filter { $0.station == name }.map(\.label).joined(separator: ", ")))" }
        return "Gemessen an: \(parts.joined(separator: ", "))"
    }

    /// An older reading is not "at this time" any more.
    private static let maxAge: TimeInterval = 90 * 60

    private struct Measure {
        let key: String
        let label: String
        let unit: String
        let decimals: Int
        /// Below this difference both count as equal.
        let same: Double
        let more: String
        let less: String
        let equal: String
    }

    private static let measures = [
        Measure(key: "temperature_c", label: "Temperatur", unit: "°C", decimals: 1, same: 0.3, more: "wärmer", less: "kälter", equal: "so warm wie gestern"),
        Measure(key: "dew_point_c", label: "Taupunkt", unit: "°C", decimals: 1, same: 0.3, more: "höher, feuchtere Luft", less: "tiefer, trockenere Luft", equal: "wie gestern"),
        Measure(key: "pressure_msl_hpa", label: "Luftdruck", unit: "hPa", decimals: 0, same: 1, more: "höher", less: "tiefer", equal: "wie gestern"),
        Measure(key: "wind_speed_kmh", label: "Wind", unit: "km/h", decimals: 0, same: 3, more: "stärker", less: "schwächer", equal: "wie gestern"),
    ]

    /// From an answer that reaches back at least 25 hours; nil without a current reading.
    init?(_ answer: MeasurementsResponse, reference: Date) {
        let times = answer.time.map { Fmt.parse($0) }
        // the newest hour with a temperature, the other values are taken at the same time
        let warmth = answer.series("temperature_c")?.values ?? []
        let known = times.indices.filter { i in
            guard let at = times[i], at <= reference, reference.timeIntervalSince(at) <= Self.maxAge else { return false }
            return warmth.indices.contains(i) && warmth[i] != nil
        }
        guard let now = known.max(), let at = times[now],
              let before = Fmt.calendar.date(byAdding: .day, value: -1, to: at),
              let then = times.firstIndex(of: before) else { return nil }
        rows = Self.measures.compactMap { Self.row($0, answer, now: now, then: then) }
        hour = at
        if rows.isEmpty { return nil }
    }

    private static func row(_ measure: Measure, _ answer: MeasurementsResponse, now: Int, then: Int) -> Row? {
        guard let found = answer.series(measure.key), found.values.indices.contains(max(now, then)),
              let today = found.values[now], let yesterday = found.values[then] else { return nil }
        // from the values as they are shown, so that the difference fits them
        let factor = pow(10, Double(measure.decimals))
        let difference = ((today * factor).rounded() - (yesterday * factor).rounded()) / factor
        let unit = measure.unit == "°C" ? "Grad" : measure.unit
        let change = abs(difference) < measure.same
            ? measure.equal
            : "\(Fmt.value(abs(difference), measure.decimals, unit)) \(difference > 0 ? measure.more : measure.less)"
        let detail = "heute \(Fmt.value(today, measure.decimals, measure.unit)), gestern \(Fmt.value(yesterday, measure.decimals, measure.unit))"
        return Row(id: measure.key, label: measure.label, change: change, detail: detail, station: found.station.name ?? found.station.id)
    }

    /// The temperatures 24 hours before each of `times`, for a line behind today's curve.
    static func dayBefore(_ answer: MeasurementsResponse, of times: [Date?]) -> [Double?] {
        var known: [Date: Double] = [:]
        for (at, value) in zip(answer.time, answer.series("temperature_c")?.values ?? []) {
            if let at = Fmt.parse(at), let value { known[at] = value }
        }
        return times.map { at in
            guard let at, let before = Fmt.calendar.date(byAdding: .day, value: -1, to: at) else { return nil }
            return known[before]
        }
    }
}
