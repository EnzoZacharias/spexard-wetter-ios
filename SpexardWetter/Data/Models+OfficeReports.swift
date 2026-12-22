import Foundation

// MARK: - /api/v1/tools/weather_alerts?detail=full, the text reports of the DWD

struct OfficeReportsResponse: Decodable {
    struct Block: Decodable {
        let titel: String?
        // synoptic overviews
        let synoptischeEntwicklung: String?
        let potentielleWarnelemente: String?
        let modellvergleich: String?
        let konsistenz: String?
        // forecast for NRW
        let von: String?
        let text: String?
    }

    struct Pattern: Decodable {
        let code: String?
        let name: String?
    }

    struct Chapters: Decodable {
        let entwicklungGrosswetterlage: String?
        let clusteranalyse: String?
        let basis: String?
    }

    struct Report: Decodable {
        let produkt: String?
        let ausgegebenLokal: String?
        let dienststelle: String?
        let schlagzeile: String?
        let zeitraum: String?
        let fazit: String?
        let gwl: Pattern?
        let gwlText: String?
        let abschnitte: Chapters?
        let bloecke: [Block]?
        // only the report for NRW
        let wetterlage: String?
        let warnlageBis48h: String?
        let warnlageMittelfrist: String?
        let vorhersage: [Block]?
    }

    struct Reports: Decodable {
        let kurzfrist: Report?
        let mittelfrist: Report?
        let nrw: Report?
    }

    let generatedAt: String?
    let berichte: Reports?
    let sourceErrors: [SourceProblem]?
    let attribution: [String]?
}

extension Endpoint {
    static let officeReports = Endpoint(path: "/api/v1/tools/weather_alerts?detail=full", mock: "mock_dwd_berichte")
}

/// One of the three reports, ready to show.
struct OfficeReport: Identifiable {
    enum Kind: String, CaseIterable {
        case kurzfrist, mittelfrist, nrw

        var label: String {
            switch self {
            case .kurzfrist: return "Kurzfrist"
            case .mittelfrist: return "Mittelfrist"
            case .nrw: return "NRW"
            }
        }
    }

    /// A paragraph, for lists like "FROST: ... NEBEL: ..." with its keyword.
    struct Paragraph {
        let keyword: String?
        let text: String
    }

    struct Part {
        let title: String
        let paragraphs: [Paragraph]
    }

    struct Section {
        let title: String
        let parts: [Part]
    }

    let kind: Kind
    let product: String?
    let issued: String?
    let office: String?
    let headline: String?
    let period: String?
    let summary: Part?
    let sections: [Section]

    var id: String { kind.rawValue }
}

extension OfficeReport {
    static func all(_ data: OfficeReportsResponse) -> [OfficeReport] {
        var out: [OfficeReport] = []
        if let report = data.berichte?.kurzfrist { out.append(overview(.kurzfrist, report)) }
        if let report = data.berichte?.mittelfrist { out.append(overview(.mittelfrist, report)) }
        if let report = data.berichte?.nrw { out.append(state(report)) }
        return out
    }

    private static func overview(_ kind: Kind, _ report: OfficeReportsResponse.Report) -> OfficeReport {
        var sections: [Section] = []
        for block in report.bloecke ?? [] {
            let parts: [Part?] = [
                part("Synoptische Entwicklung", block.synoptischeEntwicklung),
                part("Mögliche Warnereignisse", block.potentielleWarnelemente),
                part("Modellvergleich", block.modellvergleich),
                part("Konsistenz zu früheren Läufen", block.konsistenz),
            ]
            sections.append(Section(title: block.titel ?? "Vorhersage", parts: parts.compactMap { $0 }))
        }
        var pattern: String?
        if let code = report.gwl?.code {
            pattern = [code, report.gwl?.name, report.gwlText].compactMap { $0 }.joined(separator: ", ")
        }
        let extra: [Part?] = [
            part("Großwetterlage", pattern ?? report.gwlText),
            part("Entwicklung der Großwetterlage im Ensemble", report.abschnitte?.entwicklungGrosswetterlage),
            part("Clusteranalyse", report.abschnitte?.clusteranalyse),
            part("Grundlage", report.abschnitte?.basis),
        ]
        let background = extra.compactMap { $0 }
        if !background.isEmpty { sections.append(Section(title: "Großwetterlage und Grundlage", parts: background)) }
        return OfficeReport(
            kind: kind,
            product: report.produkt,
            issued: report.ausgegebenLokal,
            office: report.dienststelle,
            headline: report.schlagzeile,
            period: report.zeitraum,
            summary: part("Fazit", report.fazit),
            sections: sections.filter { !$0.parts.isEmpty }
        )
    }

    private static func state(_ report: OfficeReportsResponse.Report) -> OfficeReport {
        let warnings: [Part?] = [
            part("Bis 48 Stunden", report.warnlageBis48h),
            part("Danach", report.warnlageMittelfrist),
        ]
        var sections: [Section] = [Section(title: "Warnlage", parts: warnings.compactMap { $0 })]
        for block in report.vorhersage ?? [] {
            let from = Fmt.parse(block.von).map { "Ab \(Fmt.weekdayShort($0)) \(Fmt.time($0)) Uhr" } ?? "Vorhersage"
            sections.append(Section(title: block.titel ?? "Vorhersage", parts: [part(from, block.text)].compactMap { $0 }))
        }
        return OfficeReport(
            kind: .nrw,
            product: report.produkt,
            issued: report.ausgegebenLokal,
            office: report.dienststelle,
            headline: report.schlagzeile,
            period: nil,
            summary: part("Wetterlage", report.wetterlage),
            sections: sections.filter { !$0.parts.isEmpty }
        )
    }

    /// nil without text.
    private static func part(_ title: String, _ text: String?) -> Part? {
        let clean = (text ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty else { return nil }
        if let items = keywords(clean) { return Part(title: title, paragraphs: items) }
        let lines = clean.components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
        return Part(title: title, paragraphs: lines.map { Paragraph(keyword: nil, text: Fmt.keepUnits($0)) })
    }

    /// "FROST: a. NEBEL: b." -> Frost, Nebel; nil when the text is not such a list.
    static func keywords(_ text: String) -> [Paragraph]? {
        let pattern = "(?:^|\\s)([A-ZÄÖÜ]{4,}(?:[ /-][A-ZÄÖÜ]{3,})?):\\s"
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return nil }
        let whole = text as NSString
        let hits = regex.matches(in: text, range: NSRange(location: 0, length: whole.length))
        guard hits.count > 1, hits[0].range.location == 0 else { return nil }
        var out: [Paragraph] = []
        for (i, hit) in hits.enumerated() {
            let word = whole.substring(with: hit.range(at: 1))
            let start = hit.range.location + hit.range.length
            let end = i + 1 < hits.count ? hits[i + 1].range.location : whole.length
            guard end > start else { continue }
            let body = whole.substring(with: NSRange(location: start, length: end - start)).trimmingCharacters(in: .whitespacesAndNewlines)
            let keyword = String(word.prefix(1)) + String(word.dropFirst()).lowercased()
            out.append(Paragraph(keyword: keyword, text: Fmt.keepUnits(body)))
        }
        return out
    }
}
