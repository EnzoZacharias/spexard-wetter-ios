import Charts
import SwiftUI

/// One series of a time chart (already aligned values; nil = gap).
struct ChartSeries: Identifiable {
    enum Style { case line, bars, area, points }

    struct Point: Identifiable {
        let id: Int
        let date: Date
        let value: Double
    }

    let id: String
    let color: Color
    var style: Style = .line
    var dashed = false
    var points: [Point]

    init(_ label: String, color: Color, style: Style = .line, dashed: Bool = false, times: [Date?], values: [Double?]) {
        id = label
        self.color = color
        self.style = style
        self.dashed = dashed
        var out: [Point] = []
        for (i, date) in times.enumerated() {
            guard let date, values.indices.contains(i), let v = values[i], v.isFinite else { continue }
            out.append(Point(id: i, date: date, value: v))
        }
        points = out
    }

    var isEmpty: Bool { points.isEmpty }
}

enum ChartTime {
    /// Times of the server ("2026-11-04T17:00+01:00") as dates (nil where unreadable).
    static func dates(_ times: [String]) -> [Date?] { times.map { Fmt.parse($0) } }

    /// Axis ticks aligned to full Berlin hours: every 3/6/12 hours, every day or every second day,
    /// by span (so the labels never collide on a phone). `wide`: twice as many, for a chart in landscape.
    static func ticks(from start: Date, to end: Date, wide: Bool = false) -> [Date] {
        let hours = end.timeIntervalSince(start) / 3600
        let step: Int
        switch hours {
        case ..<4: step = 1
        case ..<13: step = 3
        case ..<30: step = wide ? 3 : 6
        case ..<80: step = wide ? 6 : 12
        default: step = 24
        }
        let everyOtherDay = hours > (wide ? 400 : 200)
        let cal = Fmt.calendar
        guard var t = cal.dateInterval(of: .hour, for: start)?.start else { return [] }
        if t < start { t = t.addingTimeInterval(3600) }
        var out: [Date] = []
        var guardCount = 0
        while t <= end && guardCount < 2000 {
            let h = cal.component(.hour, from: t)
            if h % step == 0 {
                if everyOtherDay {
                    let day = cal.ordinality(of: .day, in: .era, for: t) ?? 0
                    if day % 2 == 0 { out.append(t) }
                } else {
                    out.append(t)
                }
            }
            t = t.addingTimeInterval(3600)
            guardCount += 1
        }
        return out
    }

    /// "18" for hours, the short weekday at midnight ("Do"), or "Do 6" for daily ticks.
    static func label(_ date: Date, daily: Bool) -> String {
        let cal = Fmt.calendar
        if daily { return "\(Fmt.weekdayShort(date)) \(cal.component(.day, from: date))" }
        if cal.component(.hour, from: date) == 0 { return Fmt.weekdayShort(date) }
        return Fmt.hour(date)
    }

    /// Nights between sunset and sunrise from `[date, sunrise "07:25", sunset "16:52"]` days.
    static func nights(_ days: [(date: String, sunrise: String?, sunset: String?)], within range: ClosedRange<Date>) -> [ClosedRange<Date>] {
        var sunsets: [Date] = []
        var sunrises: [Date] = []
        for day in days {
            guard let d = Fmt.parse(day.date) else { continue }
            if let rise = WeatherDerived.clock(day.sunrise, on: d) { sunrises.append(rise) }
            if let set = WeatherDerived.clock(day.sunset, on: d) { sunsets.append(set) }
        }
        var out: [ClosedRange<Date>] = []
        // night before the first sunrise
        if let firstRise = sunrises.min(), firstRise > range.lowerBound {
            out.append(range.lowerBound...min(firstRise, range.upperBound))
        }
        for set in sunsets.sorted() {
            let rise = sunrises.filter { $0 > set }.min() ?? range.upperBound
            let a = max(set, range.lowerBound)
            let b = min(rise, range.upperBound)
            if a < b { out.append(a...b) }
        }
        return out
    }
}

/// The time under the finger. Charts of one screen share it (`\.chartCursor`), so all of them show
/// their values for the same hour.
@Observable
final class ChartCursor {
    /// `-finger <ISO time>` (screenshots with the example answers) starts with a chosen time.
    var date: Date? = APIClient.isMock ? Fmt.parse(LaunchArgs.value("-finger")) : nil

