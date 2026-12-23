import ActivityKit
import AppIntents
import SwiftUI

/// Starting needs the open app or an intent (rule of iOS), so it lives in the app target only.
enum RainActivityStart {
    /// nil = started, else why not.
    static func start(_ state: RainActivityCenter.State) async -> String? {
        guard ActivityAuthorizationInfo().areActivitiesEnabled else {
            return "Live-Aktivitäten sind für diese App ausgeschaltet (Einstellungen → Apps → Spexard Wetter)."
        }
        await RainActivityCenter.stop()
        do {
            _ = try Activity.request(
                attributes: RainActivityAttributes(place: "Spexard"),
                content: ActivityContent(state: state, staleDate: state.staleDate),
                pushType: nil
            )
            return nil
        } catch {
            return "Das iPhone hat die Live-Aktivität nicht gestartet: \(error.localizedDescription)"
        }
    }
}

/// Action for the Shortcuts app, for example in an automation at 7 o'clock.
struct RainWatchIntent: LiveActivityIntent {
    static var title: LocalizedStringResource = "Regen im Blick behalten"
    static var description = IntentDescription("Startet die Live-Aktivität mit dem Countdown zum Regen, wenn das Radar in den nächsten zwei Stunden Regen sieht.")

    func perform() async throws -> some IntentResult & ReturnsValue<String> & ProvidesDialog {
        let text = await Self.run()
        return .result(value: text, dialog: "\(text)")
    }

    private static func run() async -> String {
        guard let answer: Fetched<NowcastResponse> = try? await APIClient().fetch(.nowcast, timeout: 12), !answer.fromCache,
              let state = RainActivityCenter.State(answer.value) else {
            return "Das Radar ist gerade nicht abrufbar."
        }
        guard state.isWet else { return "\(state.headline), kein Regen in Sicht." }
        if let problem = await RainActivityStart.start(state) { return "\(state.headline). \(problem)" }
        return "\(state.headline). Der Countdown läuft."
    }
}

/// Rain card of the start screen: follow the rain, only while there is some in sight.
struct RainActivityButton: View {
    let state: RainActivityCenter.State?
    @State private var running = RainActivityCenter.isRunning
    @State private var problem: String?

    var body: some View {
        if let state, state.isWet {
            VStack(alignment: .leading, spacing: 6) {
                Button {
                    Task { await toggle(state) }
                } label: {
                    Label(running ? "Countdown beenden" : "Regen im Blick behalten", systemImage: running ? "xmark.circle" : "timer")
                        .font(.footnote.weight(.semibold))
                        .frame(maxWidth: .infinity, minHeight: 30)
                }
                .buttonStyle(.bordered)
                .tint(.white)
                .accessibilityHint(running ? "" : "Zeigt einen Countdown auf dem Sperrbildschirm und in der Dynamic Island")
                if let problem {
                    Text(problem).font(.caption).foregroundStyle(.orange).fixedSize(horizontal: false, vertical: true)
                }
            }
            .task {
                running = RainActivityCenter.isRunning
                // screenshots: `-rainActivity` starts it at once
                if !running, ProcessInfo.processInfo.arguments.contains("-rainActivity") { await toggle(state) }
            }
        }
    }

    private func toggle(_ state: RainActivityCenter.State) async {
        Haptics.selection()
        if running {
            await RainActivityCenter.stop()
        } else {
            problem = await RainActivityStart.start(state)
        }
        running = RainActivityCenter.isRunning
    }
}

/// "Radar am Standort": what the live activity does and how it looks.
struct RainActivityCard: View {
    let state: RainActivityCenter.State?

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            CardTitle("Regen im Blick", systemImage: "timer")
            Text("Ein Countdown bis zum Regen auf dem Sperrbildschirm und in der Dynamic Island. Er rechnet mit dem Radarbild, das unten steht. „Neu laden“ holt ein neues, von allein kommt keins.")
                .font(.footnote)
                .fixedSize(horizontal: false, vertical: true)
            if let state, state.isWet {
                RainActivityView(state: state, place: "Spexard")
                    .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(Color(red: 0.05, green: 0.12, blue: 0.26)))
                RainActivityButton(state: state)
            } else {
                Text("Gerade ist kein Regen in Sicht. Sobald das Radar welchen sieht, steht hier der Knopf zum Starten.")
                    .font(.footnote.weight(.semibold))
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .card()
    }
}
