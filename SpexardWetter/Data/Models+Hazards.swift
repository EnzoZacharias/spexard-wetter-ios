import Foundation

// MARK: - /api/v1/tools/local_hazards

/// Chances and extremes per day from the point forecast of the DWD (MOSMIX) for the nearest station.
struct HazardChancesResponse: Decodable {
    struct Station: Decodable {
        @StationName var name: String?
        @Lenient var entfernungKm: Double?
    }

    struct Day: Decodable, Identifiable {
        let datum: String
        @Lenient var t5cmMinC: Double?
        /// Chance of a gust of 46, 74 and 102 km/h (25, 40 and 55 knots) in 12 hours of the day.
        @Lenient var pBoeGe46kmhPct: Double?
        @Lenient var pBoeGe74kmhPct: Double?
        @Lenient var pBoeGe102kmhPct: Double?
        @Lenient var boeMaxKmh: Double?
        /// Chance of more than 1 mm in 12 hours of the day.
        @Lenient var pRrGt1mm12hPct: Double?
        @Lenient var sonneH: Double?

        var id: String { datum }
    }

    let generatedAt: String?
    let station: Station?
    let tage: [Day]
    let sourceErrors: [SourceProblem]?

    /// The days that are not over yet (a stored answer can begin with yesterday).
    func openDays(reference: Date) -> [Day] {
        let today = Fmt.calendar.startOfDay(for: reference)
        return tage.filter { (Fmt.parse($0.datum) ?? .distantFuture) >= today }
    }
}

extension Endpoint {
    static let hazardChances = Endpoint(path: "/api/v1/tools/local_hazards", mock: "mock_local_hazards")
}
