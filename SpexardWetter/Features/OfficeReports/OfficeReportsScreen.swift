import SwiftUI

/// What the meteorologists of the DWD write, word for word: the short and medium range overview of
/// Germany and the report for NRW.
struct OfficeReportsScreen: View {
    @StateObject private var loader = Loader<OfficeReportsResponse>()
    @State private var kind: String = LaunchArgs.option ?? OfficeReport.Kind.kurzfrist.rawValue

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    if loader.fromCache { OfflineBanner(date: loader.date) }
                    if let data = loader.value {
                        content(data)
                    } else if let error = loader.error {
                        StateMessage(kind: .error, text: error) { await loader.reload() }.card()
                    } else {
                        StateMessage(kind: .loading, text: "Die Berichte werden geladen …").card()
                    }
                }
                .padding(16)
            }
            .refreshable {
                Haptics.armRefresh()
                await loader.reload()
            }
            .task {
                await loader.loadIfNeeded(.officeReports, maxAge: 900)
                // screenshots: `-scrollBottom` shows the chapters on storm, snow and ice
                guard ProcessInfo.processInfo.arguments.contains("-scrollBottom"), let target = hazardId else { return }
                try? await Task.sleep(nanoseconds: 400_000_000)
                proxy.scrollTo(target, anchor: .top)
            }
        }
        .screenBackground()
        .navigationTitle("DWD-Berichte")
        .navigationBarTitleDisplayMode(.inline)
    }

    private var hazardId: String? {
        guard let data = loader.value,
              let report = OfficeReport.all(data).first(where: { $0.id == kind }),
              let index = report.sections.firstIndex(where: { $0.title == OfficeReport.hazardTitle }) else { return nil }
        return "\(report.id)/\(index)"
    }

    @ViewBuilder
    private func content(_ data: OfficeReportsResponse) -> some View {
        let reports = OfficeReport.all(data)
        if let shown = reports.first(where: { $0.id == kind }) ?? reports.first {
            if reports.count > 1 {
                Picker("Bericht", selection: Binding(get: { shown.id }, set: { kind = $0 })) {
                    ForEach(reports) { report in
                        Text(report.kind.label).tag(report.id)
                    }
                }
                .pickerStyle(.segmented)
            }
            OfficeReportHead(report: shown)
            ForEach(Array(shown.sections.enumerated()), id: \.offset) { i, section in
                OfficeReportSection(section: section, open: section.open)
                    // another report starts with its own open and closed parts
                    .id("\(shown.id)/\(i)")
            }
            Text("Diese Berichte schreibt der DWD für Fachleute. Begriffe wie Höhenkeil, Trog oder Inversion erklärt das Lexikon.")
                .font(.caption)
                .opacity(0.85)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 4)
            // a missing report has no segment above
            SourceProblemsView(data.sourceErrors)
            StandFooter(date: loader.date, fromCache: loader.fromCache, sources: "Quelle: Deutscher Wetterdienst (DWD)")
        } else {
            StateMessage(kind: .empty, text: data.sourceErrors?.first?.message ?? "Die Textberichte des DWD sind gerade nicht verfügbar.").card()
        }
    }
}

/// Headline, conclusion and origin of a report.
struct OfficeReportHead: View {
    let report: OfficeReport

    private var origin: String {
        var parts: [String] = []
        if let issued = Fmt.parse(report.issued) { parts.append("Ausgegeben \(Fmt.relativeDateTime(issued, reference: Date()))") }
        if let office = report.office { parts.append(office) }
        return parts.joined(separator: ", ")
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if let headline = report.headline {
                Text(Fmt.keepUnits(headline))
                    .font(.system(.title3, design: .serif).weight(.semibold))
                    .accessibilityAddTraits(.isHeader)
            }
            if let summary = report.summary { OfficeReportPart(part: summary) }
            VStack(alignment: .leading, spacing: 2) {
                if let product = report.product { Text(product) }
                if !origin.isEmpty { Text(origin) }
                if let period = report.period { Text(period) }
            }
            .font(.caption)
            .opacity(0.85)
        }
        .fixedSize(horizontal: false, vertical: true)
        .textSelection(.enabled)
        .card()
    }
}

/// One day of the overview; a tap on the heading opens and closes it.
struct OfficeReportSection: View {
    let section: OfficeReport.Section
    @State private var open: Bool

    init(section: OfficeReport.Section, open: Bool) {
        self.section = section
        _open = State(initialValue: open)
    }

    var body: some View {
        DisclosureGroup(isExpanded: $open) {
            VStack(alignment: .leading, spacing: 14) {
                ForEach(Array(section.parts.enumerated()), id: \.offset) { _, part in
                    OfficeReportPart(part: part)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.top, 10)
            .textSelection(.enabled)
        } label: {
            Text(section.title)
                .font(.subheadline.weight(.semibold))
                .multilineTextAlignment(.leading)
        }
        .tint(.white)
        .card()
    }
}

struct OfficeReportPart: View {
    let part: OfficeReport.Part

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(part.title)
                .font(.caption.weight(.semibold))
                .textCase(.uppercase)
                .opacity(0.85)
            ForEach(Array(part.paragraphs.enumerated()), id: \.offset) { _, paragraph in
                VStack(alignment: .leading, spacing: 1) {
                    if let keyword = paragraph.keyword { Text(keyword).font(.footnote.weight(.bold)) }
                    Text(paragraph.text).font(.system(.callout, design: .serif)).lineSpacing(2)
                }
            }
        }
        .fixedSize(horizontal: false, vertical: true)
    }
}

/// Large-scale page: the way to the reports.
struct OfficeReportsLinkRow: View {
    var body: some View {
        NavigationLink(value: MoreDestination.dwdberichte) {
            HStack(spacing: 12) {
                Image(systemName: MoreDestination.dwdberichte.systemImage).font(.title3)
                VStack(alignment: .leading, spacing: 2) {
                    Text("DWD-Berichte im Wortlaut").font(.subheadline.weight(.semibold))
                    Text(MoreDestination.dwdberichte.subtitle).font(.footnote)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).opacity(0.6)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .card()
    }
}
