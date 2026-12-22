import Foundation

// MARK: - /api/v1/winter

/// White Christmas (ensemble and statistic, 1 to 26 December) and the snow depth at the nearest station.
struct WinterResponse: Decodable {
    struct Year: Decodable, Identifiable {
        let jahr: Int
        /// Mornings of 24, 25 and 26 December with at least 1 cm of snow.
        @Lenient var tage: Int?

        var id: Int { jahr }
    }

    struct Statistic: Decodable {
        let station: String?
        @Lenient var entfernungKm: Double?
        let zeitraum: String?
        @Lenient var jahre: Int?
        @Lenient var alleDreiTage: Int?
        @Lenient var mindestensEinTag: Int?
        let verlauf: [Year]?
    }

    struct Record: Decodable {
        @Lenient var cm: Double?
        @Lenient var jahr: Int?
        let station: String?
    }

    struct Christmas: Decodable {
        @Lenient var jahr: Int?
        /// 1 to 26 December.
        let aktiv: Bool?
        @Lenient var ensLaeufe: Int?
        let satz: String?
        let satzStatistik: String?
        let definition: String?
        let statistik: [Statistic]?
        let rekord: Record?
    }

    struct Station: Decodable {
        let name: String?
        @Lenient var entfernungKm: Double?
        let tag: String?
        @Lenient var schneehoeheCm: Double?
        @Lenient var neuschneeCm: Double?
    }

    let generatedAt: String?
    let weihnachten: Christmas?
    let station: Station?
    let sourceErrors: [SourceProblem]?
    let attribution: [String]?
}

extension Endpoint {
    static let winter = Endpoint(path: "/api/v1/winter", mock: "mock_winter")
}
