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
        /// "07:27–16:51"
        let sonne: String?
        let wind: String?
        let himmel: String?
        @Lenient var besonderheiten: [String]?
        @Lenient var rennrad: Ride?
        @Lenient var konfidenz: Confidence?

        var id: String { datum }

        /// "Heute", "Morgen" or "Do 5.11.", from the date: the word of the server ("heute") is wrong in
        /// a stored answer of yesterday.
        func title(reference: Date) -> String {
            guard let date = Fmt.parse(datum) else { return datum }
            let word = Fmt.weekday(date, reference: reference)
            if word == "Heute" || word == "Morgen" { return word }
            return "\(Fmt.weekdayShort(date)) \(Fmt.dayMonth(date))"
        }

        /// The sun of this day has set ("07:27–16:51").
        func isDark(reference: Date) -> Bool {
            guard let set = sonne?.components(separatedBy: "–").last, let end = Fmt.parse("\(datum)T\(set)") else { return false }
            return end <= reference
        }

        /// Why there is no window: the reason of the server, or its windows have passed.
        var noWindow: String {
            if let given = rennrad?.fenster, !given.isEmpty { return "Das Fenster ist schon vorbei." }
            return rennrad?.hinweis ?? "Kein passendes Fenster."
        }

        /// The ride windows that have not ended yet.
        func openWindows(reference: Date) -> [Window] {
            (rennrad?.fenster ?? []).filter { window in
                guard let bis = window.bis, let end = Fmt.parse("\(datum)T\(bis)") else { return true }
                return end > reference
            }
        }
    }

    let generatedAt: String?
    let tage: [Day]?
    let modellguete: String?
    let sourceErrors: [SourceProblem]?

    var reference: Date { APIClient.reference(generatedAt) }

    /// The days that are not over yet: a stored answer can begin with yesterday.
    var openDays: [Day] {
        let today = Fmt.calendar.startOfDay(for: reference)
        return (tage ?? []).filter { day in
            guard let date = Fmt.parse(day.datum) else { return true }
            return date >= today
        }
    }

    /// The days for the ride card: today only while it is light, unless nothing else is there.
    var rideDays: [Day] {
        let light = openDays.filter { !$0.isDark(reference: reference) }
        return light.isEmpty ? openDays : light
    }

    /// "Heute und morgen", after midnight with a stored answer only "Heute".
    var span: String {
        let days = openDays
        guard days.count == 1, let first = days.first else { return "Heute und morgen" }
        return first.title(reference: reference)
    }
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
