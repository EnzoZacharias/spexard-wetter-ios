import SwiftUI

/// The ascent of the radiosonde for weather enthusiasts: Skew-T diagram and hodograph.
struct SkewTScreen: View {
    @StateObject private var loader = Loader<SoundingResponse>()

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    if loader.fromCache { OfflineBanner(date: loader.date) }
                    if let data = loader.value {
                        content(data)
                    } else if let error = loader.error {
                        StateMessage(kind: .error, text: error) { await loader.reload() }.card()
                    } else {
                        StateMessage(kind: .loading, text: "Der Aufstieg wird geladen …").card()
                    }
                }
                .padding(16)
            }
            .refreshable {
                Haptics.armRefresh()
                await loader.reload()
            }
            .task {
                await loader.loadIfNeeded(.sounding, maxAge: 1800)
                if ProcessInfo.processInfo.arguments.contains("-scrollBottom") {
                    try? await Task.sleep(nanoseconds: 700_000_000)
                    proxy.scrollTo("hodograph", anchor: .top)
                }
            }
        }
        .screenBackground()
        .navigationTitle("Skew-T & Hodograph")
        .navigationBarTitleDisplayMode(.inline)
    }

    @ViewBuilder
    private func content(_ data: SoundingResponse) -> some View {
        if data.points.count > 1 {
            VStack(alignment: .leading, spacing: 4) {
                Text("Radiosonde \(data.station?.name ?? "")").font(.headline)
                Text(launch(data)).font(.footnote).opacity(0.9)
            }
            .card()
            SkewTCard(data: data)
            HodographCard(data: data).id("hodograph")
            StandFooter(date: loader.date, fromCache: loader.fromCache, sources: "Quellen: DWD (TEMP), University of Wyoming")
        } else {
            StateMessage(kind: .empty, text: data.sourceErrors?.first?.message ?? "Gerade gibt es keine Messwerte der Sonde.").card()
        }
    }

    /// "Aufstieg heute 11:44 Uhr, 116 km entfernt"
    private func launch(_ data: SoundingResponse) -> String {
        var parts: [String] = []
        if let time = Fmt.parse(data.launchUtc.map(SoundingContent.utcToISO) ?? nil) {
            parts.append("Aufstieg \(Fmt.relativeDateTime(time, reference: Date()))")
        }
        if let km = data.station?.entfernungKm { parts.append("\(Fmt.value(km, 0, "km")) entfernt") }
        return parts.joined(separator: ", ")
    }
}

/// Profile page: the way to the diagrams.
struct SkewTLinkRow: View {
    var body: some View {
        NavigationLink(value: MoreDestination.skewt) {
            HStack(spacing: 12) {
                Image(systemName: MoreDestination.skewt.systemImage).font(.title3)
                VStack(alignment: .leading, spacing: 2) {
                    Text(MoreDestination.skewt.title).font(.subheadline.weight(.semibold))
                    Text(MoreDestination.skewt.subtitle).font(.footnote)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).opacity(0.6)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .card()
    }
}
