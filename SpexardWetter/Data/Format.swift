import Foundation

/// German formatting and the server's time stamps (all local times are Europe/Berlin).
enum Fmt {
    /// Keeps a number and its unit on one line in running text from the server or the DWD
    /// ("−0,1 °C", "95 km/h"): the space between them becomes a no-break space.
    static func keepUnits(_ text: String) -> String {
        text.replacingOccurrences(
            of: "(\\d) (°C|°|km/h|km|m/s|hPa|mm|cm|kn|J/kg|µg/m³|K|m|%)(?!\\p{L})",
            with: "$1\u{00A0}$2",
            options: .regularExpression
        )
        // and no break after the slash ("J/" - "kg")
        .replacingOccurrences(
            of: "(km|m|J|l|µg)/(h|s|kg|m²|m³)(?!\\p{L})",
            with: "$1/\u{2060}$2",
            options: .regularExpression
        )
    }

    /// "Nächster Niederschlag 44 km südlich. Nur verstreute ..." -> its first sentence.
    static func firstSentence(_ text: String) -> String {
        guard let end = text.range(of: "(?<=\\p{L}{2})\\.\\s+(?=\\p{Lu})", options: .regularExpression) else { return text }
        return String(text[..<end.lowerBound]) + "."
    }

    static let zone = TimeZone(identifier: "Europe/Berlin") ?? .current
    static let locale = Locale(identifier: "de_DE")

    private static let stampParser: DateFormatter = posix("yyyy-MM-dd'T'HH:mmXXXXX")
    private static let stampParserSeconds: DateFormatter = posix("yyyy-MM-dd'T'HH:mm:ssXXXXX")
    /// Local Berlin time without offset ("2026-11-19T21:00", UBA and the computed sun and moon).
    private static let localParser: DateFormatter = posix("yyyy-MM-dd'T'HH:mm")
    private static let dayParser: DateFormatter = posix("yyyy-MM-dd")

    private static func posix(_ format: String) -> DateFormatter {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = zone
        f.dateFormat = format
        return f
    }

    private static func german(_ format: String) -> DateFormatter {
        let f = DateFormatter()
        f.locale = locale
        f.timeZone = zone
        f.dateFormat = format
        return f
    }

    private static let hourFormatter = german("HH")
    private static let timeFormatter = german("HH:mm")
    private static let dayFormatter = german("d.M.")
    private static let weekdayFormatter = german("EEEE")
    private static let weekdayShortFormatter = german("EE")
    private static let longDateFormatter = german("EEEE, d. MMMM")

    /// "2026-11-04T17:00+01:00" (with or without seconds) or "2026-11-04".
    static func parse(_ text: String?) -> Date? {
        guard let text, !text.isEmpty else { return nil }
        return stampParser.date(from: text) ?? stampParserSeconds.date(from: text) ?? localParser.date(from: text)
            ?? dayParser.date(from: text)
    }

