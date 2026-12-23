import Charts
import SwiftUI

/// Daily highs of the last twelve months on the span in which 8 of 10 days lie.
struct ClimateYearCard: View {
    let year: ClimateResponse.Year
    let station: String?

    var body: some View {
        let days = ClimateWords.days(year)
        VStack(alignment: .leading, spacing: 10) {
            CardTitle("Die letzten zwölf Monate", systemImage: "chart.xyaxis.line", info: "perzentile")
            if let text = ClimateWords.outside(days) {
                Text(text).font(.subheadline.weight(.semibold)).fixedSize(horizontal: false, vertical: true)
            }
            HStack(spacing: 12) {
                HStack(spacing: 4) {
                    RoundedRectangle(cornerRadius: 1.5).fill(Palette.warm).frame(width: 14, height: 3)
                    Text("Höchstwert je Tag")
                }
                HStack(spacing: 4) {
                    RoundedRectangle(cornerRadius: 2).fill(.white.opacity(0.28)).frame(width: 14, height: 12)
                    Text("üblich: 8 von 10 Tagen")
                }
            }
            .font(.caption2)
            .dynamicTypeSize(...DynamicTypeSize.xxLarge)
            .accessibilityHidden(true)
            if days.count > 1 { chart(days) }
            Text("Höchstwerte: \(station ?? "DWD-Station"). Üblich: Lintel 1888 bis 2002.").font(.caption).opacity(0.75)
        }
        .card()
    }

    private func chart(_ days: [ClimateWords.Day]) -> some View {
        Chart {
            ForEach(days) { day in
                AreaMark(x: .value("Tag", day.date), yStart: .value("üblich ab", day.low10), yEnd: .value("üblich bis", day.high90))
                    .foregroundStyle(.white.opacity(0.24))
            }
            // a missing day leaves a gap: every stretch of days is a line of its own
            ForEach(Self.stretches(days)) { stretch in
                ForEach(stretch.days) { day in
                    LineMark(x: .value("Tag", day.date), y: .value("Höchstwert", day.high ?? 0), series: .value("Abschnitt", stretch.id))
                        .foregroundStyle(Palette.warm)
                        .lineStyle(StrokeStyle(lineWidth: 1.5))
                }
            }
        }
        .chartXAxis { ChartAxes.months(days.map(\.date)) }
        .chartYAxis { ChartAxes.values(count: 5) { Fmt.temp($0) } }
        .chartFinger(days.map(\.date)) { date in
            guard let day = days.first(where: { $0.date == date }) else { return "" }
            return "\(Fmt.dayMonth(date)): \(Fmt.temp(day.high, decimals: 1)), üblich \(Fmt.temp(day.low10)) bis \(Fmt.temp(day.high90))"
        }
        .frame(height: 200)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Höchstwerte der letzten zwölf Monate und der übliche Bereich")
        .accessibilityValue(ClimateWords.outside(days) ?? "")
    }

    private struct Stretch: Identifiable {
        let id: Int
        var days: [ClimateWords.Day]
    }

    private static func stretches(_ days: [ClimateWords.Day]) -> [Stretch] {
        var out: [Stretch] = []
        var open = false
        for day in days {
            if day.high == nil {
                open = false
            } else if open {
                out[out.count - 1].days.append(day)
            } else {
                out.append(Stretch(id: out.count, days: [day]))
                open = true
            }
        }
        return out
    }
}

/// One stripe per year since 1881: blue = colder, red = warmer than the reference years.
struct ClimateStripesCard: View {
    let stripes: ClimateResponse.Stripes

    /// Colours at -1.6, -0.8, 0, 1, 2 and 2.6 K, in between mixed.
    private static let ramp: [(at: Double, red: Double, green: Double, blue: Double)] = [
        (-1.6, 0.10, 0.27, 0.55), (-0.8, 0.36, 0.62, 0.84), (0, 0.90, 0.92, 0.93),
        (1, 0.97, 0.66, 0.45), (2, 0.84, 0.26, 0.20), (2.6, 0.52, 0.05, 0.12),
    ]

    static func color(_ difference: Double) -> Color {
        let d = min(max(difference, ramp[0].at), ramp[ramp.count - 1].at)
        let upper = max(ramp.firstIndex { $0.at >= d } ?? 1, 1)
        let (a, b) = (ramp[upper - 1], ramp[upper])
        let share = (d - a.at) / (b.at - a.at)
        func mix(_ x: Double, _ y: Double) -> Double { x + (y - x) * share }
        return Color(red: mix(a.red, b.red), green: mix(a.green, b.green), blue: mix(a.blue, b.blue))
    }

    /// First of January of the year at `index`.
    private func start(_ index: Int) -> Date {
        Fmt.calendar.date(from: DateComponents(year: stripes.von + index, month: 1, day: 1)) ?? .distantPast
    }

    private func middle(_ index: Int) -> Date { start(index).addingTimeInterval(182 * 86_400) }

    var body: some View {
        let count = stripes.mittelC.count
        VStack(alignment: .leading, spacing: 10) {
            CardTitle("Jeder Streifen ein Jahr", systemImage: "barcode", info: "klimastreifen")
            if let text = stripes.satz {
                Text(Fmt.keepUnits(text)).font(.subheadline.weight(.semibold)).fixedSize(horizontal: false, vertical: true)
            }
            if count > 1 { chart(count) }
            Text("\(Fmt.keepUnits(ClimateWords.stripe(stripes, at: count - 1))).").font(.footnote).fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 10) {
                key(-1.6, "kälter")
                key(0, "wie \(stripes.bezug.von) bis \(stripes.bezug.bis)")
                key(2, "wärmer")
            }
            .dynamicTypeSize(...DynamicTypeSize.xxLarge)
            .accessibilityHidden(true)
            Text("Jahresmittel für Gütersloh aus dem 1\u{2011}km\u{2011}Raster des DWD.").font(.caption).opacity(0.75)
        }
        .card()
    }

    private func key(_ difference: Double, _ text: String) -> some View {
        HStack(spacing: 4) {
            RoundedRectangle(cornerRadius: 2).fill(Self.color(difference)).frame(width: 12, height: 12)
            Text(text).font(.caption2)
        }
    }

    private func chart(_ count: Int) -> some View {
        Chart {
            ForEach(0..<count, id: \.self) { i in
                RectangleMark(
                    xStart: .value("Jahr", start(i)),
                    xEnd: .value("Jahr", start(i + 1)),
                    yStart: .value("unten", 0.0),
                    yEnd: .value("oben", 1.0)
                )
                .foregroundStyle(Self.color(stripes.mittelC[i] - stripes.bezug.mittelC))
            }
        }
        .chartXScale(domain: start(0)...start(count))
        .chartYScale(domain: 0.0...1.0)
        .chartYAxis(.hidden)
        .chartXAxis {
            AxisMarks(values: [1900, 1950, 2000].filter { $0 > stripes.von && $0 < stripes.von + count - 10 }.map { middle($0 - stripes.von) }) { value in
                AxisValueLabel {
                    if let date = value.as(Date.self) {
                        Text(String(Fmt.calendar.component(.year, from: date))).foregroundStyle(.white.opacity(0.75))
                    }
                }
            }
        }
        .chartFinger((0..<count).map { middle($0) }) { date in
            ClimateWords.stripe(stripes, at: Fmt.calendar.component(.year, from: date) - stripes.von)
        }
        .frame(height: 130)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Jahresmittel der Temperatur seit \(stripes.von)")
        .accessibilityValue("Zuletzt \(ClimateWords.stripe(stripes, at: count - 1))")
    }
}
