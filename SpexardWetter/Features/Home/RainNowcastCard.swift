import Charts
import SwiftUI

/// Rain in the next two hours at the location. Dry: one line. Rain: the server's sentence plus the
/// DWD radar nowcast in 5-minute steps (measured up to the analysis, forecast after it).
struct RainNowcastCard: View {
    let nowcast: NowcastResponse?
    let error: String?
    var surroundings: String?
    var openRadar: (() -> Void)?

    var body: some View {
        if let nowcast, nowcast.bringsRain {
            VStack(alignment: .leading, spacing: 10) {
                CardTitle("Regen in 2 Stunden", systemImage: "cloud.rain", trailing: radarTime, info: "nowcast")
                content(nowcast)
            }
            .card()
        } else {
            Button {
                openRadar?()
            } label: {
                line.contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(openRadar == nil)
            .accessibilityHint("Öffnet die Radarkarte")
        }
    }

    /// One line: dry, only drops, no radar, or still loading.
    private var line: some View {
        HStack(spacing: 12) {
            Image(systemName: lineSymbol)
                .font(.title3)
                .foregroundStyle(nowcast?.isDry == false ? Palette.rain : .white)
                .frame(width: 26)
            VStack(alignment: .leading, spacing: 2) {
                Text(lineTitle)
                    .font(.headline)
                    .fixedSize(horizontal: false, vertical: true)
                if let detail = lineDetail {
                    Text(detail)
                        .font(.footnote)
                        .opacity(0.85)
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: 4)
            if openRadar != nil {
                Image(systemName: "chevron.right").font(.footnote.weight(.bold)).opacity(0.6)
            }
        }
        .card()
        .accessibilityElement(children: .combine)
    }

    private var lineSymbol: String {
        guard let nowcast, nowcast.summary != nil else { return error == nil ? "dot.radiowaves.left.and.right" : "wifi.exclamationmark" }
        return nowcast.isDry ? "umbrella" : "cloud.drizzle"
    }

    private var lineTitle: String {
        if let nowcast { return nowcast.headline }
        return error == nil ? "Radar wird geladen" : "Kein aktuelles Radar"
    }

    private var lineDetail: String? {
        guard let nowcast else { return error }
        if !nowcast.isDry, let text = nowcast.summary?.text, !text.isEmpty { return text }
        // only where the next rain is; the radar screen tells the rest
        return surroundings?.nilIfEmpty.map(Fmt.firstSentence)
    }

    private var radarTime: String? {
        guard let t = Fmt.parse(nowcast?.summary?.radarAnalysis) else { return nil }
        return "Radar \(Fmt.time(t))"
    }

    @ViewBuilder
    private func content(_ nc: NowcastResponse) -> some View {
        let steps = nc.steps
        let s = nc.summary
        HStack(alignment: .firstTextBaseline) {
            Text(nc.headline)
                .font(.title3.weight(.semibold))
                .fixedSize(horizontal: false, vertical: true)
            Spacer()
            if let openRadar {
                Button(action: openRadar) {
                    Label("Radar", systemImage: "map")
                        .font(.footnote.weight(.semibold))
                }
                .buttonStyle(.bordered)
                .tint(.white)
                .accessibilityHint("Öffnet die Radarkarte")
            }
        }
        if let text = s?.text, !text.isEmpty {
            Text(text).font(.footnote).opacity(0.85).fixedSize(horizontal: false, vertical: true)
        }
        if steps.contains(where: { $0.mmh != nil }) {
            NowcastChart(steps: steps)
        }
        HStack(alignment: .top, spacing: 8) {
            Fact(label: "Erwartete Menge", value: Fmt.precip(s?.expectedMm))
            Fact(label: "Stärkste Phase", value: peakText(s))
            Fact(label: "Umkreis 3 km", value: nearText(s))
        }
        RainActivityButton(state: RainActivityCenter.State(nc))
        if let surroundings, !surroundings.isEmpty {
            Label {
                Text(Fmt.firstSentence(surroundings)).font(.footnote).fixedSize(horizontal: false, vertical: true)
            } icon: {
                Image(systemName: "scope")
            }
            .opacity(0.9)
            .accessibilityLabel("Radar im Umkreis: \(surroundings)")
        }
    }

    private func peakText(_ s: NowcastResponse.Summary?) -> String {
        guard let peak = s?.peakMmH else { return "–" }
        guard peak > 0 else { return "trocken" }
        let word = s?.peakIntensity.map { ", \($0)" } ?? ""
        return Fmt.rate(peak) + word
    }

    private func nearText(_ s: NowcastResponse.Summary?) -> String {
        if s?.rainWithin3kmNow == true { return "Regen gerade" }
        if s?.rainNearbyInNowcast == true { return "Regen kommt näher" }
        return s?.rainWithin3kmNow == nil ? "–" : "trocken"
    }
}

/// Bars of the rain rate per 5-minute interval; the forecast part sits on a lighter band.
struct NowcastChart: View {
    let steps: [NowcastResponse.Step]
    @State private var cursor = ChartCursor()

    private var maxRate: Double { steps.compactMap(\.mmh).max() ?? 0 }
    /// Steps without a radar value are not dry, they are unknown.
    private var missing: [NowcastResponse.Step] { steps.filter { $0.mmh == nil } }
    private var dry: Bool { missing.isEmpty && steps.allSatisfy { ($0.mmh ?? 0) < 0.1 } }
    private var yTop: Double { max(1, (maxRate * 1.15).rounded(.up)) }
    private var forecastStart: Date? { steps.first(where: \.forecast).map { $0.end.addingTimeInterval(-300) } }
    private var lastEnd: Date? { steps.last?.end }
    private var firstStart: Date? { steps.first.map { $0.end.addingTimeInterval(-300) } }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            NowcastReadout(cursor: cursor, steps: steps)
            chart.frame(height: 110)
            if !missing.isEmpty {
                Text("Grau: für diese Zeit fehlen Radarwerte.").font(.caption2).opacity(0.75)
            }
        }
    }

