import Foundation

// MARK: - /api/v1/druckkarte

/// Weather chart of Europe from the NOAA model GFS: sea level pressure over the height of the 500 hPa
/// surface, every 6 hours for five days, with a sentence what it means for Gütersloh.
struct PressureChartResponse: Decodable {
    struct Run: Decodable {
        /// "2026110412" (YYYYMMDDHH, UTC).
        let id: String
        let label: String?
        let stale: Bool?
    }

    struct MapInfo: Decodable {
        /// Size of the drawing in map units.
        let width: Double
        let height: Double
        /// [x, y] of the home place.
        @Lenient var standort: [Double]?
    }

    struct Wind: Decodable {
        /// Where the air comes from: "Südwest".
        let aus: String?
        @Lenient var kmh: Double?
        /// Distance of the 5 hPa lines at the home place.
        @Lenient var linienKm: Double?
    }

    struct Centre: Decodable {
        /// "H" or "T".
        let art: String
        @Lenient var hpa: Double?
        let ort: String?
    }

    struct Frame: Decodable, Identifiable {
        /// Valid time in UTC, the `zeit` of the drawing.
        let zeit: String
        /// Valid time in local time.
        let time: String
        /// Hours after the run start.
        let stunde: Int
        let satz: String?
        @Lenient var druck: Double?
        /// Height of the 500 hPa surface over the home place in gpdm.
        @Lenient var hoehe: Double?
        let wind: Wind?
        let zentren: [Centre]?

        var id: String { zeit }
    }

    let generatedAt: String?
    let location: MapsResponse.Location?
    let run: Run?
    let map: MapInfo
    /// Lower limits of the coloured areas in gpdm.
    let stufen: [Double]
    let frames: [Frame]
    let sourceErrors: [SourceProblem]?
    let attribution: [String]?

    func endpoint(_ frame: Frame) -> Endpoint? {
        guard let run else { return nil }
        return Endpoint(
            path: "/api/v1/druckkarte/karte?lauf=\(run.id)&zeit=\(frame.zeit)",
            mock: "mock_druckkarte_" + String(format: "%03d", frame.stunde)
        )
    }
}

/// `/api/v1/druckkarte/karte`: the lines of one time as path data in map units.
struct PressureChartLines: Decodable {
    struct Area: Decodable {
        let ab: Double
        let d: String
    }

    struct Isobar: Decodable {
        let hpa: Double
        let d: String
    }

    struct Centre: Decodable {
        let art: String
        let x: Double
        let y: Double
        @Lenient var hpa: Double?
    }

    let flaechen: [Area]
    let isobaren: [Isobar]
    /// [x, y, angle, hPa]
    let zahlen: [[Double]]
    let zentren: [Centre]
    /// The name of the home place stands left of its point.
    let nameLinks: Bool?
    /// Way of the air to the home place.
    let luftweg: String?
}

/// Coasts and borders of the chart (bundled, the box never changes).
struct PressureChartBase: Decodable {
    let kueste: String
    let grenzen: String
}

extension Endpoint {
    static let pressureChart = Endpoint(path: "/api/v1/druckkarte", mock: "mock_druckkarte")
}