    static var calendar: Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = zone
        c.locale = locale
        return c
    }

    static func hour(_ date: Date) -> String { hourFormatter.string(from: date) }
    static func time(_ date: Date?) -> String { date.map { timeFormatter.string(from: $0) } ?? "–" }
    static func dayMonth(_ date: Date) -> String { dayFormatter.string(from: date) }
    static func longDate(_ date: Date) -> String { longDateFormatter.string(from: date) }
    /// "Mi" (without the dot of the German short form).
    static func weekdayName(_ date: Date) -> String { weekdayFormatter.string(from: date) }

    static func weekdayShort(_ date: Date) -> String {
        weekdayShortFormatter.string(from: date).replacingOccurrences(of: ".", with: "")
    }

    /// "heute 17:43 Uhr", "morgen 10:43 Uhr", "Fr 6.11. 10:43 Uhr".
    static func relativeDateTime(_ date: Date, reference: Date) -> String {
        let cal = calendar
        let clock = timeFormatter.string(from: date) + " Uhr"
        if cal.isDate(date, inSameDayAs: reference) { return "heute " + clock }
        if let tomorrow = cal.date(byAdding: .day, value: 1, to: reference), cal.isDate(date, inSameDayAs: tomorrow) {
            return "morgen " + clock
        }
        if let yesterday = cal.date(byAdding: .day, value: -1, to: reference), cal.isDate(date, inSameDayAs: yesterday) {
            return "gestern " + clock
        }
        return weekdayShort(date) + " " + dayMonth(date) + " " + clock
    }

    /// Age of a stand: "vor 5 Min.", "vor 2 Std.", else the date.
    static func age(_ date: Date, now: Date = Date()) -> String {
        let minutes = Int(now.timeIntervalSince(date) / 60)
        if minutes < 1 { return "gerade eben" }
        if minutes < 60 { return "vor \(minutes) Min." }
        if minutes < 24 * 60 { return "vor \(minutes / 60) Std." }
        return relativeDateTime(date, reference: now)
    }

    /// "Heute", "Morgen", else "Samstag" (long) or "Sa" (short).
    static func weekday(_ date: Date, reference: Date, short: Bool = false) -> String {
        let cal = calendar
        if cal.isDate(date, inSameDayAs: reference) { return "Heute" }
        if let tomorrow = cal.date(byAdding: .day, value: 1, to: reference), cal.isDate(date, inSameDayAs: tomorrow) {
            return "Morgen"
        }
        return (short ? weekdayShortFormatter : weekdayFormatter).string(from: date)
    }

    /// "3,4°" / "−1°" with a real minus sign; nil -> "–".
    static func temp(_ value: Double?, decimals: Int = 0) -> String {
        guard let value, value.isFinite else { return "–" }
        return number(value, decimals: decimals) + "°"
    }

    /// One formatter per number of digits (making them anew for every value slows long lists down).
    private static let numberFormatters: [NumberFormatter] = (0...4).map { digits in
        let f = NumberFormatter()
        f.locale = locale
        f.minimumFractionDigits = digits
        f.maximumFractionDigits = digits
        return f
    }

    static func number(_ value: Double, decimals: Int) -> String {
        let f = numberFormatters[min(max(decimals, 0), numberFormatters.count - 1)]
        let rounded = (value * pow(10, Double(decimals))).rounded() / pow(10, Double(decimals))
        let text = f.string(from: NSNumber(value: abs(rounded))) ?? "\(abs(rounded))"
        return rounded < 0 ? "\u{2212}" + text : text
    }

    static func percent(_ value: Double?) -> String {
        guard let value else { return "–" }
        return "\(Int(value.rounded())) %"
    }

    static func precip(_ value: Double?) -> String {
        guard let value else { return "–" }
        return number(value, decimals: value < 10 ? 1 : 0) + " mm"
    }

    /// "1,2 mm/h" / "0,1 mm/h".
    static func rate(_ value: Double?) -> String {
        guard let value else { return "–" }
        return number(value, decimals: value < 10 ? 1 : 0) + " mm/h"
    }

    /// Number with unit, "–" for nil: `Fmt.value(3.25, 1, "hPa")` -> "3,3 hPa".
    static func value(_ value: Double?, _ decimals: Int, _ unit: String = "") -> String {
        guard let value, value.isFinite else { return "–" }
        let text = number(value, decimals: decimals)
        return unit.isEmpty ? text : text + " " + unit
    }

    static func wind(_ value: Double?) -> String {
        guard let value else { return "–" }
        return "\(Int(value.rounded())) km/h"
    }

    /// Wind FROM direction in words: 270 -> "West".
    static func compass(_ degrees: Double?) -> String {
        guard let degrees else { return "" }
        let names = ["Nord", "Nordost", "Ost", "Südost", "Süd", "Südwest", "West", "Nordwest"]
        let index = Int(((degrees.truncatingRemainder(dividingBy: 360) + 360).truncatingRemainder(dividingBy: 360) + 22.5) / 45) % 8
        return names[index]
    }
}

/// The DWD writes events in capitals ("Amtliche WARNUNG vor STURMBÖEN"): the app does not shout.
enum CalmText {
    /// Adjectives of the DWD's headlines stay lower case.
    private static let adjectives: Set<String> = [
        "schwerem", "schweren", "starkem", "starken", "heftigem", "heftigen", "extremem", "extremen", "extrem",
        "orkanartigen", "leichtem", "leichten", "mäßigem", "strengem", "markantem", "ergiebigem", "gefrierendem", "vor", "und", "mit", "in",
    ]
    private static let short: Set<String> = ["DWD", "UV", "NRW", "KM/H"]

    /// "Amtliche WARNUNG vor SCHWEREM GEWITTER" -> "Amtliche Warnung vor schwerem Gewitter".
    static func calm(_ text: String) -> String {
        text.split(separator: " ").map { part -> String in
            let word = String(part)
            guard word.count > 1, word == word.uppercased(), word.rangeOfCharacter(from: .letters) != nil, !short.contains(word) else { return word }
            let lower = word.lowercased()
            if adjectives.contains(lower.trimmingCharacters(in: .punctuationCharacters)) { return lower }
            return word.capitalized
        }.joined(separator: " ")
    }
}
