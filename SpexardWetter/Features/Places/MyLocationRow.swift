import SwiftUI

/// Place list: the weather where the iPhone is right now.
struct MyLocationRow: View {
    let done: () -> Void
    @ObservedObject private var store = PlaceStore.shared
    @State private var asking = false
    @State private var problem: String?

    var body: some View {
        Button {
            Task { await ask() }
        } label: {
            HStack(spacing: 12) {
                Image(systemName: "location.fill").frame(width: 22).foregroundStyle(Color.accentColor)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Mein Standort").font(.body.weight(.semibold))
                    Text(problem ?? "Fragt einmal, nur ungefähr, und speichert nichts")
                        .font(.caption)
                        .foregroundStyle(problem == nil ? Color.secondary : Color.orange)
                }
                Spacer(minLength: 0)
                if asking {
                    ProgressView()
                } else if store.selected?.id == Place.hereId {
                    Image(systemName: "checkmark").font(.body.weight(.semibold)).foregroundStyle(Color.accentColor)
                }
            }
            .contentShape(Rectangle())
        }
        .disabled(asking)
        .accessibilityElement(children: .combine)
        .task {
            // screenshots: `-myLocation` asks at once (permission and place set by simctl)
            if ProcessInfo.processInfo.arguments.contains("-myLocation"), store.selected == nil { await ask() }
        }
    }

    private func ask() async {
        asking = true
        problem = nil
        let answer = await LocationOnce.shared.ask()
        asking = false
        switch answer {
        case .place(let place):
            store.showHere(place)
            done()
        case .denied:
            problem = "Der Zugriff ist ausgeschaltet: Einstellungen → Apps → Spexard Wetter → Standort"
        case .failed:
            problem = "Der Standort ließ sich gerade nicht bestimmen."
        }
    }
}
