import Foundation

// MARK: - /api/v1/tools/weather_alerts

/// Official DWD warnings for the municipal warn cell (`weather_alerts`, block `warnungen`).
struct AlertsResponse: Decodable {
    let generatedAt: String?
    let warnungen: WarningBlock?
    let sourceErrors: [SourceProblem]?
}

struct WarningBlock: Decodable {
    /// "keine Warnungen" (normal), "1 Warnung (höchste Stufe 2), ..." or "unbekannt ..." (source down).
    let status: String?
    @Lenient var hoechsteStufe: Int?
    @Lenient var anzahlWarnungen: Int?
    @Lenient var anzahlVorabinformationen: Int?
    let gebiet: String?
    let quelle: String?
    let hinweis: String?
    let hinweisVeraltet: String?
    var warnungen: [DwdWarning]?
    var vorabinformationen: [DwdWarning]?
    /// How many of the announced ones are over (set by `running(at:)`, no key of the server).
    var endedCount: Int?

    /// The block without warnings that are over: a stored answer, or one just fetched, may still
    /// hold them. The DWD's own order stays.
    func running(at reference: Date) -> WarningBlock {
        var copy = self
        copy.warnungen = warnungen?.filter { !$0.isOver(at: reference) }
        copy.vorabinformationen = vorabinformationen?.filter { !$0.isOver(at: reference) }
        copy.endedCount = totalCount - copy.totalCount
        return copy
    }

    var warnings: [DwdWarning] { warnungen ?? [] }
    var preWarnings: [DwdWarning] { vorabinformationen ?? [] }

    /// False when the warning source did not answer.
    var known: Bool {
        guard let status, !status.isEmpty else { return false }
        return !status.hasPrefix("unbekannt")
    }

    /// The warning for the banner: the first warning (the server sorts by level), else the first
    /// Vorabinformation.
    var top: DwdWarning? { warnings.first ?? preWarnings.first }
    var topIsPre: Bool { warnings.isEmpty && !preWarnings.isEmpty }
    /// A warning of slippery roads is among them ("GLÄTTE", "GLATTEIS").
    var warnsOfIce: Bool {
        warnings.contains { warning in
            let event = (warning.ereignis ?? "").lowercased()
            return event.contains("glätte") || event.contains("glatteis")
        }
    }
    var totalCount: Int { warnings.count + preWarnings.count }
}

/// What a stored answer without running warnings still says: nothing about now, only about then.
enum StoredWarnings {
    /// "Zuletzt (heute 17:35 Uhr) gab es keine." or "Die letzte bekannte Meldung (Stand heute
    /// 17:35 Uhr) ist inzwischen abgelaufen." when `ended` of them have run out since.
    static func sentence(ended: Int, stand: Date, reference: Date = Date()) -> String {
        let when = Fmt.relativeDateTime(stand, reference: reference)
        switch ended {
        case ...0: return "Zuletzt (\(when)) gab es keine."
        case 1: return "Die letzte bekannte Meldung (Stand \(when)) ist inzwischen abgelaufen."
        default: return "Die \(ended) letzten bekannten Meldungen (Stand \(when)) sind inzwischen abgelaufen."
        }
    }
}

struct DwdWarning: Decodable, Identifiable {
    let ereignis: String?
    @Lenient var stufe: Int?
    let stufeText: String?
    /// "aktiv" | "erwartet"
    let status: String?
    let beginn: String?
    let ende: String?
    let schlagzeile: String?
    let beschreibung: String?
    let hinweise: String?
    @Lenient var hoeheAbM: Double?
    @Lenient var hoeheBisM: Double?

    var id: String { [ereignis, beginn, ende, schlagzeile].compactMap { $0 }.joined(separator: "|") }

    /// "Amtliche Warnung vor Sturmböen" (the DWD writes the event in capitals).
    var title: String { CalmText.calm(schlagzeile ?? ereignis ?? "Warnung des DWD") }

    /// The announced end has passed.
    func isOver(at reference: Date) -> Bool {
        guard let end = Fmt.parse(ende) else { return false }
        return end < reference
    }

    /// "aktiv" or "erwartet" by the clock: the word of a stored answer may be out of date.
    func statusText(reference: Date) -> String? {
        guard status != nil, let start = Fmt.parse(beginn) else { return status }
        return start > reference ? "erwartet" : "aktiv"
    }