    /// Moves to the point closest to the finger, with a light tick for every new one.
    func move(to finger: Date?, points: [Date]) {
        guard let finger else {
            if date != nil { date = nil }
            return
        }
        let target = points.min { abs($0.timeIntervalSince(finger)) < abs($1.timeIntervalSince(finger)) }
        guard let target, target != date else { return }
        date = target
        Task { @MainActor in Haptics.selection() }
    }
}

private struct ChartCursorKey: EnvironmentKey {
    static let defaultValue: ChartCursor? = nil
}

extension EnvironmentValues {
    /// Set by screens with several charts on one time axis.
    var chartCursor: ChartCursor? {
        get { self[ChartCursorKey.self] }
        set { self[ChartCursorKey.self] = newValue }
    }
}

/// All charts inside follow the same finger.
struct SharedChartCursor: ViewModifier {
    @State private var cursor = ChartCursor()

    func body(content: Content) -> some View {
        content.environment(\.chartCursor, cursor)
    }
}

extension View {
    func sharedChartCursor() -> some View { modifier(SharedChartCursor()) }
}

/// The vertical line at the chosen time. Own view: only it is drawn again while the finger moves.
struct ChartCursorLine: View {
    let cursor: ChartCursor
    let proxy: ChartProxy

    var body: some View {
        GeometryReader { geo in
            if let date = cursor.date, let x = proxy.position(forX: date), let anchor = proxy.plotFrame {
                let plot = geo[anchor]
                if x >= 0, x <= plot.width {
                    Rectangle()
                        .fill(.white.opacity(0.9))
                        .frame(width: 1.5, height: plot.height)
                        .position(x: plot.minX + x, y: plot.midY)
                }
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// Unit of the chart, or the chosen time (with the value when the chart has only one series).
struct ChartReadout: View {
    let cursor: ChartCursor
    let unit: String
    let series: [ChartSeries]
    let decimals: Int
    /// Bars cover the hour that ends at their time.
    let periodEnds: Bool

    var body: some View {
        Text(text)
            .font(cursor.date == nil ? .caption : .caption.weight(.bold).monospacedDigit())
            .opacity(cursor.date == nil ? 0.75 : 1)
            .lineLimit(1)
            .minimumScaleFactor(0.8)
            .contentTransition(.identity)
    }

    private var text: String {
        guard let date = cursor.date else { return unit }
        var time = "\(Fmt.weekdayShort(date)) \(Fmt.time(date))"
        if periodEnds { time = "\(Fmt.weekdayShort(date)) \(Fmt.hour(date.addingTimeInterval(-3600))) bis \(Fmt.hour(date)) Uhr" }
        guard series.count == 1, let only = series.first else { return time }
        return "\(time) · \(ChartReadout.value(only, at: date, decimals: decimals)) \(ChartReadout.short(unit))"
    }

    /// "mm je Stunde" is said by the time already.
    static func short(_ unit: String) -> String { unit.replacingOccurrences(of: " je Stunde", with: "") }

    static func value(_ series: ChartSeries, at date: Date, decimals: Int) -> String {
        guard let point = series.points.first(where: { $0.date == date }) else { return "–" }
        return Fmt.number(point.value, decimals: decimals)
    }
}

/// Legend entry of one series; while a time is chosen its value stands next to the name.
struct ChartLegendItem: View {
    let cursor: ChartCursor
    let series: ChartSeries
    let decimals: Int

    var body: some View {
        HStack(spacing: 4) {
            if series.style == .points {
                Circle().fill(series.color).frame(width: 7, height: 7)
            } else {
                RoundedRectangle(cornerRadius: 1.5)
                    .fill(series.color)
                    .frame(width: 12, height: series.style == .line ? 3 : 8)
            }
            Text(series.id).font(.caption2)
            if let date = cursor.date {
                Text(ChartReadout.value(series, at: date, decimals: decimals))
                    .font(.caption2.weight(.bold).monospacedDigit())
            }
        }
        .lineLimit(1)
        .minimumScaleFactor(0.7)
    }
}

/// Finger on a chart with marks of its own: a line at the closest point and its values in a small
/// plate at the top.
struct ChartFinger: ViewModifier {
    let points: [Date]
    let text: (Date) -> String
    @State private var cursor = ChartCursor()

    func body(content: Content) -> some View {
        content
            .chartXSelection(value: Binding<Date?>(
                get: { cursor.date },
                set: { finger in cursor.move(to: finger, points: points) }
            ))
            .chartOverlay { proxy in
                ChartCursorLine(cursor: cursor, proxy: proxy)
            }
            .overlay(alignment: .top) {
                ChartPlate(cursor: cursor, text: text)
            }
    }
}

struct ChartPlate: View {
    let cursor: ChartCursor
    let text: (Date) -> String

    var body: some View {
        if let date = cursor.date {
            Text(text(date))
                .font(.caption.weight(.semibold).monospacedDigit())
                .foregroundStyle(.white)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color(red: 0.03, green: 0.06, blue: 0.14).opacity(0.88)))
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
    }
}

extension View {
    /// `points` are the times that can be chosen, `text` says the values of one of them.
    func chartFinger(_ points: [Date], text: @escaping (Date) -> String) -> some View {
        modifier(ChartFinger(points: points, text: text))
    }
}

/// Card with a title, a small legend and a Swift Charts time chart. Touch and drag shows the values
/// of one hour.
struct TimeChart: View {
    let title: String
    var subtitle: String?
    let unit: String
    let series: [ChartSeries]
    let domain: ClosedRange<Date>
    var nights: [ClosedRange<Date>] = []
    var zeroBased = false
    var minSpan: Double = 1
    var decimals = 0
    var height: CGFloat = 140
    var now: Date?
    var barWidth: TimeInterval = 3600
    /// Shown over the chart when every value is 0 (e.g. "kein Niederschlag").
    var zeroText: String?
    /// Glossary entry behind the chart (info button next to the title).
    var info: String?
    /// Glossary ids whose current notes of the server ("Was heißt das jetzt") appear under the chart.
    var notes: [String] = []
    /// Fills the screen in landscape instead of a card.
    var large = false
    @Environment(\.chartCursor) private var shared: ChartCursor?
    @State private var own = ChartCursor()
    @State private var showLarge = false

    private var cursor: ChartCursor { shared ?? own }

    /// One digit more than on the axis where the server gives it (temperature, rain).
    private var valueDecimals: Int { unit == "°C" || unit.hasPrefix("mm") ? 1 : decimals }

    /// All series are bars of one hour (rain, sunshine).
    private var periodEnds: Bool { barWidth == 3600 && !series.isEmpty && series.allSatisfy { $0.style == .bars } }

    /// Times that can be chosen: those of the longest series.
    private var chosenTimes: [Date] {
        let longest = series.max { $0.points.count < $1.points.count }
        return (longest?.points ?? []).map(\.date)
    }

    private var values: [Double] { series.flatMap { $0.points.map(\.value) } }

    private var yDomain: ClosedRange<Double> {
        var lo = values.min() ?? 0
        var hi = values.max() ?? 1
        if zeroBased { lo = min(0, lo) }
        if hi - lo < minSpan {
            if zeroBased {
                hi = lo + minSpan
            } else {
                let mid = (lo + hi) / 2
                lo = mid - minSpan / 2
                hi = mid + minSpan / 2
            }
        }
        let pad = (hi - lo) * 0.08
        return (zeroBased ? lo : lo - pad)...(hi + pad)
    }

    private var ticks: [Date] { ChartTime.ticks(from: domain.lowerBound, to: domain.upperBound, wide: large) }
    private var daily: Bool { domain.upperBound.timeIntervalSince(domain.lowerBound) >= 80 * 3600 }

    var body: some View {
        if large {
            VStack(alignment: .leading, spacing: 8) {
                header.padding(.trailing, 46)
                chartBlock
            }
        } else {
            VStack(alignment: .leading, spacing: 8) {
                header
                chartBlock
                if !notes.isEmpty { GlossaryNotesView(notes, compact: true) }
            }
            .card()
            .fullScreenCover(isPresented: $showLarge) {
                LandscapeChart { turned.environment(\.chartCursor, cursor) }
            }
            .onAppear {
                // `-quer <title>`: screenshots of a chart in landscape
                if APIClient.isMock, LaunchArgs.value("-quer") == title { showLarge = true }
            }
        }
    }

    private var turned: TimeChart {
        var chart = self
        chart.large = true
        return chart
    }

    private var header: some View {
        HStack(alignment: .firstTextBaseline, spacing: 2) {
            Text(title).font(.subheadline.weight(.semibold)).accessibilityHidden(true)
            if let info, !large { InfoButton(info, compact: true) }
            Spacer(minLength: 6)
            ChartReadout(cursor: cursor, unit: unit, series: series, decimals: valueDecimals, periodEnds: periodEnds)
                .accessibilityHidden(true)
            if !large, !values.isEmpty { LandscapeButton(title: title) { showLarge = true }.padding(.leading, 6) }
        }
    }

    private var chartBlock: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let subtitle {
                Text(subtitle).font(.caption2).opacity(0.7)
            }
            if series.count > 1 {
                HStack(spacing: 12) {
                    ForEach(series) { s in
                        ChartLegendItem(cursor: cursor, series: s, decimals: valueDecimals)
                    }
                }
                .opacity(0.9)
            }
            if values.isEmpty {
                StateMessage(kind: .empty, text: "Keine Werte im Zeitraum")
                    .frame(height: height)
            } else {
                chart
                    .frame(height: large ? nil : height)
                    .overlay {
                        if let zeroText, values.allSatisfy({ $0 == 0 }) {
                            Text(zeroText)
                                .font(.footnote.weight(.semibold))
                                .padding(.horizontal, 10)
                                .padding(.vertical, 4)
                                .background(Capsule().fill(.black.opacity(0.25)))
                        }
                    }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(title) in \(unit)")
        .accessibilityValue(accessibilitySummary)
    }

    private var chart: some View {
        let y = yDomain
        return Chart {
            ForEach(Array(nights.enumerated()), id: \.offset) { _, night in
                RectangleMark(
                    xStart: .value("Nacht von", night.lowerBound),
                    xEnd: .value("Nacht bis", night.upperBound),
                    yStart: .value("unten", y.lowerBound),
                    yEnd: .value("oben", y.upperBound)
                )
                .foregroundStyle(.black.opacity(0.18))
            }
            ForEach(series) { s in
                ForEach(s.points) { p in
                    if s.style == .bars {
                        RectangleMark(
                            xStart: .value("Beginn", p.date.addingTimeInterval(-barWidth * 0.9)),
                            xEnd: .value("Ende", p.date.addingTimeInterval(-barWidth * 0.1)),
                            yStart: .value("Null", max(0, y.lowerBound)),
                            yEnd: .value(s.id, p.value)
                        )
                        .foregroundStyle(s.color)
                    } else if s.style == .area {
                        AreaMark(
                            x: .value("Zeit", p.date),
                            y: .value(s.id, p.value),
                            series: .value("Reihe", s.id),
                            stacking: .unstacked
                        )
                        .foregroundStyle(s.color.opacity(0.35))
                        .interpolationMethod(.monotone)
                    } else if s.style == .points {
                        // no row of dots along the zero line (dry hours, calm wind)
                        if !(zeroBased && p.value <= 0) {
                            PointMark(x: .value("Zeit", p.date), y: .value(s.id, p.value))
                                .foregroundStyle(s.color)
                                .symbolSize(14)
                        }
                    } else {
                        LineMark(x: .value("Zeit", p.date), y: .value(s.id, p.value), series: .value("Reihe", s.id))
                            .foregroundStyle(s.color)
                            .lineStyle(StrokeStyle(lineWidth: 2, dash: s.dashed ? [4, 3] : []))
                            .interpolationMethod(.monotone)
                    }
                }
            }
            if let now, domain.contains(now) {
                RuleMark(x: .value("Jetzt", now))
                    .foregroundStyle(.white.opacity(0.7))
                    .lineStyle(StrokeStyle(lineWidth: 1, dash: [2, 3]))
            }
        }
        .chartXScale(domain: domain)
        .chartYScale(domain: y)
        .chartXSelection(value: Binding<Date?>(
            get: { cursor.date },
            set: { finger in cursor.move(to: finger, points: chosenTimes) }
        ))
        .chartOverlay { proxy in
            ChartCursorLine(cursor: cursor, proxy: proxy)
        }
        .chartXAxis {
            AxisMarks(values: ticks) { value in
                AxisGridLine().foregroundStyle(.white.opacity(0.12))
                AxisValueLabel {
                    if let date = value.as(Date.self) {
                        Text(ChartTime.label(date, daily: daily)).foregroundStyle(.white.opacity(0.75))
                    }
                }
            }
        }
        .chartYAxis {
            AxisMarks(position: .leading, values: .automatic(desiredCount: large ? 6 : 4)) { value in
                AxisGridLine().foregroundStyle(.white.opacity(0.12))
                AxisValueLabel {
                    if let v = value.as(Double.self) {
                        Text(Fmt.number(v, decimals: decimals)).foregroundStyle(.white.opacity(0.75))
                    }
                }
            }
        }
    }

    private var accessibilitySummary: String {
        series.compactMap { s -> String? in
            let vals = s.points.map(\.value)
            guard let lo = vals.min(), let hi = vals.max() else { return nil }
            return "\(s.id) von \(Fmt.number(lo, decimals: decimals)) bis \(Fmt.number(hi, decimals: decimals)) \(unit)"
        }.joined(separator: "; ")
    }
}
