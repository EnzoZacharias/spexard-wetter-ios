import Foundation

// MARK: - /api/v1/strasse

/// Road surface of the three nearest DWD road weather stations (SWSMOS), 72 hours, October to April.
struct RoadResponse: Decodable {
    struct Station: Decodable, Identifiable {
        let id: String
        let name: String
        /// "Straße" or "Brücke".
        let art: String?
        @Lenient var entfernungKm: Double?
        let richtung: String?
        let zeit: [String]
        let strasseC: Series<Double>?
        let luftC: Series<Double>?
        let taupunktC: Series<Double>?
        /// "trocken", "feucht", "Schnee", "Reif", "überfrierende Nässe", "Glatteis".
        let zustand: Series<String>?

        var title: String { art == "Brücke" ? "Brücke \(name)" : name }
    }

    /// The worst ice of the next 48 hours, else the frost of the surface.
    struct Notice: Decodable {
        let text: String
        let von: String?
        let bis: String?
        /// "glatteis", "ueberfrierend", "schnee", "reif", "frost".
        let art: String?
        /// "hinweis" or "achtung" (the road gets slippery).
        let stufe: String?
        @Lenient var strasseMinC: Double?
    }

    let generatedAt: String?
    let aktiv: Bool?
    let lauf: String?
    let orte: [Station]
    let hinweis: Notice?
    let satz: String?
    let sourceErrors: [SourceProblem]?
    let attribution: [String]?

    var reference: Date { APIClient.reference(generatedAt) }
}

extension RoadResponse.Notice {
    /// "Glatteis möglich", "Überfrierende Nässe" ...
    var word: String {
        switch art {
        case "glatteis": return "Glatteis möglich"
        case "ueberfrierend": return "Überfrierende Nässe"
        case "schnee": return "Schnee auf der Straße"
        case "reif": return "Reif auf der Straße"
        case "frost": return "Straße unter 0 °C"
        default: return "Glätte möglich"
        }
    }

    /// "Mi 20 bis Do 10 Uhr"
    var when: String? {
        guard let a = Fmt.parse(von), let b = Fmt.parse(bis) else { return nil }
        let sameDay = Fmt.calendar.isDate(a, inSameDayAs: b)
        let end = sameDay ? Fmt.hour(b) : "\(Fmt.weekdayShort(b)) \(Fmt.hour(b))"
        return "\(Fmt.weekdayShort(a)) \(Fmt.hour(a)) bis \(end) Uhr"
    }

    var isIce: Bool { stufe == "achtung" }

    /// The text without its first two parts, which `word` and `when` say already ("Glatteis möglich,
    /// Mi 20 Uhr bis Do 10 Uhr, Brücke am Autobahnkreuz Bielefeld, Fahrbahn bis −0,6 °C.").
    var details: String {
        let parts = text.components(separatedBy: ", ")
        guard when != nil, parts.count > 2, parts[1].contains("Uhr") else { return text }
        let rest = parts.dropFirst(2).joined(separator: ", ")
        return rest.prefix(1).uppercased() + rest.dropFirst()
    }

    /// The hours of the notice have passed (a stored answer).
    func isOver(at date: Date) -> Bool {
        guard let end = Fmt.parse(bis) else { return false }
        return end < date
    }
}

/// One hour over all stations: coldest and warmest surface and the coldest air.
struct RoadHour: Identifiable {
    let id: Int
    let date: Date
    let low: Double?
    let high: Double?
    let air: Double?
}

extension RoadResponse {
    /// The next 48 hours from the current hour on.
    var hours: [RoadHour] {
        guard let base = orte.first?.zeit else { return [] }
        let from = reference.addingTimeInterval(-3600)
        let until = from.addingTimeInterval(49 * 3600)
        var out: [RoadHour] = []
        for (i, stamp) in base.enumerated() {
            guard let date = Fmt.parse(stamp), date >= from, date <= until else { continue }
            var surface: [Double] = []
            var air: [Double] = []
            for station in orte where station.zeit.indices.contains(i) && station.zeit[i] == stamp {
                if let v = station.strasseC?[i] { surface.append(v) }
                if let v = station.luftC?[i] { air.append(v) }
            }
            out.append(RoadHour(id: i, date: date, low: surface.min(), high: surface.max(), air: air.min()))
        }
        return out
    }

    /// Coldest hour of one station and its worst state within the shown hours.
    func summary(of station: Station, within range: ClosedRange<Date>) -> (min: Double?, at: Date?, worst: String?) {
        var low: Double?
        var at: Date?
        var states: Set<String> = []
        for (i, stamp) in station.zeit.enumerated() {
            guard let date = Fmt.parse(stamp), range.contains(date) else { continue }
            if let v = station.strasseC?[i], v < (low ?? Double.infinity) {
                low = v
                at = date
            }
            if let state = station.zustand?[i] { states.insert(state) }
        }
        let worst = RoadState.order.first { states.contains($0) }
        return (low, at, worst)
    }
}

/// The states of the road surface, the worst first.
enum RoadState {
    static let order = ["Glatteis", "überfrierende Nässe", "Schnee", "Reif", "feucht", "trocken"]

    static func text(_ state: String) -> String {
        switch state {
        case "trocken": return "bleibt trocken"
        case "feucht": return "zeitweise feucht"
        default: return state
        }
    }
}

extension Endpoint {
    static let road = Endpoint(path: "/api/v1/strasse", mock: "mock_strasse")
}