    /// "bis morgen 10:43 Uhr", "ab heute 22:00 Uhr", "ohne Endzeit" (like the website's banner).
    func whenText(reference: Date) -> String {
        if let start = Fmt.parse(beginn), start > reference {
            return "ab " + Fmt.relativeDateTime(start, reference: reference)
        }
        if let end = Fmt.parse(ende) {
            return "bis " + Fmt.relativeDateTime(end, reference: reference)
        }
        return "ohne Endzeit"
    }
}

// MARK: - /api/v1/tools/rain_nowcast

/// DWD radar nowcast at the location: measured 5-minute steps plus the two-hour forecast.
struct NowcastResponse: Decodable {
    struct Summary: Decodable {
        let rainingNow: Bool?
        let rainWithin3kmNow: Bool?
        let radarAnalysis: String?
        @Lenient var analysisAgeMin: Double?
        let nowcastUntil: String?
        /// ISO time, or words when the phase reaches beyond the window ("vor Fensterbeginn").
        let rainStart: String?
        let rainEnd: String?
        @Lenient var expectedMm: Double?
        @Lenient var peakMmH: Double?
        let peakIntensity: String?
        /// Time of the strongest rain.
        let peakAt: String?
        let rainNearbyInNowcast: Bool?
        /// "trocken" | "tropfen" (single drops, no real rain) | "regen"
        let bedeutung: String?
        /// The headline of the server ("Trocken bis mindestens 19:35").
        let kurz: String?
        let text: String?

        func isOver(at reference: Date) -> Bool {
            guard let until = Fmt.parse(nowcastUntil) else { return false }
            return until <= reference
        }
    }

    struct Radar: Decodable {
        let time: [String]
        let nowcastFrom: String?
        let pointMmH: Series<Double>?
        let areaMaxMmH: Series<Double>?
    }

    let generatedAt: String?
    let summary: Summary?
    let radar5min: Radar?
    let sourceErrors: [SourceProblem]?

    /// "Es regnet bis etwa 18:20", "Regen ab etwa 17:55", "Trocken bis mindestens 19:35": the
    /// server's own headline, on older servers built from its times.
    var headline: String {
        guard let s = summary else { return "Keine Radardaten" }
        if let short = s.kurz, !short.isEmpty { return short }
        if s.rainingNow == true {
            if let end = Fmt.parse(s.rainEnd) { return "Es regnet bis etwa \(Fmt.time(end))" }
            return "Es regnet"
        }
        if let start = Fmt.parse(s.rainStart) { return "Regen ab etwa \(Fmt.time(start))" }
        if let until = Fmt.parse(s.nowcastUntil) { return "Trocken bis \(Fmt.time(until))" }
        return "Trocken"
    }

    /// No rain and no drops in the measured and the forecast steps.
    var isDry: Bool {
        guard let s = summary else { return false }
        if let meaning = s.bedeutung { return meaning == "trocken" }
        return s.rainingNow != true && s.rainStart == nil && (s.peakMmH ?? 0) < 0.1
    }

    /// Real rain (not single drops) now or within the two hours.
    var bringsRain: Bool {
        guard let s = summary else { return false }
        if let meaning = s.bedeutung { return meaning == "regen" }
        return s.rainingNow == true || Fmt.parse(s.rainStart) != nil
    }

    /// The forecast of the answer is over: a stored answer from earlier says nothing about now.
    func isOver(at reference: Date) -> Bool { summary?.isOver(at: reference) ?? false }

    struct Step: Identifiable {
        let id: Int
        /// End of the 5-minute interval.
        let end: Date
        let mmh: Double?
        let forecast: Bool
    }

    var steps: [Step] {
        guard let radar = radar5min else { return [] }
        let values = radar.pointMmH?.expanded(radar.time.count) ?? []
        let from = Fmt.parse(radar.nowcastFrom)
        var out: [Step] = []
        for (i, text) in radar.time.enumerated() {
            guard let date = Fmt.parse(text) else { continue }
            let value = values.indices.contains(i) ? values[i] : nil
            out.append(Step(id: i, end: date, mmh: value, forecast: from.map { date >= $0 } ?? false))
        }
        return out
    }
}
