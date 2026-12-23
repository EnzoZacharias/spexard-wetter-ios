import AppIntents
import SwiftUI
import WidgetKit

/// Control for the Control Center, the lock screen and the action button (iOS 18): "Trocken bis 19:35",
/// a tap opens the radar.
@available(iOS 18.0, *)
struct RainControl: ControlWidget {
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: RainControlCenter.kind, provider: RainControlProvider()) { text in
            ControlWidgetButton(action: OpenRadarIntent()) {
                Label(text, systemImage: "cloud.rain")
            }
        }
        .displayName("Regen in 2 Stunden")
        .description("Trocken oder ab wann der Regen kommt. Ein Tipp öffnet das Regenradar.")
    }
}

@available(iOS 18.0, *)
struct RainControlProvider: ControlValueProvider {
    var previewValue: String { "Trocken bis 19:35" }

    func currentValue() async throws -> String {
        guard let answer: Fetched<NowcastResponse> = try? await APIClient().fetch(.nowcast, timeout: 10) else { return "Regenradar" }
        // an old answer would promise dry hours that are over
        if answer.fromCache, Date().timeIntervalSince(answer.date) > 1800 { return "Regenradar" }
        return answer.value.headline
    }
}
