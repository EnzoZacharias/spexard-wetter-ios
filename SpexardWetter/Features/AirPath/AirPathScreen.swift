import SwiftUI

/// Where the air is now that arrives in the next 48 hours: a map with one dot per hour, a slider for
/// the hour of arrival and one sentence as the answer. Below: what is there, how sure that is, where the
/// air comes from and whether warmer or colder air follows.
struct AirPathScreen: View {
    @StateObject private var loader = Loader<AirPathResponse>()
    @State private var heightId = LaunchArgs.option ?? AirPathWords.firstHeight
    /// Arrival of the chosen hour, so that it stays when the height changes.
    @State private var arrival: String?
    @State private var playing = false

    /// The server does not know the page yet (an older version runs there).
    private var isMissing: Bool {
        if APIClient.isMock, LaunchArgs.option == "fehlt" { return true }
        return loader.value == nil && loader.error == APIError.http(404, nil).errorDescription
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                if loader.fromCache { OfflineBanner(date: loader.date, problem: loader.problem) }
                if isMissing {
                    waiting("Den Zugweg kann dein Wetterserver noch nicht", "Er braucht dafür ein Update. Danach erscheint hier die Karte mit dem Weg der Luft.", [])
                } else if let data = loader.value {
                    content(data)
                } else if let error = loader.error {
                    StateMessage(kind: .error, text: error) { await loader.reload() }.card()
                } else {
                    StateMessage(kind: .loading).card()
                }
                if !isMissing { StandFooter(date: loader.date, fromCache: loader.fromCache, sources: "Wind: NOAA GFS, eigene Rechnung · Messwerte: Deutscher Wetterdienst") }
            }
            .padding(16)
        }
        .screenshotAtBottom()
        .refreshable {
            Haptics.armRefresh()
            await loader.load(.airPath)
        }
        .task { await loader.loadIfNeeded(.airPath, maxAge: 600) }
        .reloadOnReturn { await loader.loadIfNeeded(.airPath, maxAge: 600) }
        .onDisappear { playing = false }
        .screenBackground()
        .mapSwitchTitle(.zugweg)
    }

    @ViewBuilder
    private func content(_ data: AirPathResponse) -> some View {
        let height = data.hoehen.first { $0.id == heightId } ?? data.hoehen.first
        let points = height?.coming(at: data.reference) ?? []
        if let height, !points.isEmpty {
            let stored = loader.fromCache
            let told = stored ? data.told : nil
            let masses = AirPathWords.masses(data.luftmasse, stored: stored, reference: data.reference)
            let index = points.firstIndex { $0.zeit == arrival } ?? AirPathWords.firstIndex(points, reference: data.reference)
            Text(Fmt.keepUnits(AirPathWords.sentence(points[index], told: told, reference: data.reference) ?? "Diese Luft kommt von außerhalb der Karte."))
                .font(.title3.weight(.semibold))
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, minHeight: 50, alignment: .topLeading)
                .padding(.horizontal, 2)
            Picker("Höhe der Luft", selection: $heightId) {
                ForEach(data.hoehen) { Text($0.label).tag($0.id) }
            }
            .pickerStyle(.segmented)
            AirPathMapCard(data: data, height: height, points: points, index: index, told: told, playing: $playing) { arrival = points[$0].zeit }
            AirThereCard(data: data, height: height, point: points[index], stored: stored)
            AirRainCard(data: data, height: height, stored: stored)
            if !masses.isEmpty { AirMassCard(masses: masses, stored: stored, reference: data.reference) }
            if let warmth = data.temperatur { AirWarmthCard(warmth: warmth, reference: data.reference, stored: stored) }
            SourceProblemsView(data.sourceErrors)
            Text(run(data)).font(.caption).opacity(0.75).fixedSize(horizontal: false, vertical: true).padding(.horizontal, 2)
        } else if data.hoehen.isEmpty, data.run != nil {
            waiting("Der letzte Zugweg ist abgelaufen", "Er reicht nicht mehr bis jetzt, und ein neuer fehlt noch. Der Server rechnet ihn viermal am Tag.", data.sourceErrors ?? [])
        } else if data.hoehen.isEmpty {
            waiting("Noch kein Zugweg berechnet", "Der Server rechnet ihn viermal am Tag, nach einem Neustart dauert es etwa zehn Minuten.", (data.sourceErrors ?? []).filter { $0.message != "Noch kein Zugweg berechnet" })
        } else {
            waiting("Dieser Zugweg ist abgelaufen", "Alle Stunden der gespeicherten Antwort sind vorbei. Ohne neue Daten vom Server gibt es hier nichts zu zeigen.", [])
        }
    }

    private func run(_ data: AirPathResponse) -> String {
        "Rückwärts gerechnet mit dem Wind des amerikanischen Modells \(AirPathWords.run(data.run?.label)), viermal am Tag neu."
    }

    /// The air path is not there: why, and what helps instead.
    private func waiting(_ title: String, _ text: String, _ problems: [SourceProblem]) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Label(title, systemImage: "wind").font(.headline)
            Text(text).font(.subheadline).fixedSize(horizontal: false, vertical: true)
            Text("Bis dahin helfen diese Seiten:").font(.footnote).opacity(0.8)
            HStack(spacing: 10) {
                AirPathLink(title: "Regenradar", systemImage: "map", route: .tab(.radar))
                AirPathLink(title: "Großwetterlage", systemImage: MoreDestination.grosswetterlage.systemImage, route: .more(.grosswetterlage))
            }
            if !problems.isEmpty { SourceProblemsView(problems) }
        }
        .card()
    }
}

