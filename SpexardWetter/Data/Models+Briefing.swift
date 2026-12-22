import Foundation

// MARK: - /api/v1/tools/weather_briefing

/// Today and tomorrow in the notes of the server: cycling windows, what stands out, how sure it is.
struct BriefingResponse: Decodable {
    struct Window: Decodable {
        /// Local clock times "09:00".
        let von: String?
        let bis: String?
        let wind: String?
        let hinweis: String?
        /// Only when above 0.
        @Lenient var regenMaxPct: Double?
        let eis: String?
    }

    struct Ride: Decodable {
        let fenster: [Window]?
        /// Route hint shared by all windows (then missing in the windows).
        let windtipp: String?
        let einschraenkungen: [String]?
        /// Why there is no window ("Tageslicht für diesen Tag bereits vorbei.").
        let hinweis: String?
    }

    struct Confidence: Decodable {
        let stufe: String?
        let warum: String?
        let dwd: String?
    }

    struct Day: Decodable, Identifiable {
        let datum: String
        /// "heute", "morgen".
        let label: String?
        /// "07:27–16:51"
        let sonne: String?
        let wind: String?
        let himmel: String?
        @Lenient var besonderheiten: [String]?
        @Lenient var rennrad: Ride?
        @Lenient var konfidenz: Confidence?

        var id: String { datum }

        var title: String {
            switch label {
            case "heute": return "Heute"
            case "morgen": return "Morgen"
            default: return Fmt.parse(datum).map { "\(Fmt.weekdayShort($0)) \(Fmt.dayMonth($0))" } ?? datum
            }
        }
    }

    let generatedAt: String?
    let tage: [Day]?
    let modellguete: String?
    let sourceErrors: [SourceProblem]?
}

extension Endpoint {
    static let briefing = Endpoint(path: "/api/v1/tools/weather_briefing", mock: "mock_briefing")
}

/// The short texts of the server in full words.
enum BriefingWords {
    private static let directions: [String: String] = [
        "N": "Nord", "NNO": "Nordnordost", "NO": "Nordost", "ONO": "Ostnordost",
        "O": "Ost", "OSO": "Ostsüdost", "SO": "Südost", "SSO": "Südsüdost",
        "S": "Süd", "SSW": "Südsüdwest", "SW": "Südwest", "WSW": "Westsüdwest",
        "W": "West", "WNW": "Westnordwest", "NW": "Nordwest", "NNW": "Nordnordwest",
    ]

    /// "Hinweg gegen den Wind Richtung O, Rückweg mit Rückenwind" with "Ost".
    static func directionsInWords(_ text: String) -> String {
        text.components(separatedBy: " ").map { word -> String in
            let end = word.hasSuffix(",") || word.hasSuffix(".") ? String(word.suffix(1)) : ""
            let core = end.isEmpty ? word : String(word.dropLast())
            guard let full = directions[core] else { return word }
            return full + end
        }
        .joined(separator: " ")
    }

    /// "Low-Level-Jet 00-23 Uhr: bis 61 km/h" -> topic and text.
    static func split(_ note: String) -> (topic: String?, text: String) {
        guard let cut = note.range(of: ": ") else { return (nil, note) }
        return (String(note[..<cut.lowerBound]), String(note[cut.upperBound...]))
    }

    /// "07:27 bis 16:51 Uhr"
    static func time(_ window: BriefingResponse.Window) -> String {
        "\(window.von ?? "?") bis \(window.bis ?? "?") Uhr"
    }
}
