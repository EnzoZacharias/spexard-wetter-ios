import SwiftUI

enum AppTab: String, Hashable, CaseIterable {
    case wetter, radar, bericht, mehr
}

/// Launch arguments for the CI screenshots: `-mock`, `-tab radar`, `-screen messwerte`, `-scrollDays`.
enum LaunchArgs {
    static func value(_ name: String) -> String? {
        let args = ProcessInfo.processInfo.arguments
        guard let i = args.firstIndex(of: name), args.indices.contains(i + 1) else { return nil }
        return args[i + 1]
    }

    static var tab: AppTab? { value("-tab").flatMap(AppTab.init(rawValue:)) }
    static var screen: String? { value("-screen") }
    static var option: String? { value("-option") }
}

struct RootView: View {
    @State private var tab: AppTab = LaunchArgs.tab ?? (LaunchArgs.screen != nil ? .mehr : .wetter)
    @State private var home = HomeModel()
    @ObservedObject private var places = PlaceStore.shared
    @State private var morePath: [MoreDestination] = LaunchArgs.screen.flatMap(MoreDestination.init(rawValue:)).map { [$0] } ?? []
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        TabView(selection: $tab) {
            // another place of the favourites: the lean view; home: the full start screen
            Group {
                if let place = places.selected {
                    // own screen per spot: no forecast of the previous place while the new one loads or fails
                    // ("Mein Standort" keeps its id when it moves, so the coordinates count too)
                    PlaceLiteScreen(place: place, homeLabel: home.locationLabel)
                        .id("\(place.id)/\(place.query)")
                } else {
                    HomeView(model: home, openTab: { tab = $0 })
                }
            }
            .tabItem { Label("Wetter", systemImage: "cloud.sun.fill") }
            .tag(AppTab.wetter)
            RadarScreen()
                .tabItem { Label("Radar", systemImage: "map") }
                .tag(AppTab.radar)
            ReportScreen()
                .tabItem { Label("Bericht", systemImage: "newspaper") }
                .tag(AppTab.bericht)
            MoreScreen(home: home, path: $morePath)
                .tabItem { Label("Mehr", systemImage: "square.grid.2x2") }
                .tag(AppTab.mehr)
        }
        .tint(.white)
        .environment(\.isNight, home.isNight)
        .environment(\.openRoute, OpenRouteAction { route in
            switch route {
            case .tab(let target):
                tab = target
            case .more(let destination):
                morePath = [destination]
                tab = .mehr
            }
        })
        .environment(\.locale, Fmt.locale)
        .environment(\.timeZone, Fmt.zone)
        .environment(\.calendar, Fmt.calendar)
        .preferredColorScheme(.dark)
        .onChange(of: tab) { _, _ in Haptics.selection() }
        // glossary texts (once) and the notes on conspicuous values for every screen
        .task {
            Task.detached(priority: .background) { ResponseCache.removeOld() }
            await Glossary.shared.refresh()
            await GlossaryNotes.shared.refresh()
            await SeasonStore.shared.refresh()
            await SpotlightIndex.update()
        }
        .onChange(of: scenePhase) { _, phase in
            guard phase == .active else { return }
            Task { await GlossaryNotes.shared.refresh() }
            Task { await SeasonStore.shared.refresh() }
            Task { await RainActivityCenter.refresh() }
            RainControlCenter.reload()
        }
        // an open app: the notes move on with the start page (both ask only when their answer is old)
        .onChange(of: home.lastUpdate) { _, _ in
            Task { await GlossaryNotes.shared.refresh() }
            Task { await SeasonStore.shared.refresh() }
        }
        .onOpenURL { open($0) }
        .modifier(OutsideRoutes(open: { open($0) }))
    }

    private func open(_ url: URL) {
        guard let route = AppRoute(url: url) else { return }
        switch route {
        case .tab(let target):
            tab = target
        case .more(let destination):
            morePath = [destination]
            tab = .mehr
        }
    }
}
