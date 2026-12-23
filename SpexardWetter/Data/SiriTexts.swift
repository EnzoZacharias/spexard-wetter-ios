import Foundation

/// The sentences Siri and the Shortcuts app answer with. Built only from the server's answers (no
/// own meteorology); the app shows the same sentences under Mehr → Siri & Kurzbefehle.
/// Here the wording and the pages with a sentence of the server, checked by scripts/decode-check.
enum SiriAnswers {
    /// "5,4" / "minus 0,5" (spoken, so no minus sign that a voice might skip).
    static func spoken(_ value: Double, decimals: Int = 1) -> String {
        value < 0 ? "minus " + Fmt.number(-value, decimals: decimals) : Fmt.number(value, decimals: decimals)
    }

    /// " (gespeicherter Stand von 17:30, der Wetterserver antwortet gerade nicht)" for stored answers.
    static func offlineNote(_ date: Date, offline: Bool) -> String {
        offline ? " Das ist der gespeicherte Stand von \(Fmt.time(date)) Uhr, der Wetterserver antwortet gerade nicht." : ""
    }

    static let noServer = "Der Wetterserver ist gerade nicht erreichbar."

    private static let weekdays = ["Mo": "Montag", "Di": "Dienstag", "Mi": "Mittwoch", "Do": "Donnerstag", "Fr": "Freitag", "Sa": "Samstag", "So": "Sonntag"]

    /// "Mi 01 Uhr bis −0,6 °C" -> "Mittwoch 1 Uhr bis minus 0,6 Grad"
    static func spokenText(_ text: String) -> String {
        var out = text
            .replacingOccurrences(of: "\u{00A0}°C", with: " Grad")
            .replacingOccurrences(of: " °C", with: " Grad")
            .replacingOccurrences(of: "\u{2212}", with: "minus ")
        // a voice reads "Mi" and "01" letter by letter
        for (short, long) in weekdays {
            out = out.replacingOccurrences(of: "\\b\(short)(?=[ \u{00A0}]\\d)", with: long, options: .regularExpression)
        }
        return out.replacingOccurrences(of: "\\b0(\\d)(?=[ \u{00A0}](Uhr|bis)\\b)", with: "$1", options: .regularExpression)
    }

    // MARK: road, rain amount, ride

    /// The server's sentence on the road surface of the next 48 hours.
    static func road(_ road: RoadResponse, stand: Date, offline: Bool) -> String {
        if road.aktiv == false { return "Der DWD rechnet die Fahrbahntemperatur nur von Oktober bis April." }
        guard !road.hours.isEmpty, let text = road.satz ?? road.hinweis?.text else {
            return "Das Straßenwetter des DWD ist gerade nicht verfügbar."
        }
        return spokenText(text) + offlineNote(stand, offline: offline)
    }

    /// The sentences on the last 24 hours and 7 days ("In den letzten 24 Stunden ist in Spexard kein Niederschlag gefallen. …").
    static func rainSums(_ sums: RainSumsResponse, stand: Date, offline: Bool) -> String {
        let sentences = ["24h", "7d"].compactMap { id in sums.zeitraeume.first { $0.id == id }?.satz }
        guard !sentences.isEmpty else { return "Die Regenmengen des DWD sind gerade nicht verfügbar." }
        return sentences.joined(separator: " ") + offlineNote(stand, offline: offline)
    }

    /// "Morgen passt es von 07:27 bis 16:51 Uhr: Ost 13 km/h, Böen bis 28 km/h. Hinweg gegen den Wind …"
    static func ride(_ briefing: BriefingResponse, stand: Date, offline: Bool) -> String {
        let reference = briefing.reference
        let days = briefing.rideDays.map { day -> String in
            let name = day.title(reference: reference)
            guard let window = day.openWindows(reference: reference).first else { return "\(name): \(day.noWindow)" }
            var text = "\(name) passt es von \(BriefingWords.time(window))"
            if let wind = window.wind { text += ": \(BriefingWords.directionsInWords(wind))" }
            text += "."
            if let hint = window.hinweis ?? day.rennrad?.windtipp { text += " \(BriefingWords.directionsInWords(hint))." }
            if let ice = window.eis { text += " \(ice)." }
            return text
        }
        guard !days.isEmpty else { return "Für heute und morgen liegen gerade keine Stundenwerte vor." }
        return spokenText(days.joined(separator: " ")).replacingOccurrences(of: "..", with: ".") + offlineNote(stand, offline: offline)
    }
}
