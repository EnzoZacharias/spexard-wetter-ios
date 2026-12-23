import SwiftUI

/// Meteosat over central Europe: the newest image at once, the film of the last three hours only on
/// tap (about 1.4 MB), at night the fog image with its colour key.
struct SatelliteScreen: View {
    @StateObject private var loader = Loader<SatelliteResponse>()
    @State private var productId: String = LaunchArgs.option ?? "geocolour"
    @State private var index = 0
    @State private var playing = false
    @State private var image: CGImage?
    /// Why the picture of the shown time is missing.
    @State private var imageProblem: String?
    /// Newest time when the slider was set (a new image moves it to the end again).
    @State private var setUpFor: String?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                if loader.fromCache { OfflineBanner(date: loader.date, problem: loader.problem) }
                if let data = loader.value {
                    content(data)
                } else if let error = loader.error {
                    StateMessage(kind: .error, text: error) { await loader.reload() }.card()
                } else {
                    StateMessage(kind: .loading, text: "Satellitenbilder werden geladen …").card()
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
            await loader.loadIfNeeded(.satellite, maxAge: 300)
            setUp()
        }
        .onChange(of: loader.date) { _, _ in setUp() }
        .task(id: frameKey) { await showFrame() }
        .task(id: playing) { await animate() }
        .reloadOnReturn { await loader.reloadIfOld(300) }
        .screenBackground()
        .mapSwitchTitle(.satellit)
    }

    // MARK: state

    private func product(_ data: SatelliteResponse) -> SatelliteResponse.Product? {
        data.produkte.first { $0.id == productId } ?? data.produkte.first
    }

    private func time(_ product: SatelliteResponse.Product) -> String? {
        product.zeiten.indices.contains(index) ? product.zeiten[index] : product.zeiten.last
    }

    private var frameKey: String {
        guard let data = loader.value, let shown = product(data), let stamp = time(shown) else { return "" }
        return "\(shown.id)/\(stamp)"
    }

    private func reference(_ data: SatelliteResponse) -> Date {
        (APIClient.isMock ? Fmt.parse(data.generatedAt) : nil) ?? Date()
    }

    private func setUp() {
        guard let data = loader.value, let shown = product(data) else { return }
        let key = "\(shown.id)/\(shown.zeiten.last ?? "")"
        guard key != setUpFor else { return }
        setUpFor = key
        index = max(shown.zeiten.count - 1, 0)
    }

    /// Switch the image and keep the time (or the nearest one).
    private func select(_ id: String, in data: SatelliteResponse) {
        guard id != productId, let new = data.produkte.first(where: { $0.id == id }) else { return }
        let old = product(data).flatMap { time($0) }.flatMap { Fmt.parse($0) }
        playing = false
        productId = id
        image = nil
        imageProblem = nil
        setUpFor = "\(new.id)/\(new.zeiten.last ?? "")"
        index = max(new.zeiten.count - 1, 0)
        if let old {
            let gaps = new.zeiten.map { abs((Fmt.parse($0) ?? .distantPast).timeIntervalSince(old)) }
            if let nearest = gaps.indices.min(by: { gaps[$0] < gaps[$1] }) { index = nearest }
        }
        Haptics.selection()
    }

    private func load(_ data: SatelliteResponse, _ shown: SatelliteResponse.Product, _ stamp: String) async -> CGImage? {
        await MapFrames.shared.image(
            path: data.imagePath(product: shown.id, time: stamp),
            mock: SatelliteResponse.mockName(product: shown.id, time: stamp)
        )
    }

    private func showFrame() async {
        guard let data = loader.value, let shown = product(data), let stamp = time(shown) else { return }
        let loaded = await load(data, shown, stamp)
        guard !Task.isCancelled else { return }
        if let loaded { image = loaded }
        imageProblem = loaded == nil ? await MapFrames.shared.problem(path: data.imagePath(product: shown.id, time: stamp)) : nil
    }

    private func animate() async {
        guard playing else { return }
        while !Task.isCancelled {
            guard let data = loader.value, let shown = product(data), shown.zeiten.count > 1 else {
                playing = false
                return
            }
            let atEnd = index >= shown.zeiten.count - 1
            let next = atEnd ? 0 : index + 1
            let pause: UInt64 = reduceMotion ? 1_200_000_000 : (atEnd ? 1_300_000_000 : 420_000_000)
            // the next image is there before the switch, so the map never flashes empty
            _ = await load(data, shown, shown.zeiten[next])
            try? await Task.sleep(nanoseconds: pause)
            if Task.isCancelled { return }
            index = next
        }
    }

    // MARK: content

    @ViewBuilder
    private func content(_ data: SatelliteResponse) -> some View {
        if let box = data.box, let shown = product(data) {
            if data.produkte.count > 1 {
                Picker("Bild", selection: Binding(get: { shown.id }, set: { select($0, in: data) })) {
                    ForEach(data.produkte) { p in
                        Text(p.id == "nebel" ? "Nebel" : p.shortLabel).tag(p.id)
                    }
                }
                .pickerStyle(.segmented)
            }
            if shown.zeiten.isEmpty {
                noImage(shown, reference: reference(data))
            } else {
                imageCard(data, shown, box)
            }
            if let colors = shown.farben, !colors.isEmpty {
                SatelliteColorKey(colors: colors)
            }
            about(shown)
            SourceProblemsView(data.sourceErrors)
            StandFooter(date: loader.date, fromCache: loader.fromCache, sources: data.quelle ?? "Bild: EUMETSAT, Meteosat")
        } else {
            StateMessage(kind: .empty, text: data.sourceErrors?.first?.message ?? "Gerade gibt es kein Satellitenbild.").card()
        }
    }

    private func imageCard(_ data: SatelliteResponse, _ shown: SatelliteResponse.Product, _ box: RadarResponse.Bounds) -> some View {
        let stamp = time(shown)
        let date = Fmt.parse(stamp)
        let now = reference(data)
        let clock = date.map { clockText($0, now: now) } ?? "–"
        let age = date.map { Fmt.age($0, now: now) } ?? ""
        let home: [MapMark] = [MapMark.home(data.location)].compactMap { $0 }
        return VStack(alignment: .leading, spacing: 10) {
            ImageMapCard(
                bounds: box,
                image: image,
                problem: image == nil ? imageProblem : nil,
                retry: { await showFrame() },
                smooth: true,
                marks: home,
                accessibilityText: "Satellitenbild \(shown.label), Aufnahme \(clock)"
            )
            VStack(alignment: .leading, spacing: 10) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(clock).font(.title2.weight(.semibold).monospacedDigit())
                    Text(age).font(.footnote).opacity(0.85)
                    Spacer(minLength: 0)
                    if imageProblem != nil {
                        Text("Bild fehlt").font(.caption.weight(.semibold)).foregroundStyle(.orange)
                    }
                }
                .accessibilityElement(children: .combine)
                if shown.zeiten.count > 1 {
                    FramePlayer(
                        count: shown.zeiten.count,
                        index: $index,
                        playing: $playing,
                        sliderLabel: "Aufnahmezeit",
                        valueText: "\(clock), \(age)",
                        ticks: ticks(shown)
                    )
                }
                Text(data.quelle ?? "Bild: EUMETSAT, Meteosat").font(.caption2).opacity(0.85)
            }
            .padding(.horizontal, 14)
            .padding(.bottom, 12)
        }
        .cardPlate()
    }

    /// "17:20 Uhr", on another day "Di 23:50 Uhr".
    private func clockText(_ date: Date, now: Date) -> String {
        let clock = Fmt.time(date) + " Uhr"
        return Fmt.calendar.isDate(date, inSameDayAs: now) ? clock : "\(Fmt.weekdayShort(date)) \(clock)"
    }

    /// Full hours under the slider.
    private func ticks(_ shown: SatelliteResponse.Product) -> [FramePlayer.Tick] {
        let dates = shown.zeiten.map { Fmt.parse($0) }
        guard let first = dates.first ?? nil, let last = dates.last ?? nil, dates.count > 1 else { return [] }
        let steps = Double(dates.count - 1)
        var out: [FramePlayer.Tick] = []
        for (i, date) in dates.enumerated() {
            guard let date, Fmt.calendar.component(.minute, from: date) == 0 else { continue }
            out.append(FramePlayer.Tick(at: Double(i) / steps, label: Fmt.time(date)))
        }
        // example data and gaps may have no full hour: the two ends then
        if out.isEmpty {
            out = [FramePlayer.Tick(at: 0, label: Fmt.time(first)), FramePlayer.Tick(at: 1, label: Fmt.time(last))]
        }
        return out
    }

    private func noImage(_ shown: SatelliteResponse.Product, reference: Date) -> some View {
        let from = Fmt.parse(shown.wiederAb).map { "Wieder ab \(Fmt.relativeDateTime($0, reference: reference))." } ?? ""
        return VStack(spacing: 8) {
            Image(systemName: "sun.max").font(.largeTitle).opacity(0.85)
            Text("Für das Nebelbild ist es zu hell").font(.headline)
            Text("Sonnenlicht verfälscht die Farben. \(from)")
                .font(.footnote)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 28)
        .accessibilityElement(children: .combine)
        .card()
    }

    private func about(_ shown: SatelliteResponse.Product) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            CardTitle("Was zeigt das Bild?", systemImage: "info.circle", info: shown.id == "nebel" ? "nebel" : "bewoelkung")
            if let text = shown.beschreibung {
                Text(text).font(.footnote).fixedSize(horizontal: false, vertical: true)
            }
            if let text = shown.hinweis {
                Text(text).font(.footnote).opacity(0.85).fixedSize(horizontal: false, vertical: true)
            }
        }
        .card()
    }
}

/// Colour key of the fog image.
struct SatelliteColorKey: View {
    let colors: [SatelliteResponse.ColorKey]

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            CardTitle("Farben", systemImage: "paintpalette")
            ForEach(colors, id: \.self) { item in
                HStack(spacing: 10) {
                    RoundedRectangle(cornerRadius: 4)
                        .fill(MapProbe.color(item.farbe))
                        .frame(width: 26, height: 16)
                        .overlay(RoundedRectangle(cornerRadius: 4).stroke(.white.opacity(0.35), lineWidth: 0.5))
                    Text(item.text).font(.footnote).fixedSize(horizontal: false, vertical: true)
                }
                .accessibilityElement(children: .combine)
            }
        }
        .card()
    }
}
