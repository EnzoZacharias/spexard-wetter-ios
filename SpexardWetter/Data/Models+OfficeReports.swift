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

    /// The chapters below the days. The DWD sets their headings freely ("Sturm", "Frost/Glätte"), so
    /// every key of the server is kept, known or not.
    struct Chapters: Decodable {
        /// Key (camelCase, "frostGlätte") -> text.
        let texts: [String: String]

        init(from decoder: Decoder) throws {
            let container = try decoder.container(keyedBy: AnyKey.self)
            var out: [String: String] = [:]
            for key in container.allKeys {
                if let text = try? container.decode(String.self, forKey: key) { out[key.stringValue] = text }
            }
            texts = out
        }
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
        /// Further chapters of the report for NRW.
        let weitere: [Block]?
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
        /// Open without a tap.
        var open = false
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
                part("Außerdem", block.text),
            ]
            sections.append(Section(title: block.titel ?? "Vorhersage", parts: parts.compactMap { $0 }, open: sections.isEmpty))
        }
        let chapters: [String: String] = report.abschnitte?.texts ?? [:]
        // storm, snow, ice: open at once, these are the chapters people look for
        sections.append(Section(title: hazardTitle, parts: hazards(chapters), open: true))
        var pattern: String?
        if let code = report.gwl?.code {
            pattern = [code, report.gwl?.name, report.gwlText].compactMap { $0 }.joined(separator: ", ")
        }
        var background: [Part] = []
        if let first = part("Großwetterlage", pattern ?? report.gwlText) { background.append(first) }
        for chapter in modelChapters {
            if let next = part(chapter.title, chapters[chapter.key]) { background.append(next) }
        }
        let backgroundTitle = background.count > 1 ? "Großwetterlage und Modelle" : (background.first?.title ?? "")
        sections.append(Section(title: backgroundTitle, parts: background))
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

    static let hazardTitle = "Mögliche Warnereignisse"

    /// Chapters about the models, in the order of the report; all others describe the weather itself.
    private static let modelChapters: [(key: String, title: String)] = [
        ("entwicklungGrosswetterlage", "Entwicklung der Großwetterlage"),
        ("modellvergleich", "Modellvergleich"),
        ("konsistenz", "Konsistenz zu früheren Läufen"),
        ("clusteranalyse", "Clusteranalyse"),
        ("plumes", "Rauchfahnen (Plumes)"),
        ("efiEps", "EFI und EPS"),
        ("basis", "Grundlage"),
    ]

    /// Usual headings of the weather chapters, the most important first.
    private static let hazardChapters: [(key: String, title: String)] = [
        ("potentielleWarnelemente", "Überblick"),
        ("sturm", "Sturm"),
        ("wind", "Wind"),
        ("gewitter", "Gewitter"),
        ("starkregen", "Starkregen"),
        ("dauerregen", "Dauerregen"),
        ("dauerregenSchnee", "Dauerregen und Schnee"),
        ("schnee", "Schnee"),
        ("frostGlätte", "Frost und Glätte"),
        ("frost", "Frost"),
        ("glätte", "Glätte"),
        ("nebel", "Nebel"),
        ("hitze", "Hitze"),
    ]

    /// The weather chapters: the known ones first, then every other one under its own heading.
    private static func hazards(_ chapters: [String: String]) -> [Part] {
        var rest: [String: String] = chapters
        for chapter in modelChapters { rest[chapter.key] = nil }
        var out: [Part] = []
        for chapter in hazardChapters {
            if let next = part(chapter.title, rest[chapter.key]) { out.append(next) }
            rest[chapter.key] = nil
        }
        for key in rest.keys.sorted() {
            if let next = part(heading(key), rest[key]) { out.append(next) }
        }
        return out
    }

    /// "schauerGewitter" -> "Schauer, Gewitter"; text without a heading of its own -> "Außerdem".
    static func heading(_ key: String) -> String {
        if key == "text" || key == "abschnitt" { return "Außerdem" }
        var words: [String] = []
        for letter in key {
            if letter.isUppercase || words.isEmpty {
                words.append(String(letter).uppercased())
            } else {
                words[words.count - 1].append(letter)
            }
        }
        return words.joined(separator: ", ")
    }

    private static func state(_ report: OfficeReportsResponse.Report) -> OfficeReport {
        let warnings: [Part?] = [
            part("Bis 48 Stunden", report.warnlageBis48h),
            part("Danach", report.warnlageMittelfrist),
        ]
        var sections: [Section] = [Section(title: "Warnlage", parts: warnings.compactMap { $0 }, open: true)]
        for block in report.vorhersage ?? [] {
            let from = Fmt.parse(block.von).map { "Ab \(Fmt.weekdayShort($0)) \(Fmt.time($0)) Uhr" } ?? "Vorhersage"
            sections.append(Section(title: block.titel ?? "Vorhersage", parts: [part(from, block.text)].compactMap { $0 }))
        }
        for block in report.weitere ?? [] {
            sections.append(Section(title: block.titel ?? "Außerdem", parts: [part("Wortlaut", block.text)].compactMap { $0 }))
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
