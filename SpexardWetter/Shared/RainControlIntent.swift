import AppIntents
import Foundation
import WidgetKit

/// A page asked for from outside the app's own views (control, shortcut); `RootView` opens it.
@MainActor
final class RouteInbox: ObservableObject {
    static let shared = RouteInbox()

    @Published var url: URL?

    private init() {}
}

/// The rain button of the Control Center. The system keeps its text ("Trocken bis 19:35") until it is
/// told to ask again.
enum RainControlCenter {
    static let kind = "SpexardRegenKnopf"

    @MainActor private static var last = Date.distantPast

    /// Asks for a new text, at most every five minutes.
    @MainActor
    static func reload() {
        guard #available(iOS 18.0, *), !APIClient.isMock, Date().timeIntervalSince(last) > 300 else { return }
        last = Date()
        ControlCenter.shared.reloadControls(ofKind: kind)
    }
}

/// Opens the app on the radar tab (control in the Control Center, action button, Shortcuts app).
struct OpenRadarIntent: AppIntent {
    static var title: LocalizedStringResource = "Regenradar öffnen"
    static var description = IntentDescription("Öffnet Spexard Wetter mit dem Regenradar.")
    static var openAppWhenRun: Bool = true

    @MainActor
    func perform() async throws -> some IntentResult {
        RouteInbox.shared.url = URL(string: "spexardwetter://radar")
        return .result()
    }
}
