import Charts
import SwiftUI

/// Soil and rivers: three answers (watering, frost, warmth), the curves behind them and the levels of
/// four small rivers. All sentences and limits come from the server.
struct SoilScreen: View {
    @StateObject private var loader = Loader<SoilResponse>()

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                if loader.fromCache { OfflineBanner(date: loader.date, problem: loader.problem) }
                if let data = loader.value {
                    if let soil = data.boden {
                        SoilAnswersCard(soil: soil)
                        SoilWaterCard(soil: soil)
                        SoilWarmthCard(soil: soil)
                        if let outlook = soil.ausblick { SoilOutlookCard(outlook: outlook) }
                    } else {
                        StateMessage(kind: .empty, text: "Die Bodenwerte des DWD sind gerade nicht abrufbar. Sie kommen einmal am Tag, meist gegen 10 Uhr.").card()
                    }
                    if let gauges = data.pegel { GaugesCard(gauges: gauges) }
                    SourceProblemsView(data.sourceErrors)
                } else if let error = loader.error {
                    StateMessage(kind: .error, text: error) { await loader.reload() }.card()
                } else {
                    StateMessage(kind: .loading).card()
                }
                StandFooter(date: loader.date, fromCache: loader.fromCache, sources: "Boden: Deutscher Wetterdienst, Vorschau über Open-Meteo.com (CC BY 4.0) · Pegel: LANUK NRW, ungeprüfte Rohwerte")
            }
            .padding(16)
        }
        .screenshotAtBottom()
        .refreshable {
            Haptics.armRefresh()
            await loader.load(.soil)
        }
        .task { await loader.loadIfNeeded(.soil, maxAge: 1200) }
        .reloadOnReturn { await loader.loadIfNeeded(.soil, maxAge: 1200) }
        .screenBackground()
        .navigationTitle("Boden und Wasser")
        .navigationBarTitleDisplayMode(.inline)
    }
}

/// "Muss ich gießen?", "Ist der Boden gefroren?", "Wie warm ist der Boden?"
struct SoilAnswersCard: View {
    let soil: SoilResponse.Soil

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            answer("Muss ich gießen?", "drop", soil.giessen?.satz)
            Divider().overlay(.white.opacity(0.2))
            answer("Ist der Boden gefroren?", "snowflake", soil.frost?.satz, info: "frosteindringtiefe")
            Divider().overlay(.white.opacity(0.2))
            answer("Wie warm ist der Boden?", "thermometer.medium", soil.waerme?.satz, info: "bodentemperatur")
            if let note = soil.hinweis {
                Text([note, SoilWords.stand(soil)].compactMap { $0 }.joined(separator: " "))
                    .font(.caption)
                    .opacity(0.75)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .card()
    }

    private func answer(_ question: String, _ symbol: String, _ text: String?, info: String? = nil) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Image(systemName: symbol).font(.subheadline).frame(width: 22).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 2) {
                    Text(question).font(.subheadline).opacity(0.85)
                    if let info { InfoButton(info, compact: true) }
                }
                Text(text ?? "Dafür fehlt gerade der Wert.")
                    .font(.body.weight(.semibold))
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

/// Water plants can use since 1 January, over the classes of the DWD.
struct SoilWaterCard: View {
    let soil: SoilResponse.Soil
    @State private var ground: Ground = .sand

    enum Ground: String, CaseIterable, Identifiable {
        case sand, lehm

        var id: String { rawValue }
        var label: String { self == .sand ? "Sandboden" : "Lehmboden" }
    }

    private var points: [SoilWords.Point] {
        guard let course = soil.verlauf else { return [] }
        return SoilWords.points(course.datum, ground == .sand ? course.sandPct : course.lehmPct)
    }

    private var value: Double? { ground == .sand ? soil.wasser?.sandPct : soil.wasser?.lehmPct }

