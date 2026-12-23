import SwiftUI

/// Start screen: the best hours of the next days, the road bike first with its reason, the other
/// activities with one line each. Same answer as the screen "Beste Zeit", which a tap opens.
struct RideCard: View {
    /// Time of the last update of the start screen: a refresh there refreshes the card.
    let refreshed: Date?
    @StateObject private var loader = Loader<BestTimeResponse>()
    @Environment(\.openRoute) private var openRoute

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            CardTitle("Beste Zeit", systemImage: "clock.badge.checkmark")
            if let data = loader.value {
                rows(data)
                if loader.fromCache { StoredNote(date: loader.date, problem: loader.problem) }
                Button {
                    openRoute(.more(.bestezeit))
                } label: {
                    HStack(spacing: 4) {
                        Text("Alle Zeiten und Gründe")
                        Image(systemName: "chevron.right")
                    }
                    .font(.footnote.weight(.semibold))
                    .frame(minHeight: 32)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            } else if let error = loader.error {
                StateMessage(kind: .error, text: error) { await loader.reload() }
            } else {
                StateMessage(kind: .loading)
            }
        }
        .card()
        .task(id: refreshed) { await loader.loadIfNeeded(.bestTime, maxAge: 1200) }
    }

    @ViewBuilder
    private func rows(_ data: BestTimeResponse) -> some View {
        if let bike = data.bikeFirst.first {
            BestTimeRow(activity: bike, reference: data.reference, withReason: true)
        }
        if data.taetigkeiten.count > 1 {
            Divider().overlay(.white.opacity(0.2))
            VStack(alignment: .leading, spacing: 8) {
                ForEach(data.bikeFirst.dropFirst()) { activity in
                    BestTimeRow(activity: activity, reference: data.reference, withReason: false)
                }
            }
        }
    }
}

/// "Laufen  Do 10 bis 18 Uhr", for the road bike with wind and route hint.
struct BestTimeRow: View {
    let activity: BestTimeResponse.Activity
    let reference: Date
    let withReason: Bool

    var body: some View {
        let best = activity.open(at: reference).first
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Image(systemName: BestTimeWords.symbol(activity.id))
                .font(.footnote)
                .frame(width: 22)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(activity.name).font(.subheadline)
                    Spacer(minLength: 4)
                    if let best {
                        Text(best.tendenz == true ? "\(best.zeit) (Tendenz)" : best.zeit)
                            .font(.subheadline.weight(.semibold).monospacedDigit())
                            .multilineTextAlignment(.trailing)
                    } else {
                        Text(activity.closedWord(at: reference)).font(.subheadline).opacity(0.75)
                    }
                }
                if withReason {
                    Text(BestTimeWords.reason(best?.grund ?? activity.closedText(at: reference)))
                        .font(.footnote)
                        .opacity(0.9)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .accessibilityElement(children: .combine)
    }
}

/// One line in a card of the start screen: its values are the stored ones of an earlier answer.
struct StoredNote: View {
    let date: Date?
    var problem: FetchProblem?

    var body: some View {
        if let date {
            Label("Gespeicherter Stand: \(Fmt.relativeDateTime(date, reference: Date()))", systemImage: problem?.symbol ?? "clock.arrow.circlepath")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.orange)
        }
    }
}

/// Today and tomorrow in the notes of the server: the sky, what stands out and how sure it is. The road
/// bike windows stand on the screen behind it, here only why they are not longer.
struct BriefingSheet: View {
    @StateObject private var loader = Loader<BriefingResponse>()
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    if loader.fromCache { OfflineBanner(date: loader.date, problem: loader.problem) }
                    if let data = loader.value, !data.openDays.isEmpty {
                        ForEach(data.openDays) { day in
                            BriefingDayCard(day: day, reference: data.reference)
                        }
                        SourceProblemsView(data.sourceErrors)
                    } else if loader.value != nil {
                        StateMessage(kind: .empty, text: "Für heute und morgen liegen gerade keine Stundenwerte vor.").card()
                    } else if let error = loader.error {
                        StateMessage(kind: .error, text: error) { await loader.reload() }.card()
                    } else {
                        StateMessage(kind: .loading).card()
                    }
                    StandFooter(date: loader.date, fromCache: loader.fromCache, sources: "Wetterdaten: Open-Meteo.com (CC BY 4.0) · Deutscher Wetterdienst")
                }
                .padding(16)
            }
            .screenBackground()
            .navigationTitle(loader.value?.span ?? "Heute und morgen")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Fertig") { dismiss() }
                }
            }
        }
        .task { await loader.loadIfNeeded(.briefing, maxAge: 1200) }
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
            if !sky.isEmpty { Text(Fmt.keepUnits(sky)).font(.footnote).fixedSize(horizontal: false, vertical: true) }
            if let why = day.konfidenz?.warum {
                Text("Warum nicht hoch: \(why)").font(.footnote).opacity(0.85).fixedSize(horizontal: false, vertical: true)
            }
            if let limits = day.rennrad?.einschraenkungen, !limits.isEmpty {
                VStack(alignment: .leading, spacing: 2) {
                    Label("Was das Rennrad-Fenster begrenzt", systemImage: "bicycle").font(.footnote.weight(.semibold))
                    ForEach(limits, id: \.self) { Text(Fmt.keepUnits($0)).font(.footnote) }
                }
                .opacity(0.9)
                .accessibilityElement(children: .combine)
            }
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
