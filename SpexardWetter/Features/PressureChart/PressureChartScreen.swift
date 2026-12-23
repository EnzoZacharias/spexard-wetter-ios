import SwiftUI

/// Weather chart of Europe: isobars, highs and lows for five days, the sentence for Gütersloh and a short
/// guide how to read it.
struct PressureChartScreen: View {
    @StateObject private var loader = Loader<PressureChartResponse>()
    @State private var index = 0
    @State private var playing = false
    @State private var drawings: [String: PressureDrawing] = [:]
    @State private var shown: PressureDrawing?
    @State private var missing = false
    @State private var setUpRun: String?
    @State private var guideOpen = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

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
                        StateMessage(kind: .loading, text: "Wetterkarte wird geladen …").card()
                    }
                }
                .padding(16)
            }
            .refreshable {
                Haptics.armRefresh()
                playing = false
                await loader.reload()
            }
            .task {
                await loader.loadIfNeeded(.pressureChart, maxAge: 1800)
                setUp()
                if ProcessInfo.processInfo.arguments.contains("-scrollBottom") {
                    guideOpen = true
                    try? await Task.sleep(nanoseconds: 700_000_000)
                    proxy.scrollTo("guide", anchor: .top)
                }
            }
        }
        .onChange(of: loader.date) { _, _ in setUp() }
        .task(id: frameKey) { await showFrame() }
        .task(id: playing) { await animate() }
        .screenBackground()
        .mapSwitchTitle(.wetterkarte)
    }

    // MARK: state

    private func reference(_ data: PressureChartResponse) -> Date {
        (APIClient.isMock ? Fmt.parse(data.generatedAt) : nil) ?? Date()
    }

    private func current(_ data: PressureChartResponse) -> PressureChartResponse.Frame? {
        data.frames.indices.contains(index) ? data.frames[index] : data.frames.last
    }

    private var frameKey: String {
        guard let data = loader.value, let frame = current(data) else { return "" }
        return "\(data.run?.id ?? "")/\(frame.zeit)"
    }

    /// New run: the time closest to now (`-mapFrame N` for the screenshots).
    private func setUp() {
        guard let data = loader.value, setUpRun != data.run?.id else { return }
        setUpRun = data.run?.id
        drawings = [:]
        if let text = LaunchArgs.value("-mapFrame"), let i = Int(text) {
            index = min(max(i, 0), max(data.frames.count - 1, 0))
            return
        }
        index = nowIndex(data)
    }

    private func nowIndex(_ data: PressureChartResponse) -> Int {
        let now = reference(data)
        let gaps = data.frames.map { abs((Fmt.parse($0.time) ?? .distantPast).timeIntervalSince(now)) }
        return gaps.indices.min(by: { gaps[$0] < gaps[$1] }) ?? 0
    }

    private func drawing(_ data: PressureChartResponse, _ frame: PressureChartResponse.Frame) async -> PressureDrawing? {
        let key = "\(data.run?.id ?? "")/\(frame.zeit)"
        if let known = drawings[key] { return known }
        guard let endpoint = data.endpoint(frame),
              let answer: Fetched<PressureChartLines> = try? await APIClient().fetch(endpoint) else { return nil }
        let new = PressureDrawing(answer.value)
        drawings[key] = new
        return new
    }

    private func showFrame() async {
        guard let data = loader.value, let frame = current(data) else { return }
        let next = await drawing(data, frame)
        guard !Task.isCancelled else { return }
        // the previous chart stays until the new one is there
        if let next { shown = next }
        missing = next == nil
    }

    private func animate() async {
        guard playing else { return }
        while !Task.isCancelled {
            guard let data = loader.value, data.frames.count > 1 else {
                playing = false
                return
            }
            let atEnd = index >= data.frames.count - 1
            let next = atEnd ? 0 : index + 1
            _ = await drawing(data, data.frames[next])
            let pause: UInt64 = reduceMotion ? 1_600_000_000 : (atEnd ? 1_800_000_000 : 800_000_000)
            try? await Task.sleep(nanoseconds: pause)
            if Task.isCancelled { return }
            index = next
        }
    }

    // MARK: content

    @ViewBuilder
    private func content(_ data: PressureChartResponse) -> some View {
        if let frame = current(data), data.run != nil {
            if let satz = frame.satz, !satz.isEmpty {
                Text(satz)
                    .font(.title3.weight(.semibold))
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 2)
            }
            chartCard(data, frame)
            PressureFactsCard(frame: frame)
            PressureGuideCard(open: $guideOpen).id("guide")
            SourceProblemsView(data.sourceErrors)
            StandFooter(date: loader.date, fromCache: loader.fromCache, sources: footer(data))
        } else {
            StateMessage(kind: .empty, text: data.sourceErrors?.first?.message ?? "Der Server hat noch keine Wetterkarte berechnet.").card()
        }
    }

    private func chartCard(_ data: PressureChartResponse, _ frame: PressureChartResponse.Frame) -> some View {
        let date = Fmt.parse(frame.time)
        let lead = date.map { leadText($0, now: reference(data)) } ?? ""
        return VStack(alignment: .leading, spacing: 10) {
            PressureChartView(data: data, drawing: shown, spoken: spoken(data, frame))
                .overlay {
                    if missing {
                        Text("Diese Karte fehlt gerade.")
                            .font(.footnote.weight(.semibold))
                            .padding(10)
                            .background(Capsule().fill(.black.opacity(0.6)))
                    }
                }
            VStack(alignment: .leading, spacing: 10) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(date.map { "\(Fmt.weekdayShort($0)) \(Fmt.dayMonth($0)), \(Fmt.hour($0)) Uhr" } ?? "–")
                        .font(.title3.weight(.semibold).monospacedDigit())
                    Text(lead).font(.footnote).opacity(0.85)
                    Spacer(minLength: 0)
                    if index != nowIndex(data) {
                        Button("Jetzt") {
                            playing = false
                            index = nowIndex(data)
                            Haptics.selection()
                        }
                        .font(.footnote.weight(.semibold))
                        .buttonStyle(.bordered)
                        .tint(.white)
                    }
                }
                FramePlayer(
                    count: data.frames.count,
                    index: $index,
                    playing: $playing,
                    sliderLabel: "Zeit der Wetterkarte",
                    valueText: "\(date.map { Fmt.relativeDateTime($0, reference: reference(data)) } ?? "–"). \(frame.satz ?? "")",
                    ticks: ticks(data)
                )
                PressureScale(limits: data.stufen)
            }
            .padding(.horizontal, 14)
            .padding(.bottom, 14)
        }
        .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(.white.opacity(0.14)))
    }

    private func leadText(_ date: Date, now: Date) -> String {
        let hours = Int((date.timeIntervalSince(now) / 3600).rounded())
        if hours == 0 { return "jetzt" }
        return hours > 0 ? "in \(hours) h" : "vor \(-hours) h"
    }

    private func ticks(_ data: PressureChartResponse) -> [FramePlayer.Tick] {
        let steps = Double(max(data.frames.count - 1, 1))
        var out: [FramePlayer.Tick] = []
        var day = ""
        for (i, frame) in data.frames.enumerated() {
            guard let date = Fmt.parse(frame.time) else { continue }
            let name = Fmt.weekdayShort(date)
            let at = Double(i) / steps
            // the first time of each day, not closer than a label is wide
            if name != day, at - (out.last?.at ?? -1) > 0.08 { out.append(FramePlayer.Tick(at: at, label: name)) }
            day = name
        }
        return out
    }

    private func spoken(_ data: PressureChartResponse, _ frame: PressureChartResponse.Frame) -> String {
        let centres = (frame.zentren ?? []).map { centre -> String in
            let name = centre.art == "H" ? "Hoch" : "Tief"
            return "\(name) \(Fmt.value(centre.hpa, 0, "Hektopascal")) \(centre.ort ?? "")"
        }
        let list = centres.isEmpty ? "keine ausgeprägten Hochs und Tiefs" : centres.joined(separator: ", ")
        return "Wetterkarte von Europa und dem Nordatlantik: \(list)."
    }

    private func footer(_ data: PressureChartResponse) -> String {
        var parts: [String] = []
        if let label = data.run?.label { parts.append(label) }
        parts += data.attribution ?? ["NOAA/NCEP Global Forecast System (GFS)"]
        return "Quelle: " + parts.joined(separator: " · ")
    }
}

