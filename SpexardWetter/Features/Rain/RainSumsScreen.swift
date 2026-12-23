import MapKit
import SwiftUI

/// How much rain has really fallen over 1 hour, 24 hours, 7 and 30 days: the sentence of the server,
/// the map of NRW with the sum at home, the sums at a tapped place, usual amounts and the rain gauge.
struct RainSumsScreen: View {
    @StateObject private var loader = Loader<RainSumsResponse>()
    @StateObject private var place = Loader<RainAtPlaceResponse>()
    @State private var periodId: String = LaunchArgs.option ?? "7d"
    @State private var image: CGImage?
    /// Why the picture of the shown period is missing.
    @State private var imageProblem: String?
    @State private var probe: CLLocationCoordinate2D?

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
                        StateMessage(kind: .loading, text: "Regenmengen werden geladen …").card()
                    }
                }
                .padding(16)
            }
            .refreshable {
                Haptics.armRefresh()
                await loader.reload()
                await showImage()
            }
            .task {
                await loader.loadIfNeeded(.rainSums, maxAge: 600)
                if let point = MapMark.launchPoint { probe = point }
                if ProcessInfo.processInfo.arguments.contains("-scrollBottom") {
                    try? await Task.sleep(nanoseconds: 900_000_000)
                    proxy.scrollTo("numbers", anchor: .top)
                }
            }
        }
        .task(id: imageKey) { await showImage() }
        .task(id: probeKey) {
            guard let probe else { return }
            await place.load(.rainSums(latitude: probe.latitude, longitude: probe.longitude))
        }
        .reloadOnReturn { await loader.reloadIfOld(600) }
        .screenBackground()
        .mapSwitchTitle(.regenmenge)
    }

    // MARK: state

    private func currentPeriod(_ data: RainSumsResponse) -> RainSumsResponse.Period? {
        data.zeitraeume.first { $0.id == periodId } ?? data.zeitraeume.first
    }

    private var imageKey: String {
        guard let data = loader.value, let period = currentPeriod(data) else { return "" }
        return "\(data.stand?.id ?? "")/\(period.id)"
    }

    private var probeKey: String {
        guard let probe else { return "" }
        return String(format: "%.2f/%.2f", probe.latitude, probe.longitude)
    }

    private func showImage() async {
        guard let data = loader.value, let period = currentPeriod(data), let path = data.imagePath(period) else { return }
        let loaded = await MapFrames.shared.image(path: path, mock: "mock_regenmenge_\(period.id)")
        guard !Task.isCancelled else { return }
        image = loaded
        imageProblem = loaded == nil ? await MapFrames.shared.problem(path: path) : nil
    }

    // MARK: content

    @ViewBuilder
    private func content(_ data: RainSumsResponse) -> some View {
        if let map = data.map, let period = currentPeriod(data), data.stand != nil {
            let name = RadarScreen.shortPlace(data.location?.label)
            Picker("Zeitraum", selection: $periodId) {
                ForEach(data.zeitraeume) { p in
                    Text(p.kurz ?? p.label).tag(p.id)
                }
            }
            .pickerStyle(.segmented)
            if let satz = period.satz, !satz.isEmpty {
                Text(Fmt.keepUnits(satz))
                    .font(.title3.weight(.semibold))
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 2)
            }
            RainSumsMapCard(
                data: data,
                map: map,
                period: period,
                place: name,
                image: image,
                problem: imageProblem,
                retry: { await showImage() },
                probe: $probe,
                answer: place
            )
            RainSumsTable(periods: data.zeitraeume, current: period.id, place: name)
                .id("numbers")
            if let gauge = data.regenmesser, let text = RainSumWords.gauge(gauge, place: name) {
                RainGaugeCard(gauge: gauge, text: text)
            }
            PageLinkRow(.boden, title: "Was macht der Regen mit dem Boden?", text: "Wasser im Boden und die Pegel von Dalke, Ölbach, Ems und Lutter")
            SourceProblemsView(data.sourceErrors)
            StandFooter(date: loader.date, fromCache: loader.fromCache, sources: footer(data))
        } else {
            StateMessage(kind: .empty, text: "Der Server lädt gerade die Messungen der letzten 30 Tage. Das dauert nach dem ersten Start wenige Minuten.")
                .card()
            SourceProblemsView(data.sourceErrors)
        }
    }

    private func footer(_ data: RainSumsResponse) -> String {
        var parts: [String] = []
        if let end = Fmt.parse(data.stand?.ende) {
            parts.append("Gemessen bis \(Fmt.relativeDateTime(end, reference: Date())), jede Stunde neu")
        }
        parts += data.attribution ?? ["Quelle: Deutscher Wetterdienst (RADOLAN)"]
        return parts.joined(separator: " · ")
    }
}

