import Foundation

// MARK: - /api/v1/satellit

/// Meteosat images over central Europe (EUMETSAT): clouds by day and night, and the fog image, which
/// only works in the dark. The images fill `bounds` in Web Mercator.
struct SatelliteResponse: Decodable {
    struct ColorKey: Decodable, Hashable {
        /// "#rrggbb"
        let farbe: String
        let text: String
    }

    struct Product: Decodable, Identifiable {
        /// "geocolour" or "nebel".
        let id: String
        let label: String
        let beschreibung: String?
        let hinweis: String?
        let farben: [ColorKey]?
        /// Next usable fog image (UTC) while it is too light for one.
        let wiederAb: String?
        /// Times of the images (UTC), oldest first.
        let zeiten: [String]

        /// "Wolken (Tag und Nacht)" -> "Wolken".
        var shortLabel: String {
            guard let cut = label.range(of: " (") else { return label }
            return String(label[..<cut.lowerBound])
        }
    }

    let generatedAt: String?
    let location: MapsResponse.Location?
    let produkte: [Product]
    /// [[south, west], [north, east]] (a list, unlike radar and maps).
    let bounds: [[Double]]
    let bild: String?
    /// Credit line, always shown.
    let quelle: String?
    let sourceErrors: [SourceProblem]?

    var box: RadarResponse.Bounds? {
        guard bounds.count == 2, bounds[0].count == 2, bounds[1].count == 2 else { return nil }
        return RadarResponse.Bounds(south: bounds[0][0], west: bounds[0][1], north: bounds[1][0], east: bounds[1][1])
    }

    func imagePath(product: String, time: String) -> String {
        let template = bild ?? "/api/v1/satellit/bild?produkt={produkt}&zeit={zeit}"
        return template
            .replacingOccurrences(of: "{produkt}", with: product)
            .replacingOccurrences(of: "{zeit}", with: time)
    }

    /// "2026-11-04T16:20Z" -> "mock_satellit_geocolour_20261104T1620"
    static func mockName(product: String, time: String) -> String {
        let plain = time.filter { $0 != "-" && $0 != ":" && $0 != "Z" }
        return "mock_satellit_\(product)_\(plain)"
    }
}

extension Endpoint {
    static let satellite = Endpoint(path: "/api/v1/satellit", mock: "mock_satellit")
}