/// Pressure, wind and height of the 500 hPa surface at the home place for the shown time.
struct PressureFactsCard: View {
    let frame: PressureChartResponse.Frame

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            CardTitle("Über Gütersloh", systemImage: "mappin", info: "wetterkarte")
            HStack(alignment: .top, spacing: 8) {
                Fact(label: "Luftdruck", value: Fmt.value(frame.druck, 0, "hPa"), info: "luftdruck")
                Fact(label: "Wind in 1000 m", value: wind)
                Fact(label: "500-hPa-Fläche", value: frame.hoehe.map { "\(Fmt.number($0 / 100, decimals: 2)) km" } ?? "–")
            }
            if let distance = frame.wind?.linienKm, let speed = frame.wind?.kmh, speed >= 15 {
                Text("Die Linien liegen hier \(Fmt.number(distance, decimals: 0)) km auseinander. Je enger, desto stärker weht der Wind.")
                    .font(.footnote)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .card()
    }

    private var wind: String {
        guard let speed = frame.wind?.kmh, speed >= 15 else { return "kaum Wind" }
        return "\(Fmt.number(speed, decimals: 0)) km/h aus \(frame.wind?.aus ?? "–")"
    }
}

/// How to read the chart, folded until asked for.
struct PressureGuideCard: View {
    @Binding var open: Bool