/// The map of one period with its colour scale and the sums at a tapped place.
struct RainSumsMapCard: View {
    let data: RainSumsResponse
    let map: MapsResponse.MapInfo
    let period: RainSumsResponse.Period
    let place: String
    let image: CGImage?
    let problem: String?
    let retry: () async -> Void
    @Binding var probe: CLLocationCoordinate2D?
    @ObservedObject var answer: Loader<RainAtPlaceResponse>

    /// Sum of the shown period at the tapped place ("12 mm", "…", "nicht abrufbar").
    private var probeValue: String {
        if answer.loading { return "…" }
        if answer.error != nil { return "nicht abrufbar" }
        return RainSumWords.mm(answer.value?.werte[period.id]?.mm)
    }

    private var marks: [MapMark] {
        var out: [MapMark] = []
        if let home = MapMark.home(data.location, value: RainSumWords.mm(period.standortMm)) { out.append(home) }
        if let at = period.maxBei, at.count == 2, let most = period.maxMm, most > 0, !isCovered(at) {
            out.append(MapMark(id: "max", kind: .value, latitude: at[0], longitude: at[1], text: "max. \(RainSumWords.mm(most))"))
        }
        if let probe {
            out.append(MapMark(id: "pin", kind: .pin, latitude: probe.latitude, longitude: probe.longitude, text: probeValue))
        }
        return out
    }

    /// The label of the tapped place would lie on the mark of the largest sum.
    private func isCovered(_ at: [Double]) -> Bool {
        guard let probe else { return false }
        return abs(probe.latitude - at[0]) < 0.14 && abs(probe.longitude - at[1]) < 1.1
    }

    private var spoken: String {
        var parts = ["Karte der Regenmenge in NRW, \(period.label)", "in \(place) \(RainSumWords.mm(period.standortMm))"]
        if let most = period.maxMm, most > 0 {
            parts.append("größte Menge \(RainSumWords.mm(most)) \(period.maxOrt ?? "")")
        }
        return parts.joined(separator: ", ")
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            ImageMapCard(
                bounds: map.bounds,
                image: image,
                problem: problem,
                retry: retry,
                alpha: 0.72,
                marks: marks,
                accessibilityText: spoken,
                onTap: { coordinate in
                    probe = coordinate
                    Haptics.selection()
                }
            )
            VStack(alignment: .leading, spacing: 10) {
                probeRow
                ColorClassBar(title: "Regenmenge in \(period.legend.unit ?? "mm"), \(period.label)", legend: period.legend)
                notes
            }
            .padding(.horizontal, 14)
            .padding(.bottom, 14)
        }
        .cardPlate()
    }

    @ViewBuilder
    private var probeRow: some View {
        if probe != nil {
            HStack(alignment: .top, spacing: 8) {
                Image(systemName: "mappin.circle.fill").foregroundStyle(.orange)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Getippte Stelle").font(.footnote.weight(.semibold))
                    Text(probeText).font(.footnote).fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
                Button {
                    probe = nil
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.title3)
                        .frame(width: 44, height: 32)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Stelle vergessen")
            }
            .accessibilityElement(children: .contain)
        } else {
            Label("Karte antippen: So viel fiel an jedem anderen Ort.", systemImage: "hand.tap")
                .font(.footnote)
                .opacity(0.9)
        }
    }

    /// "1 h 0 mm, 24 h 2,3 mm, 7 Tage 12 mm, 30 Tage 61 mm"
    private var probeText: String {
        if answer.loading { return "wird geladen …" }
        if let error = answer.error { return error }
        guard let sums = answer.value?.werte else { return "wird geladen …" }
        return data.zeitraeume
            .map { "\($0.kurz ?? $0.label) \(RainSumWords.mm(sums[$0.id]?.mm))" }
            .joined(separator: ", ")
    }

    @ViewBuilder
    private var notes: some View {
        if let most = period.maxMm, most > 0, let where_ = period.maxOrt {
            Text("Am meisten auf der Karte: \(RainSumWords.mm(most)) \(where_)")
                .font(.footnote)
                .fixedSize(horizontal: false, vertical: true)
        }
        if let gaps = period.lueckenPct, gaps > 0 {
            Text("Schraffiert: Hier fehlen Messungen.").font(.caption).opacity(0.85)
        }
        if let missing = RainSumWords.missing(period, place: place) {
            Text(missing).font(.caption).foregroundStyle(.orange)
        }
    }
}

