import Foundation

// MARK: - /api/v1/beste-zeit

/// The best hours of the next days for walking, the road bike, running, laundry and stars. Rules and
/// sentences come from the server; the road bike windows are those of its report.
struct BestTimeResponse: Decodable {
    struct Window: Decodable, Identifiable, Equatable {
        let von: String
        let bis: String
        /// "Do 8 bis 16 Uhr"
        let zeit: String
        /// Only the share of the wet models is known (from the day after tomorrow).
        let tendenz: Bool?
        let grund: String?

        var id: String { von }
    }

    struct Activity: Decodable, Identifiable {
        let id: String
        let name: String
        /// One finished sentence, also without a good time.
        let satz: String?
        /// Best first, at most three.
        let fenster: [Window]?
        /// Every other day or night: blocked ones with the reason, further good ones with their time.
        let andereTage: [String]?
        /// The limits in words.
        let regel: String?

        /// The windows that have not ended yet, best first.
        func open(at reference: Date) -> [Window] {
            (fenster ?? []).filter { window in
                guard let end = Fmt.parse(window.bis) else { return true }
                return end > reference
            }
        }

        /// What stands there without an open window: the sentence of the server, or that its times are over.
        func closedText(at reference: Date) -> String {
            if let given = fenster, !given.isEmpty { return "Die besten Zeiten sind schon vorbei." }
            return satz ?? BestTimeWords.noData
        }

        /// The same in two or three words for the row of the start screen.
        func closedWord(at reference: Date) -> String {
            if let given = fenster, !given.isEmpty { return "schon vorbei" }
            return satz == nil || satz == BestTimeWords.noData ? "keine Daten" : "kein gutes Fenster"
        }
    }

    let generatedAt: String?
    let taetigkeiten: [Activity]
    let sourceErrors: [SourceProblem]?
    let attribution: [String]?

    var reference: Date { APIClient.reference(generatedAt) }

    /// The rows of the start screen: the road bike first, then the others in the order of the server.
    var bikeFirst: [Activity] {
        taetigkeiten.filter { $0.id == BestTimeWords.bike } + taetigkeiten.filter { $0.id != BestTimeWords.bike }
    }
}

extension Endpoint {
    static let bestTime = Endpoint(path: "/api/v1/beste-zeit", mock: "mock_beste_zeit")
}

enum BestTimeWords {
    static let bike = "rennrad"
    /// The sentence of the server when an activity cannot be judged.
    static let noData = "Dafür fehlen gerade Daten."

    static func symbol(_ id: String) -> String {
        switch id {
        case "spaziergang": return "figure.walk"
        case bike: return "bicycle"
        case "laufen": return "figure.run"
        case "waesche": return "tshirt"
        case "sterne": return "moon.stars"
        default: return "clock"
        }
    }

    /// Glossary entry behind the rule of an activity.
    static func info(_ id: String) -> String? {
        switch id {
        case "waesche": return "saettigungsdefizit"
        case "sterne": return "nautische_daemmerung"
        default: return nil
        }
    }

    /// "Heute" or "Morgen" next to a time that names only the weekday.
    static func day(_ window: BestTimeResponse.Window, reference: Date) -> String? {
        guard let start = Fmt.parse(window.von) else { return nil }
        let word = Fmt.weekday(start, reference: reference)
        return word == "Heute" || word == "Morgen" ? word : nil
    }

    /// "Wind O 13 km/h ... Richtung O, Rückweg" with the directions in words.
    static func reason(_ text: String) -> String {
        Fmt.keepUnits(BriefingWords.directionsInWords(text))
    }

    /// "Do: Regenrisiko bis 70 %" -> day and why.
    static func split(_ line: String) -> (day: String, why: String) {
        guard let cut = line.range(of: ": ") else { return ("", line) }
        return (String(line[..<cut.lowerBound]), String(line[cut.upperBound...]))
    }
}