    private var chart: some View {
        Chart {
            if let from = forecastStart, let end = lastEnd {
                RectangleMark(
                    xStart: .value("Prognose ab", from),
                    xEnd: .value("Ende", end),
                    yStart: .value("unten", 0.0),
                    yEnd: .value("oben", yTop)
                )
                .foregroundStyle(.white.opacity(0.08))
                .annotation(position: .overlay, alignment: .topLeading) {
                    Text("Prognose")
                        .font(.caption2)
                        .opacity(0.7)
                        .padding(4)
                }
            }
            ForEach(steps) { step in
                if let v = step.mmh, v > 0 {
                    RectangleMark(
                        xStart: .value("Beginn", step.end.addingTimeInterval(-290)),
                        xEnd: .value("Ende", step.end.addingTimeInterval(-10)),
                        yStart: .value("null", 0.0),
                        yEnd: .value("mm/h", v)
                    )
                    .foregroundStyle(step.forecast ? Palette.rain.opacity(0.75) : Palette.rain)
                } else if step.mmh == nil {
                    RectangleMark(
                        xStart: .value("Beginn", step.end.addingTimeInterval(-300)),
                        xEnd: .value("Ende", step.end),
                        yStart: .value("null", 0.0),
                        yEnd: .value("fehlt", yTop)
                    )
                    .foregroundStyle(.white.opacity(0.18))
                }
            }
        }
        .chartYScale(domain: 0...yTop)
        .chartXScale(domain: (firstStart ?? Date())...(lastEnd ?? Date()))
        .chartXAxis {
            AxisMarks(values: .stride(by: .minute, count: 30)) { value in
                AxisGridLine().foregroundStyle(.white.opacity(0.15))
                AxisValueLabel {
                    if let date = value.as(Date.self) {
                        Text(Fmt.time(date)).foregroundStyle(.white.opacity(0.8))
                    }
                }
            }
        }
        .chartYAxis {
            AxisMarks(position: .leading, values: [0, yTop / 2, yTop]) { value in
                AxisGridLine().foregroundStyle(.white.opacity(0.15))
                AxisValueLabel {
                    if let v = value.as(Double.self) {
                        Text(Fmt.number(v, decimals: yTop < 4 ? 1 : 0)).foregroundStyle(.white.opacity(0.8))
                    }
                }
            }
        }
        .overlay {
            if dry {
                Text("kein Niederschlag")
                    .font(.footnote.weight(.semibold))
                    .opacity(0.8)
            }
        }
        .chartXSelection(value: Binding<Date?>(
            get: { cursor.date },
            // the bar under the finger ends after it
            set: { finger in cursor.move(to: finger?.addingTimeInterval(150), points: steps.map(\.end)) }
        ))
        .chartOverlay { proxy in
            ChartCursorLine(cursor: cursor, proxy: proxy)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Niederschlag am Standort in 5-Minuten-Schritten")
        .accessibilityValue(dry ? "Kein Niederschlag im gesamten Zeitraum" : "Höchste Rate \(Fmt.rate(maxRate))")
    }
}

/// "mm/h" above the bars, or the five minutes under the finger with their rate.
struct NowcastReadout: View {
    let cursor: ChartCursor
    let steps: [NowcastResponse.Step]

    var body: some View {
        Text(text)
            .font(cursor.date == nil ? .caption2 : .caption2.weight(.bold).monospacedDigit())
            .opacity(cursor.date == nil ? 0.75 : 1)
            .lineLimit(1)
            .frame(maxWidth: .infinity, alignment: .trailing)
            .accessibilityHidden(true)
    }

    private var text: String {
        guard let date = cursor.date, let step = steps.first(where: { $0.end == date }) else { return "mm/h" }
        let from = Fmt.time(step.end.addingTimeInterval(-300))
        let rate = step.mmh.map { Fmt.rate($0) } ?? "kein Radarwert"
        return "\(from) bis \(Fmt.time(step.end)) · \(rate)" + (step.forecast ? " (Prognose)" : "")
    }
}