/// Capsule that opens another page.
struct AirPathLink: View {
    let title: String
    let systemImage: String
    let route: AppRoute
    @Environment(\.openRoute) private var openRoute

    var body: some View {
        Button {
            openRoute(route)
        } label: {
            Label(title, systemImage: systemImage)
                .font(.footnote.weight(.semibold))
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .padding(.horizontal, 12)
                .frame(minHeight: 36)
                .background(Capsule().fill(.white.opacity(0.18)))
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
    }
}

/// The map with the time control and the legend.
struct AirPathMapCard: View {
    let data: AirPathResponse
    let height: AirPathResponse.Height
    let points: [AirPathResponse.Point]
    let index: Int
    /// Time of a stored answer, nil with a connection.
    let told: Date?
    @Binding var playing: Bool
    let choose: (Int) -> Void

    private var sentence: String? { AirPathWords.sentence(points[index], told: told, reference: data.reference) }

    private var home: AirPathShape.Spot? {
        guard let lat = data.location?.lat, let lon = data.location?.lon else { return nil }
        return AirPathShape.Spot(lat: lat, lon: lon)
    }

    private var dots: [AirDot] {
        points.enumerated().compactMap { i, point in
            guard let lat = point.lat, let lon = point.lon, let arrival = point.arrival else { return nil }
            let rank = AirPathWords.rank(arrival)
            return AirDot(
                index: i,
                spot: AirPathShape.Spot(lat: lat, lon: lon),
                wet: point.isWet,
                label: rank == nil ? nil : AirPathWords.hour(arrival, reference: data.reference),
                rank: rank ?? 3
            )
        }
    }

    private var choice: AirChoice? {
        let point = points[index]
        guard let lat = point.lat, let lon = point.lon, let arrival = point.arrival else { return nil }
        return AirChoice(
            index: index,
            spot: AirPathShape.Spot(lat: lat, lon: lon),
            way: AirPathShape.way(point),
            uncertainKm: point.unsicherKm ?? 0,
            label: AirPathWords.hour(arrival, reference: data.reference)
        )
    }

    private var others: [[AirPathShape.Spot]] {
        data.hoehen.filter { $0.id != height.id }.flatMap { AirPathShape.lines($0.coming(at: data.reference), home: home) }
    }

    private var ticks: [FramePlayer.Tick] {
        let last = Double(max(points.count - 1, 1))
        return points.enumerated().compactMap { i, point in
            guard let at = point.arrival, let rank = AirPathWords.rank(at), rank < 2 else { return nil }
            return FramePlayer.Tick(at: Double(i) / last, label: rank == 0 ? Fmt.weekdayShort(at) : "12")
        }
    }