    private func className(_ percent: Double) -> String? {
        soil.klassen?.last { percent >= $0.abPct }?.name
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            CardTitle("Wasser im Boden", systemImage: "drop.halffull", info: "bodenfeuchte")
            Picker("Bodenart", selection: $ground) {
                ForEach(Ground.allCases) { Text($0.label).tag($0) }
            }
            .pickerStyle(.segmented)
            if let value {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(Fmt.percent(value)).font(.title2.weight(.semibold).monospacedDigit())
                    VStack(alignment: .leading, spacing: 1) {
                        if let name = className(value) { Text(name).font(.subheadline) }
                        HStack(spacing: 2) {
                            Text("der nutzbaren Feldkapazität").font(.caption).opacity(0.75)
                            InfoButton("nfk", compact: true)
                        }
                    }
                    .fixedSize(horizontal: false, vertical: true)
                }
            }
            chart
            if let year = SoilWords.year(soil.jahr, other: ground == .sand ? nil : points) {
                Text(Fmt.keepUnits(year)).font(.footnote).fixedSize(horizontal: false, vertical: true)
            }
            if let mm = soil.wasser?.verdunstung7tMm {
                Text(Fmt.keepUnits("In den letzten 7 Tagen hätten Gras und Boden bis zu \(Fmt.precip(mm)) verdunsten können."))
                    .font(.footnote)
                    .opacity(0.85)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Text("Wasser in 0 bis 60 cm Tiefe unter Gras. Über 100 % ist mehr, als der Boden halten kann: Es sickert weg.")
                .font(.caption)
                .opacity(0.75)
                .fixedSize(horizontal: false, vertical: true)
        }
        .card()
    }

    @ViewBuilder
    private var chart: some View {
        let list = points
        if list.count > 1 {
            let top = max(list.map(\.value).max() ?? 100, 120)
            let limits = (soil.klassen ?? []).map(\.abPct).filter { $0 > 0 }
            Chart {
                ForEach(list) { point in
                    AreaMark(x: .value("Tag", point.date), yStart: .value("Null", 0.0), yEnd: .value("Wasser", point.value))
                        .foregroundStyle(Palette.rain.opacity(0.22))
                }
                ForEach(list) { point in
                    LineMark(x: .value("Tag", point.date), y: .value("Wasser", point.value))
                        .foregroundStyle(Palette.rain)
                        .lineStyle(StrokeStyle(lineWidth: 2))
                }
                if let stress = limits.first(where: { $0 >= 50 }) {
                    RuleMark(y: .value("Trockenstress", stress))
                        .foregroundStyle(Palette.warm)
                        .lineStyle(StrokeStyle(lineWidth: 1.5, dash: [4, 3]))
                }
            }
            .chartYScale(domain: 0...top)
            .chartXAxis { ChartAxes.months(list.map(\.date)) }
            .chartYAxis { ChartAxes.values([0, 50, 100]) { "\(Int($0)) %" } }
            .chartFinger(list.map(\.date)) { date in
                guard let point = list.first(where: { $0.date == date }) else { return "" }
                let name = className(point.value).map { ", \($0)" } ?? ""
                return "\(Fmt.dayMonth(date)): \(Fmt.percent(point.value))\(name)"
            }
            .frame(height: 170)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Wasser im \(ground.label) seit dem \(Fmt.dayMonth(list[0].date))")
            .accessibilityValue("Zuletzt \(Fmt.percent(list.last?.value)), trockenster Wert \(Fmt.percent(list.map(\.value).min()))")
            // below the chart: on the blue area small orange words are hard to read
            if limits.contains(where: { $0 >= 50 }) {
                HStack(spacing: 6) {
                    HStack(spacing: 3) {
                        ForEach(0..<3, id: \.self) { _ in Capsule().fill(Palette.warm).frame(width: 5, height: 2) }
                    }
                    Text("darunter wird es trocken")
                }
                .font(.caption)
                .accessibilityHidden(true)
            }
        }
    }
}

/// Temperature in five depths and the course of the last 90 days in 5 cm and 1 m, frost below.
struct SoilWarmthCard: View {
    let soil: SoilResponse.Soil

