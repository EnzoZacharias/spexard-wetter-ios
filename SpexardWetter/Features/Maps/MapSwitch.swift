import SwiftUI

/// All maps of the app, reachable from each other: the radar tab and the map screens of "Mehr".
enum MapKind: String, CaseIterable, Identifiable {
    case radar, regenmenge, satellit, messkarte, karten, wetterkarte, zugweg

    var id: String { rawValue }

    var title: String {
        switch self {
        case .radar: return "Regenradar"
        case .regenmenge: return "Regenmenge"
        case .satellit: return "Satellit"
        case .messkarte: return "Messwertkarte"
        case .karten: return "Modellkarten"
        case .wetterkarte: return "Wetterkarte Europa"
        case .zugweg: return "Zugweg der Luft"
        }
    }

    var systemImage: String {
        switch self {
        case .radar: return "map"
        case .regenmenge: return MoreDestination.regenmenge.systemImage
        case .satellit: return MoreDestination.satellit.systemImage
        case .messkarte: return MoreDestination.messkarte.systemImage
        case .karten: return MoreDestination.karten.systemImage
        case .wetterkarte: return MoreDestination.wetterkarte.systemImage
        case .zugweg: return MoreDestination.zugweg.systemImage
        }
    }

    var route: AppRoute {
        switch self {
        case .radar: return .tab(.radar)
        case .regenmenge: return .more(.regenmenge)
        case .satellit: return .more(.satellit)
        case .messkarte: return .more(.messkarte)
        case .karten: return .more(.karten)
        case .wetterkarte: return .more(.wetterkarte)
        case .zugweg: return .more(.zugweg)
        }
    }
}

/// The list of the maps for a menu; the shown one has a check mark.
struct MapSwitchItems: View {
    let current: MapKind
    let open: (AppRoute) -> Void

    var body: some View {
        ForEach(MapKind.allCases) { kind in
            Button {
                if kind != current { open(kind.route) }
            } label: {
                Label(kind.title, systemImage: kind == current ? "checkmark" : kind.systemImage)
            }
        }
    }
}

/// Tapping the title of a map screen offers the other maps.
private struct MapSwitchTitle: ViewModifier {
    let current: MapKind
    @Environment(\.openRoute) private var openRoute

    func body(content: Content) -> some View {
        content
            .navigationTitle(current.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbarTitleMenu {
                MapSwitchItems(current: current) { openRoute($0) }
            }
    }
}

extension View {
    /// Title of a map screen with the menu of all maps.
    func mapSwitchTitle(_ current: MapKind) -> some View { modifier(MapSwitchTitle(current: current)) }
}
