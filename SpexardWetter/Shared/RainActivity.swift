import ActivityKit
import AppIntents
import SwiftUI

/// Live activity "Regen im Blick": countdown to the rain on the lock screen and in the Dynamic Island.
/// It has no push: the numbers belong to the time of the radar image, "Neu laden" asks the server again.
struct RainActivityAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        let raining: Bool
        let start: Date?
        let end: Date?
        let mm: Double?
        /// Time of the radar image the nowcast starts from.
        let radar: Date
        /// End of the nowcast.
        let until: Date
        /// Begin of the first bar; every bar is 5 minutes.
        let first: Date
        /// mm/h
        let rates: [Double]
    }

    let place: String
}

extension RainActivityAttributes.ContentState {
    /// nil without radar data.
    init?(summary: NowcastResponse.Summary?, times: [String], rates values: [Double?], generatedAt: String?) {
        guard let summary, let analysis = Fmt.parse(summary.radarAnalysis), let last = Fmt.parse(summary.nowcastUntil) else { return nil }
        // example data are moved to today, a countdown needs times ahead
        var shift: TimeInterval = 0
        if APIClient.isMock, let made = Fmt.parse(generatedAt) { shift = Date().timeIntervalSince(made) }

        var bars: [Double] = []
        var firstEnd: Date?
        for (i, text) in times.enumerated() where values.indices.contains(i) {
            guard bars.count < 24, let date = Fmt.parse(text), date > analysis else { continue }
            if firstEnd == nil { firstEnd = date }
            bars.append(((values[i] ?? 0) * 10).rounded() / 10)
        }
        raining = summary.rainingNow == true
        start = Fmt.parse(summary.rainStart).map { $0.addingTimeInterval(shift) }
        end = Fmt.parse(summary.rainEnd).map { $0.addingTimeInterval(shift) }
        mm = summary.expectedMm
        radar = analysis.addingTimeInterval(shift)
        until = last.addingTimeInterval(shift)
        first = (firstEnd?.addingTimeInterval(-300) ?? analysis).addingTimeInterval(shift)
        rates = bars
    }

    init?(_ nowcast: NowcastResponse) {
        let times = nowcast.radar5min?.time ?? []
        self.init(
            summary: nowcast.summary,
            times: times,
            rates: nowcast.radar5min?.pointMmH?.expanded(times.count) ?? [],
            generatedAt: nowcast.generatedAt
        )
    }

    /// Rain now or within the nowcast: only then there is something to follow.
    var isWet: Bool { raining || start != nil }

    var headline: String {
        if raining { return end.map { "Regen bis etwa \(Fmt.time($0))" } ?? "Es regnet" }
        if let start { return "Regen ab etwa \(Fmt.time(start))" }
        return "Trocken bis \(Fmt.time(until))"
    }

    var icon: String { isWet ? "cloud.rain.fill" : "cloud.sun.fill" }

    /// The time that runs down: until the rain, or until its end.
    var countdown: ClosedRange<Date>? {
        guard let target = raining ? end : start, target > radar else { return nil }
        return radar...target
    }

    /// After 45 minutes the radar image is too old to rely on.
    var staleDate: Date { radar.addingTimeInterval(45 * 60) }
}

/// Runs and changes the activity (both targets; the start needs the open app, see `RainActivityStart`).
enum RainActivityCenter {
    typealias State = RainActivityAttributes.ContentState

    static var isRunning: Bool {
        Activity<RainActivityAttributes>.activities.contains { $0.activityState == .active || $0.activityState == .stale }
    }

    static func update(_ state: State) async {
        let content = ActivityContent(state: state, staleDate: state.staleDate)
        for activity in Activity<RainActivityAttributes>.activities {
            if state.isWet {
                await activity.update(content)
            } else {
                // the rain is over: the last state stays a quarter of an hour
                await activity.end(content, dismissalPolicy: .after(Date().addingTimeInterval(900)))
            }
        }
    }

    /// Asks the server for the nowcast and updates a running activity.
    static func refresh() async {
        guard isRunning,
              let answer: Fetched<NowcastResponse> = try? await APIClient().fetch(.nowcast, timeout: 12),
              !answer.fromCache,
              let state = State(answer.value) else { return }
        await update(state)
    }

