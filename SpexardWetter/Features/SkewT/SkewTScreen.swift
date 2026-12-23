import SwiftUI

/// The ascent of the radiosonde for weather enthusiasts: Skew-T diagram and hodograph.
struct SkewTScreen: View {
    @StateObject private var loader = Loader<SoundingResponse>()

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    if loader.fromCache { OfflineBanner(date: loader.date, problem: loader.problem) }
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
        .reloadOnReturn { await loader.reloadIfOld(1800) }
        .screenBackground()
        .navigationTitle("Skew-T & Hodograph")
        .navigationBarTitleDisplayMode(.inline)
    }

    @ViewBuilder
    private func content(_ data: SoundingResponse) -> some View {
        if data.points.count > 1 {
            SoundingHeader(data: data)
            SkewTCard(data: data)
            HodographCard(data: data).id("hodograph")
            StandFooter(date: loader.date, fromCache: loader.fromCache, sources: "Quellen: DWD (TEMP), University of Wyoming")
        } else {
            StateMessage(kind: .empty, text: data.sourceErrors?.first?.message ?? "Gerade gibt es keine Messwerte der Sonde.").card()
        }
    }
}

/// "Radiosonde Essen" with the time of the ascent, on the pages profile and Skew-T.
struct SoundingHeader: View {
    let data: SoundingResponse

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Radiosonde \(data.station?.name ?? "")").font(.headline)
            Text(launch).font(.footnote).opacity(0.9)
        }
        .accessibilityElement(children: .combine)
        .card()
    }

    /// "Aufstieg heute 11:44 Uhr, 116 km entfernt"
    private var launch: String {
        var parts: [String] = []
        if let time = Fmt.parse(data.launchUtc.map(SoundingContent.utcToISO) ?? nil) {
            parts.append("Aufstieg \(Fmt.relativeDateTime(time, reference: Date()))")
        }
        if let km = data.station?.entfernungKm { parts.append("\(Fmt.value(km, 0, "km")) entfernt") }
        return parts.joined(separator: ", ")
    }
}
