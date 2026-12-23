import SwiftUI

/// Start screen: the best hours for the road bike today and tomorrow; a tap opens the notes of the
/// server for both days.
struct RideCard: View {
    /// Time of the last update of the start screen: a refresh there refreshes the card.
    let refreshed: Date?
    @StateObject private var loader = Loader<BriefingResponse>()
    @State private var showDays = false

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            CardTitle("Rennrad-Fenster", systemImage: "bicycle")
            if let data = loader.value, !data.openDays.isEmpty {
                ForEach(data.openDays) { day in
                    RideRow(day: day, reference: data.reference)
                }
                if loader.fromCache { StoredNote(date: loader.date) }
                Button {
                    showDays = true
                } label: {
                    HStack(spacing: 4) {
                        Text("\(data.span) im Einzelnen")
                        Image(systemName: "chevron.right")
                    }
                    .font(.footnote.weight(.semibold))
                    .frame(minHeight: 32)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            } else if let error = loader.error {
                StateMessage(kind: .error, text: error) { await loader.reload() }
            } else if loader.value != nil {
                StateMessage(kind: .empty, text: "Für heute und morgen liegen gerade keine Stundenwerte vor.")
            } else {
                StateMessage(kind: .loading)
            }
        }
        .card()
        .task(id: refreshed) {
            await loader.loadIfNeeded(.briefing, maxAge: 1200)
            // screenshots: `-showBriefing` opens the notes
            if ProcessInfo.processInfo.arguments.contains("-showBriefing") { showDays = true }
        }
        .sheet(isPresented: $showDays) {
            if let data = loader.value { BriefingSheet(data: data, date: loader.date, fromCache: loader.fromCache) }
        }
    }
}

/// "Morgen  07:27 bis 16:51 Uhr" with wind and route hint, or why there is no window.
struct RideRow: View {
    let day: BriefingResponse.Day
    let reference: Date
    /// All windows and the limits (sheet) or only the best window (card).
    var full = false

    private var windows: [BriefingResponse.Window] {
        let all = day.openWindows(reference: reference)
        return full ? all : Array(all.prefix(1))
    }

    /// Why there is no window: the reason of the server, or its windows have passed.
    private var noWindow: String {
        if let given = day.rennrad?.fenster, !given.isEmpty { return "Das Fenster ist schon vorbei." }
        return day.rennrad?.hinweis ?? "Kein passendes Fenster."
    }

    private func detail(_ window: BriefingResponse.Window) -> String {
        var parts: [String] = []
        if let wind = window.wind { parts.append(BriefingWords.directionsInWords(wind)) }
        if let rain = window.regenMaxPct, rain > 0 { parts.append("Regenrisiko höchstens \(Fmt.percent(rain))") }
        return parts.joined(separator: ", ")
    }

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            // the sheet has the day as heading of the card
            if !full { Text(day.title(reference: reference)).font(.subheadline).opacity(0.9).frame(width: 62, alignment: .leading) }
            VStack(alignment: .leading, spacing: 6) {
                if windows.isEmpty {
                    Text(noWindow).font(.subheadline)
                }
                ForEach(Array(windows.enumerated()), id: \.offset) { _, window in
                    windowView(window)
                }
                if full, let limits = day.rennrad?.einschraenkungen, !limits.isEmpty {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Warum nicht länger").font(.caption.weight(.semibold))
                        ForEach(limits, id: \.self) { Text($0).font(.caption) }
                    }
                    .opacity(0.9)
                }
            }
            .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .accessibilityElement(children: .combine)
    }

    private func windowView(_ window: BriefingResponse.Window) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(BriefingWords.time(window)).font(.subheadline.weight(.semibold).monospacedDigit())
            Text(detail(window)).font(.footnote)
            if let hint = window.hinweis ?? day.rennrad?.windtipp {
                Text(BriefingWords.directionsInWords(hint)).font(.footnote).opacity(0.85)
            }
            if let ice = window.eis { Text(ice).font(.footnote).foregroundStyle(.orange) }
        }
    }
}

/// One line in a card of the start screen: its values are the stored ones of an earlier answer.
struct StoredNote: View {
    let date: Date?

    var body: some View {
        if let date {
            Label("Gespeicherter Stand: \(Fmt.relativeDateTime(date, reference: Date()))", systemImage: "icloud.slash")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.orange)
        }
    }
}

/// Both days in detail: ride windows with their limits, everything that stands out, the confidence.
struct BriefingSheet: View {
    let data: BriefingResponse
    let date: Date?
    let fromCache: Bool
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    if fromCache { OfflineBanner(date: date) }
                    ForEach(data.openDays) { day in
                        BriefingDayCard(day: day, reference: data.reference)
                    }
                    SourceProblemsView(data.sourceErrors)
                    Text("Ein Rennrad-Fenster ist hell, hat unter 20 % Regenrisiko, Böen unter 40 km/h und frostfreien Boden. Das beste steht zuerst.")
                        .font(.caption)
                        .opacity(0.85)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.horizontal, 4)
                    StandFooter(date: date, fromCache: fromCache, sources: "Wetterdaten: Open-Meteo.com (CC BY 4.0) · Deutscher Wetterdienst")
                }
                .padding(16)
            }
            .screenBackground()
            .navigationTitle(data.span)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Fertig") { dismiss() }
                }
            }
        }
    }
}

struct BriefingDayCard: View {
    let day: BriefingResponse.Day
    let reference: Date

    private var sky: String {
        var parts: [String] = []
        if let text = day.himmel { parts.append(text) }
        if let text = day.wind { parts.append("Wind \(BriefingWords.directionsInWords(text))") }
        if let text = day.sonne { parts.append("Sonne \(text) Uhr") }
        return parts.joined(separator: " · ")
    }

    /// "Kurzfrist: Die Konsistenz ..." without the name of the report.
    private var office: String? {
        guard let text = day.konfidenz?.dwd else { return nil }
        return text.hasPrefix("Kurzfrist: ") ? String(text.dropFirst(11)) : text
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline) {
                Text(day.title(reference: reference)).font(.title3.weight(.semibold))
                Spacer()
                if let level = day.konfidenz?.stufe {
                    Text("Sicherheit \(level)").font(.footnote.weight(.semibold))
                    InfoButton("konfidenz", compact: true)
                }
            }
            if !sky.isEmpty { Text(sky).font(.footnote).fixedSize(horizontal: false, vertical: true) }
            if let why = day.konfidenz?.warum {
                Text("Warum nicht hoch: \(why)").font(.footnote).opacity(0.85).fixedSize(horizontal: false, vertical: true)
            }
            Label("Rennrad", systemImage: "bicycle").font(.footnote.weight(.semibold)).opacity(0.85)
            RideRow(day: day, reference: reference, full: true)
            if let notes = day.besonderheiten, !notes.isEmpty {
                Label("Was auffällt", systemImage: "eye").font(.footnote.weight(.semibold)).opacity(0.85)
                ForEach(notes, id: \.self) { note in
                    noteRow(note)
                }
            }
            if let office {
                Text("Einschätzung des DWD: \(office)").font(.footnote).opacity(0.85).fixedSize(horizontal: false, vertical: true)
            }
        }
        .card()
    }

    private func noteRow(_ note: String) -> some View {
        let parts = BriefingWords.split(note)
        return VStack(alignment: .leading, spacing: 1) {
            if let topic = parts.topic { Text(topic).font(.subheadline.weight(.semibold)) }
            Text(Fmt.keepUnits(parts.text)).font(.footnote)
        }
        .fixedSize(horizontal: false, vertical: true)
        .accessibilityElement(children: .combine)
    }
}
