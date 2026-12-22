import AppIntents
import Foundation

/// A page asked for from outside the app's own views (control, shortcut); `RootView` opens it.
@MainActor
final class RouteInbox: ObservableObject {
    static let shared = RouteInbox()

    @Published var url: URL?

    private init() {}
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