    private static let days = 90

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            CardTitle("Wärme und Frost im Boden", systemImage: "thermometer.medium", info: "bodentemperatur")
            depths
            chart
            frost
            Text("Tagesmittel unter unbewachsenem Boden, vom DWD berechnet.")
                .font(.caption)
                .opacity(0.75)
        }
        .card()
    }

    /// The five depths side by side, the surface left.
    private var depths: some View {
        HStack(spacing: 6) {
            ForEach(soil.waerme?.tiefen ?? []) { depth in
                VStack(spacing: 4) {
                    Text(depth.label).font(.caption2).opacity(0.8)
                    Capsule().fill(TempBar.color(depth.tempC)).frame(height: 4)
                    Text(Fmt.temp(depth.tempC, decimals: 1)).font(.footnote.weight(.semibold).monospacedDigit())
                }
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .frame(maxWidth: .infinity)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("In \(depth.label) Tiefe")
                .accessibilityValue(Fmt.value(depth.tempC, 1, "Grad"))
            }
        }
    }

    private func legend(_ color: Color, _ text: String) -> some View {
        HStack(spacing: 4) {
            RoundedRectangle(cornerRadius: 1.5).fill(color).frame(width: 14, height: 3)
            Text(text).font(.caption2)
        }
    }

    @ViewBuilder
    private var chart: some View {
        if let course = soil.verlauf {
            let near = SoilWords.points(course.datum, course.t5C, last: Self.days)
            let deep = SoilWords.points(course.datum, course.t100C, last: Self.days)
            if near.count > 1 {
                HStack(spacing: 12) {
                    legend(Palette.warm, "in 5 cm")
                    legend(Palette.sun, "in 1 m")
                    Spacer(minLength: 0)
                    Text("Verlauf in °C").font(.caption2).opacity(0.7)
                }
                .accessibilityHidden(true)
                Chart {
                    ForEach(near) { point in
                        LineMark(x: .value("Tag", point.date), y: .value("Temperatur", point.value), series: .value("Tiefe", "5 cm"))
                            .foregroundStyle(Palette.warm)
                    }
                    ForEach(deep) { point in
                        LineMark(x: .value("Tag", point.date), y: .value("Temperatur", point.value), series: .value("Tiefe", "1 m"))
                            .foregroundStyle(Palette.sun)
                    }
                    if (near.map(\.value).min() ?? 1) < 2 {
                        RuleMark(y: .value("Null", 0.0))
                            .foregroundStyle(.white.opacity(0.5))
                            .lineStyle(StrokeStyle(lineWidth: 1, dash: [3, 3]))
                    }
                }
                .chartXAxis { ChartAxes.months(near.map(\.date)) }
                .chartYAxis { ChartAxes.values { Fmt.temp($0) } }
                .chartFinger(near.map(\.date)) { date in
                    let top = Fmt.temp(near.first { $0.date == date }?.value, decimals: 1)
                    let low = Fmt.temp(deep.first { $0.date == date }?.value, decimals: 1)
                    return "\(Fmt.dayMonth(date)): \(top) in 5 cm, \(low) in 1 m"
                }
                .frame(height: 140)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Bodentemperatur der letzten \(near.count) Tage in 5 Zentimetern und 1 Meter Tiefe")
                .accessibilityValue("In 5 Zentimetern \(Fmt.temp(near.map(\.value).min())) bis \(Fmt.temp(near.map(\.value).max())), in 1 Meter \(Fmt.temp(deep.map(\.value).min())) bis \(Fmt.temp(deep.map(\.value).max()))")
            }
        }
    }

    /// How deep the ground was frozen at noon, from the surface downwards; only in a winter with frost.
    @ViewBuilder
    private var frost: some View {
        let points = SoilWords.points(soil.verlauf?.datum ?? [], soil.verlauf?.frostCm, last: Self.days)
        let deepest = points.map(\.value).max() ?? 0
        if deepest > 0 {
            HStack(spacing: 2) {
                Text("So tief war der Boden mittags gefroren").font(.caption.weight(.semibold))
                InfoButton("frosteindringtiefe", compact: true)
                Spacer(minLength: 0)
                Text("cm").font(.caption2).opacity(0.7)
            }
            Chart(points) { point in
                RectangleMark(
                    xStart: .value("Tag", point.date.addingTimeInterval(-11 * 3600)),
                    xEnd: .value("Tag", point.date.addingTimeInterval(11 * 3600)),
                    yStart: .value("Oberfläche", 0.0),
                    yEnd: .value("Tiefe", -point.value)
                )
                .foregroundStyle(Palette.cold)
            }
            .chartYScale(domain: -max(deepest, 5)...0)
            .chartXAxis { ChartAxes.months(points.map(\.date)) }
            .chartYAxis { ChartAxes.values { "\(Int(abs($0)))" } }
            .chartFinger(points.map(\.date)) { date in
                let depth = points.first { $0.date == date }?.value ?? 0
                return "\(Fmt.dayMonth(date)): " + (depth > 0 ? "\(Fmt.value(depth, 0, "cm")) tief gefroren" : "nicht gefroren")
            }
            .frame(height: 90)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Frosttiefe der letzten \(points.count) Tage")
            .accessibilityValue("Am tiefsten \(Fmt.value(deepest, 0, "Zentimeter")), an \(points.filter { $0.value > 0 }.count) Tagen gefroren")
        }
    }
}

/// The next week in 6 cm depth, a model of its own.
struct SoilOutlookCard: View {
    let outlook: SoilResponse.Outlook

    var body: some View {
        let days = outlook.tage ?? []
        let low = days.map(\.minC).min() ?? 0
        let high = days.map(\.maxC).max() ?? 1
        VStack(alignment: .leading, spacing: 10) {
            CardTitle("Die nächsten Tage", systemImage: "calendar", trailing: outlook.tiefeCm.map { "in \($0) cm Tiefe" })
            if let text = outlook.satz {
                Text(text).font(.subheadline).fixedSize(horizontal: false, vertical: true)
            }
            VStack(spacing: 7) {
                ForEach(days) { day in
                    HStack(spacing: 8) {
                        Text(Fmt.parse(day.datum).map { Fmt.weekdayShort($0) } ?? "").frame(width: 28, alignment: .leading)
                        Text(Fmt.temp(day.minC, decimals: 1)).frame(width: 46, alignment: .trailing).opacity(0.85)
                        TempBar(low: day.minC, high: day.maxC, range: low...max(high, low + 1)).frame(height: 5)
                        Text(Fmt.temp(day.maxC, decimals: 1)).frame(width: 46, alignment: .trailing)
                    }
                    .font(.footnote.monospacedDigit())
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(Fmt.parse(day.datum).map { Fmt.weekdayName($0) } ?? day.datum)
                    .accessibilityValue("\(Fmt.value(day.minC, 1, "")) bis \(Fmt.value(day.maxC, 1, "Grad"))")
                }
            }
            .dynamicTypeSize(...DynamicTypeSize.xxLarge)
            if let note = outlook.hinweis {
                Text(note).font(.caption).opacity(0.75).fixedSize(horizontal: false, vertical: true)
            }
        }
        .card()
    }
}
