import Charts
import SwiftUI

/// The levels of the small rivers against their long-term marks. No flood warning of our own: the
/// official portal is linked.
struct GaugesCard: View {
    let gauges: SoilResponse.Gauges

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 8) {
                CardTitle("Flüsse und Bäche", systemImage: "water.waves", info: "pegelstand")
                if let text = gauges.satz {
                    Text(text).font(.subheadline.weight(.semibold)).fixedSize(horizontal: false, vertical: true)
                }
            }
            ForEach(gauges.orte ?? []) { gauge in
                Divider().overlay(.white.opacity(0.2))
                GaugeRow(gauge: gauge)
            }
            Text("Jede Kurve hat ihre eigene Skala: Ein Pegelstand ist keine Wassertiefe und nur mit sich selbst vergleichbar.")
                .font(.caption)
                .opacity(0.75)
                .fixedSize(horizontal: false, vertical: true)
            if let link = gauges.amtlich?.link, let url = URL(string: link), url.scheme == "https" {
                Link(destination: url) {
                    Label(gauges.amtlich?.text ?? "Amtliche Hochwasserinformationen", systemImage: "arrow.up.right.square")
                        .font(.footnote.weight(.semibold))
                        .frame(minHeight: 32)
                }
                .foregroundStyle(.white)
            }
        }
        .card()
    }
}

struct GaugeRow: View {
    let gauge: SoilResponse.Gauge

    private var place: String {
        [gauge.pegel.map { "Pegel \($0)" }, gauge.entfernungKm.map { Fmt.value($0, 0, "km") }].compactMap { $0 }.joined(separator: ", ")
    }

    private var arrow: String {
        switch gauge.trend?.wort {
        case "steigt": return "arrow.up.right"
        case "fällt": return "arrow.down.right"
        default: return "arrow.right"
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 1) {
                    Text(gauge.gewaesser).font(.headline)
                    Text(place).font(.caption).opacity(0.75)
                }
                Spacer(minLength: 8)
                if let level = gauge.standCm {
                    VStack(alignment: .trailing, spacing: 1) {
                        Text(Fmt.value(level, 0, "cm")).font(.title3.weight(.semibold).monospacedDigit())
                        if let trend = SoilWords.trend(gauge.trend) {
                            Label(trend, systemImage: arrow).font(.caption).opacity(0.9)
                        }
                    }
                }
            }
            .accessibilityElement(children: .combine)
            if let state = gauge.klasse {
                Label("Amtliche Einstufung: \(state)", systemImage: "exclamationmark.triangle.fill")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(Palette.sun)
            }
            if let level = gauge.standCm, let marks = gauge.marken {
                GaugeBar(level: level, marks: marks)
            }
            Text(gauge.standCm == nil ? (gauge.satz ?? "") : (gauge.vergleich ?? gauge.satz ?? ""))
                .font(.footnote)
                .fixedSize(horizontal: false, vertical: true)
            if gauge.status == "alt", let stand = gauge.standText {
                Label(stand, systemImage: "clock").font(.caption.weight(.semibold)).foregroundStyle(.orange)
            }
            GaugeChart(gauge: gauge)
            if let text = SoilWords.officialLevels(gauge.marken) {
                Text(text).font(.caption).opacity(0.75).fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

/// Where the level lies between the mean low and the mean high water.
struct GaugeBar: View {
    let level: Double
    let marks: SoilResponse.Marks

    var body: some View {
        VStack(spacing: 3) {
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(LinearGradient(colors: [Palette.rain.opacity(0.35), Palette.rainStrong], startPoint: .leading, endPoint: .trailing))
                        .frame(height: 6)
                    Rectangle().fill(.white.opacity(0.7)).frame(width: 1.5, height: 12).position(x: geo.size.width / 2, y: 7)
                    Circle()
                        .fill(.white)
                        .overlay(Circle().stroke(Color(red: 0.03, green: 0.06, blue: 0.14), lineWidth: 2))
                        .frame(width: 14, height: 14)
                        .position(x: 7 + (geo.size.width - 14) * SoilWords.place(level, marks), y: 7)
                }
            }
            .frame(height: 14)
            HStack {
                Text("niedrig \(Fmt.number(marks.mnwCm, decimals: 0))")
                Spacer(minLength: 4)
                Text("mittel \(Fmt.number(marks.mwCm, decimals: 0))")
                Spacer(minLength: 4)
                HStack(spacing: 1) {
                    Text("hoch \(Fmt.number(marks.mhwCm, decimals: 0))")
                    InfoButton("mittleres_hochwasser", compact: true)
                }
            }
            .font(.caption2.monospacedDigit())
            .opacity(0.8)
            .lineLimit(1)
            .minimumScaleFactor(0.8)
            .dynamicTypeSize(...DynamicTypeSize.xxLarge)
        }
        .accessibilityElement(children: .contain)
    }
}

/// Seven days of a gauge on a scale of its own, the mean level as a dashed line when it is near.
struct GaugeChart: View {
    let gauge: SoilResponse.Gauge

    private var domain: ClosedRange<Double> {
        let values = SoilWords.points(gauge.verlauf).map(\.value)
        var low = values.min() ?? 0
        var high = values.max() ?? 1
        if high - low < 10 {
            let middle = (low + high) / 2
            low = middle - 5
            high = middle + 5
        }
        let pad = (high - low) * 0.1
        return (low - pad)...(high + pad)
    }

    /// Midnights, one label a day.
    private func midnights(_ points: [SoilWords.Point]) -> [Date] {
        points.map(\.date).filter { Fmt.calendar.component(.hour, from: $0) == 0 }
    }

    var body: some View {
        let points = SoilWords.points(gauge.verlauf)
        if points.count > 1 {
            let range = domain
            Chart {
                ForEach(points) { point in
                    AreaMark(x: .value("Zeit", point.date), yStart: .value("unten", range.lowerBound), yEnd: .value("Stand", point.value))
                        .foregroundStyle(Palette.rain.opacity(0.2))
                }
                ForEach(points) { point in
                    LineMark(x: .value("Zeit", point.date), y: .value("Stand", point.value))
                        .foregroundStyle(Palette.rain)
                        .lineStyle(StrokeStyle(lineWidth: 2))
                }
                if let mean = gauge.marken?.mwCm, range.contains(mean) {
                    RuleMark(y: .value("Mittel", mean))
                        .foregroundStyle(.white.opacity(0.6))
                        .lineStyle(StrokeStyle(lineWidth: 1, dash: [3, 3]))
                }
            }
            .chartYScale(domain: range)
            .chartXAxis {
                AxisMarks(values: midnights(points)) { value in
                    AxisGridLine().foregroundStyle(.white.opacity(0.12))
                    AxisValueLabel {
                        if let date = value.as(Date.self) { Text(Fmt.weekdayShort(date)).foregroundStyle(.white.opacity(0.75)) }
                    }
                }
            }
            .chartYAxis { ChartAxes.values(count: 3) { Fmt.number($0, decimals: 0) } }
            .chartFinger(points.map(\.date)) { date in
                "\(Fmt.weekdayShort(date)) \(Fmt.time(date)) Uhr: \(Fmt.value(points.first { $0.date == date }?.value, 0, "cm"))"
            }
            .frame(height: 84)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Stand der letzten sieben Tage, \(gauge.gewaesser)")
            .accessibilityValue("\(Fmt.value(gauge.woche?.minCm, 0, "")) bis \(Fmt.value(gauge.woche?.maxCm, 0, "Zentimeter"))")
        }
    }
}