    var body: some View {
        let arrival = points[index].arrival
        VStack(alignment: .leading, spacing: 10) {
            GeometryReader { geo in
                AirPathMapView(
                    size: geo.size,
                    bounds: data.map.bounds,
                    opening: AirPathShape.opening(data.hoehen.first { $0.id == AirPathWords.firstHeight }?.coming(at: data.reference) ?? points, home: home, reference: data.reference) ?? data.map.bounds,
                    home: MapMark.home(data.location),
                    path: AirPathShape.lines(points, home: home),
                    others: others,
                    dots: dots,
                    choice: choice,
                    accessibilityText: "Karte in \(height.label) Höhe. \(sentence ?? "")",
                    onSelect: { i in
                        playing = false
                        choose(i)
                        Haptics.selection()
                    }
                )
            }
            .frame(height: 360)
            .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
            VStack(alignment: .leading, spacing: 10) {
                HStack(alignment: .firstTextBaseline) {
                    Text("Ankunft \(arrival.map { AirPathWords.hour($0, reference: data.reference) } ?? "–")")
                        .font(.headline.monospacedDigit())
                    Spacer(minLength: 8)
                    Text(arrival.map { AirPathWords.ahead($0, reference: data.reference) } ?? "").font(.footnote.monospacedDigit()).opacity(0.85)
                }
                .accessibilityElement(children: .combine)
                FramePlayer(
                    count: points.count,
                    index: Binding(get: { index }, set: { choose($0) }),
                    playing: $playing,
                    sliderLabel: "Stunde der Ankunft",
                    valueText: sentence ?? "von außerhalb der Karte",
                    ticks: ticks
                )
                legend
            }
            .padding(.horizontal, 14)
            .padding(.bottom, 14)
        }
        .cardPlate()
        .task(id: playing) { await play() }
    }

    /// Two hours a second; at the end the film stops, and a new start begins with the next hour.
    private func play() async {
        guard playing else { return }
        var at = index
        if at >= points.count - 1 {
            at = 0
            choose(at)
        }
        while !Task.isCancelled, at < points.count - 1 {
            try? await Task.sleep(nanoseconds: 450_000_000)
            if Task.isCancelled { return }
            at += 1
            choose(at)
        }
        playing = false
    }

    private var legend: some View {
        VStack(alignment: .leading, spacing: 5) {
            row(told == nil ? "Hier ist die Luft jetzt, die zur Stunde am Punkt ankommt" : "Hier war beim Abruf die Luft, die zur Stunde am Punkt ankommt") {
                ZStack {
                    Capsule().fill(Color(uiColor: AirPathMapView.line)).frame(width: 24, height: 3)
                    Circle().fill(Color(uiColor: AirPathMapView.line)).frame(width: 9, height: 9)
                }
            }
            row("Weg der gewählten Stunde, Kreis: so genau ist der Ort") {
                HStack(spacing: 4) {
                    ForEach(0..<4, id: \.self) { _ in Circle().fill(.white).frame(width: 3, height: 3) }
                }
            }
            if points.contains(where: \.isWet) {
                row(told == nil ? "Dort fällt gerade Niederschlag" : "Dort fiel beim Abruf Niederschlag") {
                    Circle().fill(Color(uiColor: AirPathMapView.rain)).frame(width: 11, height: 11)
                }
            }
            row("Der Weg in \(data.hoehen.filter { $0.id != height.id }.map(\.label).joined(separator: " und ")) Höhe") {
                Capsule().fill(.white.opacity(0.45)).frame(width: 24, height: 1.5)
            }
            if let use = height.wofuer {
                Text("In \(height.label) Höhe: \(use).").font(.caption).opacity(0.85).padding(.top, 2)
            }
        }
    }

    private func row(_ text: String, @ViewBuilder symbol: () -> some View) -> some View {
        HStack(spacing: 8) {
            symbol().frame(width: 26).accessibilityHidden(true)
            Text(text).font(.caption).opacity(0.9).fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .combine)
    }
}