    static func stop() async {
        for activity in Activity<RainActivityAttributes>.activities {
            await activity.end(nil, dismissalPolicy: .immediate)
        }
    }
}

/// The button in the activity; it runs in the app's process without opening the app.
struct RainActivityRefreshIntent: LiveActivityIntent {
    static var title: LocalizedStringResource = "Regen neu laden"
    static var isDiscoverable: Bool = false

    func perform() async throws -> some IntentResult {
        await RainActivityCenter.refresh()
        return .result()
    }
}

// MARK: - views

/// Time left as a running clock, right-aligned with a fixed width (a timer text takes all it gets).
struct RainCountdown: View {
    let state: RainActivityAttributes.ContentState
    var width: CGFloat = 64

    var body: some View {
        if let range = state.countdown {
            Text(timerInterval: range, countsDown: true)
                .monospacedDigit()
                .multilineTextAlignment(.trailing)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .frame(width: width, alignment: .trailing)
        }
    }
}

/// The rain rate of the next two hours in 5-minute bars.
struct RainActivityBars: View {
    let state: RainActivityAttributes.ContentState

    var body: some View {
        let top = max(state.rates.max() ?? 0, 1)
        GeometryReader { geo in
            HStack(alignment: .bottom, spacing: 2) {
                ForEach(Array(state.rates.enumerated()), id: \.offset) { _, rate in
                    RoundedRectangle(cornerRadius: 1.5)
                        .fill(rate >= 0.1 ? Palette.rain : Color.white.opacity(0.25))
                        .frame(height: rate >= 0.1 ? max(4, geo.size.height * CGFloat(rate / top)) : 2)
                }
            }
            .frame(width: geo.size.width, height: geo.size.height, alignment: .bottom)
        }
        .accessibilityHidden(true)
    }
}

/// Bars with the clock times below them.
struct RainActivityChart: View {
    let state: RainActivityAttributes.ContentState

    var body: some View {
        VStack(spacing: 2) {
            RainActivityBars(state: state).frame(height: 30)
            HStack {
                Text(Fmt.time(state.first))
                Spacer()
                Text(Fmt.time(state.first.addingTimeInterval(state.until.timeIntervalSince(state.first) / 2)))
                Spacer()
                Text(Fmt.time(state.until))
            }
            .font(.caption2.monospacedDigit())
            .opacity(0.8)
        }
        .accessibilityHidden(true)
    }
}

/// "Radar 17:35" (or that it is old) and the button for new numbers.
struct RainActivityFooter: View {
    let state: RainActivityAttributes.ContentState
    let stale: Bool

    var body: some View {
        HStack(spacing: 8) {
            Text(stale ? "Radar \(Fmt.time(state.radar)), veraltet" : "Radar \(Fmt.time(state.radar)) Uhr")
                .font(.caption.monospacedDigit())
                .foregroundStyle(stale ? Color.orange : Color.white.opacity(0.85))
            Spacer(minLength: 0)
            Button(intent: RainActivityRefreshIntent()) {
                Label("Neu laden", systemImage: "arrow.clockwise")
                    .font(.caption.weight(.semibold))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(Capsule().fill(.white.opacity(0.18)))
            }
            .buttonStyle(.plain)
        }
    }
}

/// Lock screen and StandBy.
struct RainActivityView: View {
    let state: RainActivityAttributes.ContentState
    let place: String
    var stale = false

    private var detail: String {
        guard let mm = state.mm, mm > 0 else { return place }
        return "\(place), zusammen etwa \(Fmt.precip(mm))"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: state.icon).font(.title2).foregroundStyle(Palette.rain)
                VStack(alignment: .leading, spacing: 1) {
                    Text(state.headline).font(.headline)
                    Text(detail).font(.caption).opacity(0.85)
                }
                Spacer(minLength: 0)
                RainCountdown(state: state, width: 82).font(.title2.weight(.semibold))
            }
            .accessibilityElement(children: .combine)
            RainActivityChart(state: state)
            RainActivityFooter(state: state, stale: stale)
        }
        .foregroundStyle(.white)
        .padding(14)
    }
}
