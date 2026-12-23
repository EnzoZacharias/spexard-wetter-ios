import SwiftUI

/// Walk, road bike, run, laundry and stars with their best hours of the next days. Rules, windows and
/// reasons come from the server.
struct BestTimeScreen: View {
    @StateObject private var loader = Loader<BestTimeResponse>()
    @State private var showDays = ProcessInfo.processInfo.arguments.contains("-showBriefing")

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                if loader.fromCache { OfflineBanner(date: loader.date, problem: loader.problem) }
                if let data = loader.value {
                    ForEach(data.taetigkeiten) { activity in
                        ActivityCard(activity: activity, reference: data.reference, showDays: activity.id == BestTimeWords.bike ? { showDays = true } : nil)
                    }
                    RulesCard(activities: data.taetigkeiten)
                    SourceProblemsView(data.sourceErrors)
                } else if let error = loader.error {
                    StateMessage(kind: .error, text: error) { await loader.reload() }.card()
                } else {
                    StateMessage(kind: .loading).card()
                }
                StandFooter(date: loader.date, fromCache: loader.fromCache, sources: "Wetterdaten: Open-Meteo.com (CC BY 4.0) · Straßen und Warnungen: Deutscher Wetterdienst · Sonne und Mond: berechnet")
            }
            .padding(16)
        }
        .screenshotAtBottom()
        .refreshable {
            Haptics.armRefresh()
            await loader.load(.bestTime)
        }
        .task { await loader.loadIfNeeded(.bestTime, maxAge: 900) }
        .reloadOnReturn { await loader.loadIfNeeded(.bestTime, maxAge: 900) }
        .sheet(isPresented: $showDays) { BriefingSheet() }
        .screenBackground()
        .navigationTitle("Beste Zeit")
        .navigationBarTitleDisplayMode(.inline)
    }
}

/// One activity: the best time as the answer, why, the alternatives and every other day.
struct ActivityCard: View {
    let activity: BestTimeResponse.Activity
    let reference: Date
    /// Opens the notes on today and tomorrow (road bike).
    var showDays: (() -> Void)?
    @State private var showOthers = false

    var body: some View {
        let windows = activity.open(at: reference)
        VStack(alignment: .leading, spacing: 10) {
            CardTitle(activity.name, systemImage: BestTimeWords.symbol(activity.id), info: BestTimeWords.info(activity.id))
            if let best = windows.first {
                BestWindowView(window: best, reference: reference, big: true)
            } else {
                Text(Fmt.keepUnits(activity.closedText(at: reference))).font(.subheadline.weight(.semibold))
                    .fixedSize(horizontal: false, vertical: true)
            }
            if windows.count > 1 {
                Text("Geht auch").font(.caption.weight(.semibold)).opacity(0.75).padding(.top, 2)
                ForEach(windows.dropFirst()) { window in
                    BestWindowView(window: window, reference: reference, big: false)
                }
            }
            if let others = activity.andereTage, !others.isEmpty {
                DisclosureGroup(isExpanded: $showOthers) {
                    otherDays(others)
                } label: {
                    Text(windows.isEmpty ? "Tag für Tag" : "Und die anderen Tage?").font(.footnote.weight(.semibold))
                }
                .tint(.white)
            }
            if let showDays {
                Button(action: showDays) {
                    HStack(spacing: 4) {
                        Text("Was heute und morgen auffällt")
                        Image(systemName: "chevron.right")
                    }
                    .font(.footnote.weight(.semibold))
                    .frame(minHeight: 32)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .card()
    }

    private func otherDays(_ lines: [String]) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            ForEach(lines, id: \.self) { line in
                let parts = BestTimeWords.split(line)
                VStack(alignment: .leading, spacing: 1) {
                    if !parts.day.isEmpty { Text(parts.day).font(.footnote.weight(.semibold)) }
                    Text(BestTimeWords.reason(parts.why)).font(.footnote).opacity(0.85)
                }
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityElement(children: .combine)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.top, 6)
    }
}

/// "Do 8 bis 16 Uhr", "Morgen", "nur Tendenz" and the reason below.
struct BestWindowView: View {
    let window: BestTimeResponse.Window
    let reference: Date
    let big: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            // with large letters the small words go below the time
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    time.fixedSize()
                    tags
                    Spacer(minLength: 0)
                }
                VStack(alignment: .leading, spacing: 4) {
                    time.fixedSize(horizontal: false, vertical: true)
                    HStack(spacing: 8) { tags }
                }
            }
            if let why = window.grund {
                Text(BestTimeWords.reason(why)).font(.footnote).opacity(0.9).fixedSize(horizontal: false, vertical: true)
            }
        }
        .accessibilityElement(children: .combine)
    }

    private var time: some View {
        Text(window.zeit)
            .font(big ? .title3.weight(.semibold) : .subheadline.weight(.semibold))
            .monospacedDigit()
    }

    @ViewBuilder
    private var tags: some View {
        if let day = BestTimeWords.day(window, reference: reference) { TagView(day.lowercased()) }
        if window.tendenz == true { TagView("nur Tendenz") }
    }
}

/// Small word in a capsule next to a value.
struct TagView: View {
    let text: String

    init(_ text: String) { self.text = text }

    var body: some View {
        Text(text)
            .font(.caption2.weight(.semibold))
            .lineLimit(1)
            .fixedSize()
            .padding(.horizontal, 7)
            .padding(.vertical, 2)
            .background(Capsule().fill(.white.opacity(0.18)))
    }
}

/// The limits behind the windows, own settings and no official values.
struct RulesCard: View {
    let activities: [BestTimeResponse.Activity]
    @State private var open = false

    var body: some View {
        DisclosureGroup(isExpanded: $open) {
            VStack(alignment: .leading, spacing: 10) {
                ForEach(activities) { activity in
                    if let rule = activity.regel {
                        VStack(alignment: .leading, spacing: 1) {
                            Text(activity.name).font(.footnote.weight(.semibold))
                            Text(Fmt.keepUnits(rule)).font(.footnote).opacity(0.85)
                        }
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityElement(children: .combine)
                    }
                }
                Text("Bis morgen Abend zählt das Regenrisiko aus vielen Rechenläufen. Danach ist nur bekannt, wie viele von vier Modellen Regen rechnen: Solche Zeiten sind eine Tendenz. Die Grenzen sind eigene Einstellungen, keine amtlichen Werte. Fehlt ein Wert, zählt die Stunde nicht.")
                    .font(.caption)
                    .opacity(0.8)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.top, 8)
        } label: {
            Label("Wie wird gerechnet?", systemImage: "function").font(.footnote.weight(.semibold))
        }
        .tint(.white)
        .card()
    }
}
