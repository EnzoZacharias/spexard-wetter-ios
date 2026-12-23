import Foundation

// MARK: - /api/v1/regenmenge

/// How much rain has really fallen: DWD radar adjusted to rain gauges (RADOLAN, 1 km), summed over
/// 1 hour, 24 hours, 7 and 30 days. The images fill `map.bounds` (Web Mercator) like the model maps.
struct RainSumsResponse: Decodable {
    struct Stand: Decodable {
        /// Names the images (`stand` of the image address).
        let id: String
        /// End of all sums (local time).
        let ende: String?
        let veraltet: Bool?
    }

    struct Around: Decodable {
        @Lenient var km: Double?
        @Lenient var min: Double?
        @Lenient var max: Double?
    }

    struct Period: Decodable, Identifiable {
        /// "1h", "24h", "7d" or "30d".
        let id: String
        let label: String
        let kurz: String?
        /// One sentence about the location.
        let satz: String?
        /// Sum at the location; nil = too many hours without a measurement (not 0 mm).
        @Lenient var standortMm: Double?
        let umkreis: Around?
        @Lenient var fehlendeStunden: Int?
        /// Mean 1991 to 2020 of the same calendar days (7 and 30 days only).
        @Lenient var normalMm: Double?
        @Lenient var anteilPct: Double?
        @Lenient var maxMm: Double?
        /// [lat, lon] (0.1 degrees) of the largest value.
        @Lenient var maxBei: [Double]?
        let maxOrt: String?
        /// Share of the map without a measurement (hatched in the image).
        @Lenient var lueckenPct: Double?
        let legend: MapsResponse.Legend
    }

    /// Radar next to the nearest rain gauge.
    struct Gauge: Decodable {
        let station: String?
        @Lenient var entfernungKm: Double?
        let von: String?
        let bis: String?
        @Lenient var regenmesserMm: Double?
        @Lenient var radarMm: Double?
    }

    let generatedAt: String?
    let location: MapsResponse.Location?
    let stand: Stand?
    let map: MapsResponse.MapInfo?
    let bild: String?
    let zeitraeume: [Period]
    let regenmesser: Gauge?
    let sourceErrors: [SourceProblem]?
    let attribution: [String]?

    /// Address of the image of a period, from the server's template.
    func imagePath(_ period: Period) -> String? {
        guard let stand else { return nil }
        let template = bild ?? "/api/v1/regenmenge/bild?zeitraum={zeitraum}&stand={stand}"
        return template
            .replacingOccurrences(of: "{zeitraum}", with: period.id)
            .replacingOccurrences(of: "{stand}", with: stand.id)
    }
}

/// `/api/v1/regenmenge/ort`: the four sums at any place of the map.
struct RainAtPlaceResponse: Decodable {
    struct Sum: Decodable {
        @Lenient var mm: Double?
    }

    /// Key = id of the period.
    let werte: [String: Sum]
}

extension Endpoint {
    static let rainSums = Endpoint(path: "/api/v1/regenmenge", mock: "mock_regenmenge")

    /// Two decimals (about 1 km), like the cells of the radar.
    static func rainSums(latitude: Double, longitude: Double) -> Endpoint {
        let lat = String(format: "%.2f", latitude)
        let lon = String(format: "%.2f", longitude)
        return Endpoint(path: "/api/v1/regenmenge/ort?lat=\(lat)&lon=\(lon)", mock: "mock_regenmenge_ort", keep: false)
    }
}

/// Wording of the rain sums (same words as the website).
enum RainSumWords {
    /// "0 mm", "0,4 mm", from 10 mm on whole numbers; without a value "keine Messung", never 0.
    static func mm(_ value: Double?) -> String {
        guard let value, value.isFinite else { return "keine Messung" }
        return number(value) + "\u{00A0}mm"
    }

    static func number(_ value: Double) -> String {
        let whole = value == 0 || (value * 10).rounded() >= 100
        return Fmt.number(value, decimals: whole ? 0 : 1)
    }

    /// "45 bis 54 mm" around the location.
    static func around(_ period: RainSumsResponse.Period) -> String {
        guard let low = period.umkreis?.min, let high = period.umkreis?.max else { return "–" }
        let a = number(low)
        let b = number(high)
        return a == b ? "\(a)\u{00A0}mm" : "\(a) bis \(b)\u{00A0}mm"
    }

    /// What is missing in the sum at the location, nil when every hour is there.
    static func missing(_ period: RainSumsResponse.Period, place: String) -> String? {
        guard let n = period.fehlendeStunden, n > 0 else { return nil }
        let hours = n == 1 ? "fehlt eine Stunde" : "fehlen \(n) Stunden"
        return period.standortMm == nil
            ? "In \(place) \(hours) Radarmessung, deshalb steht hier keine Summe."
            : "In \(place) \(hours) Radarmessung, es kann etwas mehr gefallen sein."
    }

    /// Radar and rain gauge side by side.
    static func gauge(_ gauge: RainSumsResponse.Gauge, place: String) -> String? {
        guard let measured = gauge.regenmesserMm, let radar = gauge.radarMm,
              let from = Fmt.parse(gauge.von), let to = Fmt.parse(gauge.bis) else { return nil }
        return "Vom \(Fmt.dayMonth(from)) bis \(Fmt.dayMonth(to)) hat der Regenmesser \(Fmt.number(measured, decimals: 1))\u{00A0}mm gesammelt. "
            + "Das Radar kommt für \(place) auf \(Fmt.number(radar, decimals: 1))\u{00A0}mm."
    }
}