/// All periods in a table: fallen, usual, around the location; the share of the usual amount as a bar.
struct RainSumsTable: View {
    let periods: [RainSumsResponse.Period]
    let current: String
    let place: String
    @Environment(\.dynamicTypeSize) private var typeSize

    private var radius: String {
        let km = periods.compactMap { $0.umkreis?.km }.first ?? 5
        return "\(Fmt.number(km, decimals: 0)) km ringsum"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            CardTitle("Regenmenge in \(place)", systemImage: "drop.fill", info: "niederschlagsmenge")
            Grid(alignment: .trailing, horizontalSpacing: 10, verticalSpacing: 8) {
                GridRow {
                    Text("Zeitraum")
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .gridColumnAlignment(.leading)
                    Text("gefallen")
                    Text("üblich")
                    if !typeSize.isAccessibilitySize { Text(radius) }
                }
                .font(.caption)
                .opacity(0.8)
                ForEach(periods) { p in
                    GridRow {
                        Text(p.label).fontWeight(p.id == current ? .bold : .regular)
                        Text(RainSumWords.mm(p.standortMm)).fontWeight(.semibold)
                        Text(p.normalMm == nil ? "–" : RainSumWords.mm(p.normalMm))
                        if !typeSize.isAccessibilitySize { Text(RainSumWords.around(p)) }
                    }
                    .font(.subheadline.monospacedDigit())
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                }
            }
            // four columns do not fit with the largest text sizes
            .dynamicTypeSize(...DynamicTypeSize.xxLarge)
            if typeSize.isAccessibilitySize {
                // the fourth column would only be readable with a magnifier
                Text("\(radius): " + periods.filter { $0.anteilPct != nil }.map { "\(RainSumWords.around($0)) in \($0.label)n" }.joined(separator: ", "))
                    .font(.footnote)
                    .fixedSize(horizontal: false, vertical: true)
            }
            VStack(spacing: 14) {
                ForEach(periods.filter { $0.anteilPct != nil }) { p in
                    RainShareBar(period: p)
                }
            }
            .padding(.vertical, 4)
            Text("1 mm ist 1 Liter auf jeden Quadratmeter. Üblich ist das Mittel derselben Tage von 1991 bis 2020.")
                .font(.caption)
                .opacity(0.8)
                .fixedSize(horizontal: false, vertical: true)
        }
        .card()
    }
}

/// "7 Tage: 9 % vom Üblichen" with a bar; the mark stands at 100 %.
struct RainShareBar: View {
    let period: RainSumsResponse.Period

    var body: some View {
        let share = max(period.anteilPct ?? 0, 0)
        // the bar ends at 200 percent, or later when more has fallen
        let top = max(200, share * 1.1)
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(period.label).font(.footnote.weight(.semibold))
                Spacer()
                Text("\(Fmt.percent(share)) vom Üblichen").font(.footnote.monospacedDigit()).multilineTextAlignment(.trailing)
            }
            GeometryReader { geo in
                let width = geo.size.width
                ZStack(alignment: .leading) {
                    Capsule().fill(.white.opacity(0.14))
                    Capsule().fill(Palette.rain).frame(width: max(6, width * CGFloat(share / top)))
                    Rectangle().fill(.white).frame(width: 2, height: 16).offset(x: width * CGFloat(100 / top) - 1)
                }
            }
            .frame(height: 10)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(period.label): \(Fmt.percent(share)) der üblichen Regenmenge")
    }
}

struct RainGaugeCard: View {
    let gauge: RainSumsResponse.Gauge
    let text: String

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            CardTitle("Radar und Regenmesser", systemImage: "ruler", info: "radolan")
            Text(text).font(.footnote).fixedSize(horizontal: false, vertical: true)
            if let station = gauge.station {
                Text("Regenmesser des DWD in \(station), \(Fmt.value(gauge.entfernungKm, 0, "km")) entfernt")
                    .font(.caption)
                    .opacity(0.8)
            }
        }
        .card()
    }
}
