import Foundation

// MARK: - /api/v1/messkarte

/// The latest values of about 290 DWD stations in and around NRW in nine quantities, with the server's
/// sentence and ranking lists.
struct StationMapResponse: Decodable {
    struct Place: Decodable {
        let label: String?
        @Lenient var lat: Double?
        @Lenient var lon: Double?
        @Lenient var elevationM: Double?
    }

    struct MapInfo: Decodable {
        let bounds: RadarResponse.Bounds
    }

    struct Station: Decodable, Identifiable {
        let id: String
        let name: String
        let nrw: Bool?
        /// Two decimals.
        let lat: Double
        let lon: Double
        @Lenient var hoeheM: Double?
        @Lenient var entfernungKm: Double?
        /// Direction seen from home ("NO").
        let richtung: String?
        /// Time of the newest value.
        let zeit: String?
        /// Quantities whose value is older than `zeit`.
        let zeiten: [String: String]?
        /// Only what the station measures; `windrichtung` can be null (a direction that keeps changing).
        let werte: [String: Double?]

        func value(_ quantity: String) -> Double? { werte[quantity] ?? nil }

        func time(_ quantity: String) -> String? { zeiten?[quantity] ?? zeit }
    }

    struct Ranking: Decodable, Identifiable {
        let titel: String
        let ids: [String]

        var id: String { titel }
    }

    struct Quantity: Decodable, Identifiable {
        /// "temperatur", "boe", "wind", "regen", "taupunkt", "sicht", "druck", "schnee", "boden".
        let id: String
        let label: String
        let kurz: String?
        let einheit: String?
        @Lenient var dezimalen: Int?
        /// "aktueller Wert" or "Stunde davor".
        let zeitraum: String?
        let glossar: String?
        /// nil: no colour scale (air pressure).
        let legend: MapsResponse.Legend?
        @Lenient var stationen: Int?
        /// Only stations with a value from `zeitVon` to `zeitBis` compete in `satz` and `listen`.
        let zeitVon: String?
        let zeitBis: String?
        let satz: String?
        let listen: [Ranking]?

        var isHourly: Bool { zeitraum == "Stunde davor" }
    }

    struct Home: Decodable {
        let werte: [String: Double?]?
        let zeit: String?
    }

    let generatedAt: String?
    let location: Place?
    let stand: String?
    let veraltet: Bool?
    let map: MapInfo
    /// Nearest first.
    let stationen: [Station]
    let groessen: [Quantity]
    /// Own sensor, only while its value is fresh.
    let zuhause: Home?
    let sourceErrors: [SourceProblem]?
    let attribution: [String]?

    /// "Now" of the answer: the real clock, or the time of the example data in mock mode.
    var reference: Date {
        (APIClient.isMock ? Fmt.parse(generatedAt) : nil) ?? Date()
    }
}

extension Endpoint {
    static let stationMap = Endpoint(path: "/api/v1/messkarte", mock: "mock_messkarte")
}

/// Wording and colours of the station map (same rules as the website).
enum StationWords {
    /// The instruments measure no further: 75 km stands for everything from there on.
    private static let visibilityLimit: Double = 75

    /// The number on the map: "8,8", "0" for a dry hour, "0,3" or "75+" km.
    static func plate(_ q: StationMapResponse.Quantity, _ value: Double) -> String {
        if q.id == "regen", value == 0 { return "0" }
        if q.id == "sicht" {
            return value >= visibilityLimit ? "75+" : Fmt.number(value, decimals: value < 10 ? 1 : 0)
        }
        return Fmt.number(value, decimals: q.dezimalen ?? 0)
    }

    /// The value with its unit: "8,8 °C", "300 m" of visibility.
    static func value(_ q: StationMapResponse.Quantity, _ value: Double?) -> String {
        guard let value, value.isFinite else { return "keine Messung" }
        if q.id == "sicht", value >= visibilityLimit { return "75 km oder mehr" }
        if q.id == "sicht", value < 1 { return "\(Fmt.number(value * 1000, decimals: 0)) m" }
        return "\(plate(q, value)) \(q.einheit ?? "")"
    }

    /// Where the wind blows to, as an arrow in text form ("\u{FE0E}": never an emoji).
    static func arrow(_ station: StationMapResponse.Station) -> String? {
        guard let speed = station.value("wind"), speed > 0, let from = station.value("windrichtung") else { return nil }
        let arrows = ["\u{2193}", "\u{2199}", "\u{2190}", "\u{2196}", "\u{2191}", "\u{2197}", "\u{2192}", "\u{2198}"]
        let index = Int((from.truncatingRemainder(dividingBy: 360) + 22.5) / 45) % 8
        return arrows[max(index, 0)] + "\u{FE0E}"
    }

    /// "19 km nördlich von Spexard"
    static func whereText(_ station: StationMapResponse.Station, place: String) -> String {
        guard let km = station.entfernungKm else { return "" }
        guard let direction = station.richtung, !direction.isEmpty else { return "\(Fmt.number(km, decimals: 0)) km entfernt" }
        return "\(Fmt.number(km, decimals: 0)) km \(RadarWords.directionWord(direction)) von \(place)"
    }

    /// Some stations report once an hour only: their value belongs to another time than the map.
    static func isOtherTime(_ station: StationMapResponse.Station, _ q: StationMapResponse.Quantity) -> Bool {
        guard let from = q.zeitVon, let to = q.zeitBis, let time = station.time(q.id) else { return false }
        // same format and offset: the text order is the time order
        return time < from || time > to
    }

    /// "Gemessen um 17:20 Uhr", for sums and gusts "Stunde bis 17:00 Uhr".
    static func measured(_ q: StationMapResponse.Quantity, reference: Date) -> String? {
        guard let end = Fmt.parse(q.zeitBis) else { return nil }
        return (q.isHourly ? "Stunde bis " : "Gemessen um ") + clock(end, reference: reference)
    }

    /// "17:20 Uhr", in a stored answer of another day "17:20 Uhr am Di 22.12.".
    static func clock(_ date: Date, reference: Date) -> String {
        let time = "\(Fmt.time(date)) Uhr"
        if Fmt.calendar.isDate(date, inSameDayAs: reference) { return time }
        return "\(time) am \(Fmt.weekdayShort(date)) \(Fmt.dayMonth(date))"
    }

    /// What the height alone does to the temperature, nil for a station about as high as home.
    static func heightText(_ station: StationMapResponse.Station, home: Double?, place: String) -> String? {
        guard let height = station.hoeheM, let home, abs(height - home) >= 150 else { return nil }
        let climb = height - home
        let kelvin = (abs(climb) / 100 * 0.65).rounded()
        return "Die Station liegt \(Fmt.number(abs(climb), decimals: 0)) m \(climb > 0 ? "höher" : "tiefer") als \(place). "
            + "Allein das macht im Mittel etwa \(Fmt.number(kelvin, decimals: 0)) Grad aus."
    }

    /// Colour of the class a value falls into; nil where the scale draws nothing (calm, dry, no scale).
    static func color(_ legend: MapsResponse.Legend?, _ value: Double) -> String? {
        guard let legend else { return nil }
        if let hit = legend.classes.last(where: { value >= $0.from }) { return hit.color }
        return legend.below == "clamp" ? legend.classes.first?.color : nil
    }

    /// Stations with a value, the largest first.
    static func ranked(_ data: StationMapResponse, _ q: StationMapResponse.Quantity) -> [StationMapResponse.Station] {
        data.stationen
            .filter { $0.value(q.id) != nil }
            .sorted { ($0.value(q.id) ?? 0) > ($1.value(q.id) ?? 0) }
    }
}
