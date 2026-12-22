import SwiftUI
import WidgetKit

extension Endpoint {
    /// Today's report (the same answer as the tab "Bericht" → "Heute").
    static let reportToday = Endpoint(path: "/api/v1/wetterbericht?art=heute", mock: "mock_bericht_heute")
}

/// What the "Wetterbericht" widget shows: the headline and the short version of today's report.
struct ReportWidgetData {
    let headline: String
    let sentences: [String]
    /// "17:46 Uhr" (when the server wrote the report).
    let written: String?
    let offline: Bool

    static func load() async -> ReportWidgetData? {
        guard let result: Fetched<ReportResponse> = try? await APIClient().fetch(.reportToday, timeout: 15) else { return nil }
        return ReportWidgetData(result.value, offline: result.fromCache)
    }

    init?(_ report: ReportResponse, offline: Bool) {
        let sentences = report.kurzfassung ?? []
        guard let headline = report.schlagzeile ?? sentences.first else { return nil }
        self.headline = Fmt.keepUnits(headline)
        self.sentences = sentences.map(Fmt.keepUnits)
        written = report.stand?.split(separator: ",").last.map { $0.trimmingCharacters(in: .whitespaces) }
        self.offline = offline
    }
}

/// "Wetterbericht" widget: read the day in two or three sentences, without opening the app.
struct ReportWidgetContent: View {
    let family: WidgetFamily
    let data: ReportWidgetData?
    var placeholder = false

    var body: some View {
        if placeholder {
            WidgetPlaceholder()
        } else if let data {
            if family == .accessoryRectangular {
                Text(data.headline)
                    .font(.caption.weight(.semibold))
                    .lineLimit(3)
                    .minimumScaleFactor(0.8)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
                    .accessibilityLabel("Wetterbericht: \(data.headline)")
            } else {
                page(data)
            }
        } else {
            WidgetNoData()
        }
    }

    private func page(_ data: ReportWidgetData) -> some View {
        let large = family == .systemLarge
        return VStack(alignment: .leading, spacing: large ? 10 : 5) {
            HStack {
                Label("Wetterbericht", systemImage: "newspaper").font(.caption2.weight(.semibold))
                Spacer(minLength: 4)
                if let written = data.written {
                    RefreshTimeButton(text: data.offline ? "Stand \(written)" : written)
                }
            }
            .opacity(0.85)
            Text(data.headline)
                .font(.system(large ? .title3 : .subheadline, design: .serif).weight(.semibold))
                .lineLimit(large ? 4 : 2)
                .minimumScaleFactor(0.85)
                .widgetAccentable()
            Text(data.sentences.joined(separator: " "))
                .font(.system(large ? .callout : .caption, design: .serif))
                .opacity(0.95)
                .minimumScaleFactor(0.85)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
        .foregroundStyle(.white)
        .accessibilityElement(children: .combine)
    }
}
