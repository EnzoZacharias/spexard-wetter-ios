import CoreSpotlight
import SwiftUI

/// Ways into the app besides its own views: the control and shortcuts (`RouteInbox`) and the search
/// of the iPhone (pages open their tab, glossary entries a sheet).
struct OutsideRoutes: ViewModifier {
    let open: (URL) -> Void
    @State private var term: GlossaryEntry?

    func body(content: Content) -> some View {
        content
            .onReceive(RouteInbox.shared.$url) { url in
                guard let url else { return }
                open(url)
                Task { RouteInbox.shared.url = nil }
            }
            .onContinueUserActivity(CSSearchableItemActionType) { activity in
                guard let id = activity.userInfo?[CSSearchableItemActivityIdentifier] as? String else { return }
                if let found = SpotlightIndex.term(id) {
                    term = Glossary.shared.entry(found)
                } else if let url = URL(string: id) {
                    open(url)
                }
            }
            .sheet(item: $term) { entry in
                NavigationStack {
                    LexikonEntryScreen(entry: entry)
                        .toolbar {
                            ToolbarItem(placement: .confirmationAction) {
                                Button("Fertig") { term = nil }
                            }
                        }
                }
            }
    }
}