    private struct Entry: Identifiable {
        let id: String
        let text: String
    }

    private let entries: [Entry] = [
        Entry(id: "H und T", text: "Hoch und Tief mit dem Luftdruck in ihrer Mitte. Um ein Hoch strömt die Luft im Uhrzeigersinn, um ein Tief dagegen."),
        Entry(id: "Linien", text: "Entlang einer Linie ist der Luftdruck gleich, zur nächsten sind es 5 hPa. Die dicke Linie steht für 1015 hPa. Der Wind weht etwa entlang der Linien."),
        Entry(id: "Farben", text: "Sie zeigen, in welcher Höhe der Luftdruck auf 500 hPa gefallen ist. Kalte Luft zieht sich zusammen, dort liegt die Fläche tief (violett und blau). Milde Luft braucht mehr Platz, dort liegt sie hoch (gelb bis orange)."),
        Entry(id: "Pfeil", text: "Der Weg der Luft nach Gütersloh in 24 Stunden, wenn Hochs und Tiefs so liegen blieben."),
    ]

    var body: some View {
        DisclosureGroup(isExpanded: $open) {
            VStack(alignment: .leading, spacing: 10) {
                ForEach(entries) { entry in
                    VStack(alignment: .leading, spacing: 2) {
                        Text(entry.id).font(.footnote.weight(.bold))
                        Text(entry.text).font(.footnote).fixedSize(horizontal: false, vertical: true)
                    }
                    .accessibilityElement(children: .combine)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.top, 10)
        } label: {
            Label("So liest du die Karte", systemImage: "book").font(.subheadline.weight(.semibold))
        }
        .tint(.white)
        .card()
    }
}

/// Large-scale page: the way to the weather chart.
struct PressureChartLinkRow: View {
    var body: some View {
        NavigationLink(value: MoreDestination.wetterkarte) {
            HStack(spacing: 12) {
                Image(systemName: MoreDestination.wetterkarte.systemImage).font(.title3)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Wetterkarte Europa").font(.subheadline.weight(.semibold))
                    Text("Hochs, Tiefs und Isobaren für fünf Tage").font(.footnote)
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
