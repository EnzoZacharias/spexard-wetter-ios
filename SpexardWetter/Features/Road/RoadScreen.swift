import Charts
import SwiftUI

/// Road weather and winter: surface temperature and ice at the nearest DWD road stations, snow depth and,
/// in December, white Christmas.
struct RoadScreen: View {
    @StateObject private var road = Loader<RoadResponse>()
    @StateObject private var winter = Loader<WinterResponse>()

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    if road.fromCache { OfflineBanner(date: road.date) }
                    if let data = road.value {
                        roadCards(data)
                    } else if let error = road.error {
                        StateMessage(kind: .error, text: error) { await road.reload() }.card()
                    } else {
                        StateMessage(kind: .loading).card()
                    }
                    if let data = winter.value {
                        if let christmas = data.weihnachten, christmas.aktiv == true {
                            ChristmasCard(christmas: christmas).id("winter")
                        }
                        if let station = data.station { SnowDepthCard(station: station) }
                    }
                    PageLinkRow(.boden, title: "Ist der Boden gefroren?", text: "Frosttiefe, Bodentemperatur und Wasserstände")
                    SourceProblemsView((road.value?.sourceErrors ?? []) + (winter.value?.sourceErrors ?? []))
                    StandFooter(
                        date: road.date,
                        fromCache: road.fromCache,
                        sources: "Quelle: Deutscher Wetterdienst (Straßenwettervorhersage SWSMOS, Stationen) · Schnee im Ensemble: Open-Meteo.com (CC BY 4.0)"
                    )
                }
                .padding(16)
            }
            .refreshable {
                Haptics.armRefresh()
                async let a: Void = road.reload()
                async let b: Void = winter.reload()
                _ = await (a, b)
            }
            .task {
                async let a: Void = road.loadIfNeeded(.road, maxAge: 900)
                async let b: Void = winter.loadIfNeeded(.winter, maxAge: 3600)
                _ = await (a, b)
                if ProcessInfo.processInfo.arguments.contains("-scrollBottom") {
                    try? await Task.sleep(nanoseconds: 400_000_000)
                    proxy.scrollTo("winter", anchor: .top)
                }
            }
        }
        .screenBackground()
        .navigationTitle("Straße & Winter")
        .navigationBarTitleDisplayMode(.inline)
    }

    @ViewBuilder
    private func roadCards(_ data: RoadResponse) -> some View {
        if data.aktiv == false {
            StateMessage(kind: .empty, text: "Der DWD rechnet die Fahrbahntemperatur nur von Oktober bis April.").card()
        } else if data.hours.isEmpty {
            // the source failed (its reason stands below), or the stored answer is over
            StateMessage(kind: .error, text: "Die Fahrbahntemperatur des DWD ist gerade nicht verfügbar. Ob es glatt wird, lässt sich hier im Moment nicht sagen.") {
                await road.reload()
            }
            .card()
        } else {
            RoadSentenceCard(data: data)
            GlossaryNotesView(["strassentemperatur", "reifglaette"])
            RoadChartCard(hours: data.hours)
            RoadStationsCard(data: data)
        }
    }
}

/// The answer first: is the road slippery in the next 48 hours?
struct RoadSentenceCard: View {
    let data: RoadResponse

    var body: some View {
        let notice = data.hinweis
        let ice = notice?.isIce == true
        let icon = notice == nil ? "checkmark.circle.fill" : (ice ? "exclamationmark.triangle.fill" : "thermometer.snowflake")
        let tint: Color = notice == nil ? Palette.wind : (ice ? WarnLevel.color(2) : Palette.cold)
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: icon)
                .font(.title)
                .foregroundStyle(tint)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                Text(notice?.word ?? "Keine Glätte in Sicht").font(.title3.weight(.semibold))
                if let when = notice?.when { Text(when).font(.subheadline.weight(.semibold)) }
                if let text = data.satz ?? notice?.text {
                    Text(Fmt.keepUnits(text)).font(.footnote).fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: 0)
        }
        .accessibilityElement(children: .combine)
        .card()
    }
}

/// Coldest surface per hour, the spread of the stations as a band, the air dashed, frost shaded.
struct RoadChartCard: View {
    let hours: [RoadHour]
    @State private var selected: Date?

    private var values: [Double] { hours.flatMap { [$0.low, $0.high, $0.air] }.compactMap { $0 } }
    private var yDomain: ClosedRange<Double> {
        let low = min(values.min() ?? 0, 0) - 1.5
        let high = max(values.max() ?? 2, 2) + 1
        return low...high
    }

    /// The words in the frost area stand below the milder half, away from the curve of a frosty night.
    private var frostLabelLeft: Bool {
        let half = hours.count / 2
        let first: Double = hours.prefix(half).compactMap { $0.low }.min() ?? 0
        let second: Double = hours.dropFirst(half).compactMap { $0.low }.min() ?? 0
        return min(first, 0) >= min(second, 0)
    }

    private var shown: RoadHour? {
        guard let selected else { return hours.first }
        return hours.min { abs($0.date.timeIntervalSince(selected)) < abs($1.date.timeIntervalSince(selected)) }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            CardTitle("Fahrbahntemperatur", systemImage: "road.lanes", info: "strassentemperatur")
            readout
            if let first = hours.first?.date, let last = hours.last?.date, last > first {
                chart(first...last)
                    .frame(height: 190)
            }
            HStack(spacing: 12) {
                key(Palette.warm, "kälteste Fahrbahn")
                key(Palette.warm.opacity(0.35), "Spanne der Stationen")
                key(.white.opacity(0.75), "Luft")
            }
            .font(.caption2)
            Text("Eine Brücke kühlt auch von unten aus und wird früher glatt als die Straße.")
                .font(.caption)
                .opacity(0.8)
        }
        .card()
    }

    private func key(_ color: Color, _ text: String) -> some View {
        HStack(spacing: 4) {
            RoundedRectangle(cornerRadius: 2).fill(color).frame(width: 14, height: 5)
            Text(text)
        }
    }

    /// Fixed line above the chart: the hour under the finger, else the current one.
    private var readout: some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            if let hour = shown {
                Text("\(Fmt.weekdayShort(hour.date)) \(Fmt.hour(hour.date)) Uhr").font(.subheadline.weight(.semibold))
                Text("Fahrbahn \(Fmt.value(hour.low, 1, "°C"))").foregroundStyle(Palette.warm)
                Text("Luft \(Fmt.value(hour.air, 1, "°C"))").opacity(0.85)
            }
            Spacer(minLength: 0)
        }
        .font(.footnote.monospacedDigit())
        .lineLimit(1)
        .minimumScaleFactor(0.8)
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
        .accessibilityElement(children: .combine)
    }

    @ChartContentBuilder
    private func frostArea(_ domain: ClosedRange<Date>, _ y: ClosedRange<Double>) -> some ChartContent {
        RectangleMark(
            xStart: .value("von", domain.lowerBound),
            xEnd: .value("bis", domain.upperBound),
            yStart: .value("unten", y.lowerBound),
            yEnd: .value("Frost", 0.0)
        )
        .foregroundStyle(Palette.rainStrong.opacity(0.28))
        // at the bottom: the lines of a frosty night run right below zero
        .annotation(position: .overlay, alignment: frostLabelLeft ? .bottomLeading : .bottomTrailing) {
            Text("unter 0 °C: Glätte möglich")
                .font(.caption2)
                // the area below zero is low on a mild day
                .dynamicTypeSize(...DynamicTypeSize.large)
                .foregroundStyle(Palette.cold)
                .padding(.horizontal, 6)
                .padding(.vertical, 2)
        }
    }

    @ChartContentBuilder
    private var spreadMarks: some ChartContent {
        ForEach(hours) { hour in
            if let low = hour.low, let high = hour.high {
                AreaMark(
                    x: .value("Zeit", hour.date),
                    yStart: .value("kälteste", low),
                    yEnd: .value("wärmste", high)
                )
                .foregroundStyle(Palette.warm.opacity(0.28))
            }
        }
    }

    @ChartContentBuilder
    private var lineMarks: some ChartContent {
        ForEach(hours) { hour in
            if let air = hour.air {
                LineMark(x: .value("Zeit", hour.date), y: .value("Luft", air), series: .value("Reihe", "Luft"))
                    .foregroundStyle(.white.opacity(0.75))
                    .lineStyle(StrokeStyle(lineWidth: 1.5, dash: [4, 3]))
            }
        }
        ForEach(hours) { hour in
            if let low = hour.low {
                LineMark(x: .value("Zeit", hour.date), y: .value("Fahrbahn", low), series: .value("Reihe", "Fahrbahn"))
                    .foregroundStyle(Palette.warm)
                    .lineStyle(StrokeStyle(lineWidth: 2.5))
            }
        }
    }

    private func chart(_ domain: ClosedRange<Date>) -> some View {
        let y = yDomain
        return Chart {
            frostArea(domain, y)
            spreadMarks
            lineMarks
            RuleMark(y: .value("Null", 0.0))
                .foregroundStyle(Palette.cold)
                .lineStyle(StrokeStyle(lineWidth: 1.5))
            if selected != nil, let hour = shown {
                RuleMark(x: .value("Auswahl", hour.date))
                    .foregroundStyle(.white.opacity(0.8))
                    .lineStyle(StrokeStyle(lineWidth: 1))
            }
        }
        .chartXScale(domain: domain)
        .chartYScale(domain: y)
        .chartXSelection(value: $selected)
        .chartXAxis {
            AxisMarks(values: ChartTime.ticks(from: domain.lowerBound, to: domain.upperBound)) { value in
                AxisGridLine().foregroundStyle(.white.opacity(0.12))
                AxisValueLabel {
                    if let date = value.as(Date.self) {
                        Text(ChartTime.label(date, daily: false)).foregroundStyle(.white.opacity(0.8))
                    }
                }
            }
        }
        .chartYAxis {
            AxisMarks(position: .leading, values: .automatic(desiredCount: 5)) { value in
                AxisGridLine().foregroundStyle(.white.opacity(0.12))
                AxisValueLabel {
                    if let v = value.as(Double.self) {
                        Text(Fmt.number(v, decimals: 0) + "°").foregroundStyle(.white.opacity(0.8))
                    }
                }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Fahrbahntemperatur der nächsten 48 Stunden")
        .accessibilityValue("Kälteste Stelle \(Fmt.value(hours.compactMap(\.low).min(), 1, "Grad")), Luft mindestens \(Fmt.value(hours.compactMap(\.air).min(), 1, "Grad"))")
    }
}

/// One row per station: the coldest hour, the state of the surface as a lane over 48 hours.
struct RoadStationsCard: View {
    let data: RoadResponse

    static func color(_ state: String) -> Color {
        switch state {
        case "Glatteis": return Color(red: 0.95, green: 0.25, blue: 0.30)
        case "überfrierende Nässe": return Color(red: 1.0, green: 0.58, blue: 0.10)
        case "Schnee": return .white
        case "Reif": return Color(red: 0.72, green: 0.62, blue: 1.0)
        case "feucht": return Palette.rainStrong
        default: return Color.white.opacity(0.16)
        }
    }

    /// The states that occur, the worst first (legend).
    private var states: [String] {
        let present = Set(data.orte.flatMap { station in
            (station.zustand?.expanded(station.zeit.count) ?? []).compactMap { $0 }
        })
        return RoadState.order.filter { present.contains($0) }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            CardTitle("Straßen und Brücken", systemImage: "mappin.and.ellipse")
            if let first = data.hours.first?.date, let last = data.hours.last?.date, last > first {
                ForEach(data.orte) { station in
                    row(station, range: first...last)
                }
                laneTicks(first...last)
            }
            HStack(spacing: 10) {
                ForEach(states, id: \.self) { state in
                    HStack(spacing: 4) {
                        RoundedRectangle(cornerRadius: 2).fill(Self.color(state)).frame(width: 14, height: 10)
                        Text(state)
                    }
                }
            }
            .font(.caption2)
            .dynamicTypeSize(...DynamicTypeSize.xLarge)
            .accessibilityHidden(true)
        }
        .card()
    }

    private func row(_ station: RoadResponse.Station, range: ClosedRange<Date>) -> some View {
        let summary = data.summary(of: station, within: range)
        let cold = (summary.min ?? 1) <= 0
        return VStack(alignment: .leading, spacing: 5) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 1) {
                    Text(station.title).font(.subheadline.weight(.semibold))
                    Text(detail(station, worst: summary.worst)).font(.caption).opacity(0.85)
                }
                Spacer(minLength: 8)
                VStack(alignment: .trailing, spacing: 1) {
                    Text(Fmt.value(summary.min, 1, "°C"))
                        .font(.subheadline.weight(.bold).monospacedDigit())
                        .foregroundStyle(cold ? Palette.cold : .white)
                    if let at = summary.at {
                        Text("\(Fmt.weekdayShort(at)) \(Fmt.hour(at)) Uhr").font(.caption).opacity(0.85)
                    }
                }
            }
            RoadLane(station: station, range: range)
                .frame(height: 10)
        }
        .accessibilityElement(children: .combine)
    }

    private func detail(_ station: RoadResponse.Station, worst: String?) -> String {
        var parts = [Fmt.value(station.entfernungKm, 0, "km")]
        if let worst { parts.append(RoadState.text(worst)) }
        return parts.joined(separator: ", ")
    }

    private func laneTicks(_ range: ClosedRange<Date>) -> some View {
        let span = range.upperBound.timeIntervalSince(range.lowerBound)
        return GeometryReader { geo in
            ForEach(ChartTime.ticks(from: range.lowerBound, to: range.upperBound), id: \.self) { tick in
                Text(ChartTime.label(tick, daily: false))
                    .font(.caption2)
                    .opacity(0.8)
                    .fixedSize()
                    .position(x: min(max(CGFloat(tick.timeIntervalSince(range.lowerBound) / span) * geo.size.width, 6), geo.size.width - 8), y: 7)
            }
        }
        .frame(height: 14)
        .dynamicTypeSize(...DynamicTypeSize.xLarge)
        .accessibilityHidden(true)
    }
}

/// The state of one road over the hours (own colours, never the warning colours of the DWD).
struct RoadLane: View {
    let station: RoadResponse.Station
    let range: ClosedRange<Date>

    private struct Block {
        let start: Date
        var end: Date
        let state: String
    }

    private var blocks: [Block] {
        var out: [Block] = []
        for (i, stamp) in station.zeit.enumerated() {
            guard let date = Fmt.parse(stamp), range.contains(date), let state = station.zustand?[i] else { continue }
            let end = date.addingTimeInterval(3600)
            if let last = out.last, last.state == state, last.end == date {
                out[out.count - 1].end = end
            } else {
                out.append(Block(start: date, end: end, state: state))
            }
        }
        return out
    }

    var body: some View {
        let list = blocks
        let span = range.upperBound.timeIntervalSince(range.lowerBound)
        Canvas { context, size in
            for block in list {
                let x = CGFloat(block.start.timeIntervalSince(range.lowerBound) / span) * size.width
                let width = CGFloat(block.end.timeIntervalSince(block.start) / span) * size.width
                context.fill(Path(CGRect(x: x, y: 0, width: width, height: size.height)), with: .color(RoadStationsCard.color(block.state)))
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 3))
        .accessibilityHidden(true)
    }
}

// MARK: - teasers

/// Start screen: one line, only while the DWD sees ice or frost on the road.
struct RoadHomeRow: View {
    @ObservedObject private var store = SeasonStore.shared
    @Environment(\.openRoute) private var openRoute

    var body: some View {
        if let road = store.road, road.aktiv != false, let notice = road.hinweis, !notice.isOver(at: road.reference) {
            Button {
                openRoute(.more(.strasse))
            } label: {
                HStack(spacing: 10) {
                    Image(systemName: notice.isIce ? "exclamationmark.triangle.fill" : "thermometer.snowflake")
                        .foregroundStyle(notice.isIce ? WarnLevel.color(2) : Palette.cold)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(notice.word).font(.subheadline.weight(.semibold))
                        if let when = notice.when { Text(when).font(.footnote).opacity(0.9) }
                    }
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).opacity(0.6)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .card()
            .accessibilityElement(children: .combine)
            .accessibilityHint("Öffnet Straße und Winter")
        }
    }
}

/// Warnings screen: the sentence about the road with the way to the details.
struct RoadLinkRow: View {
    @ObservedObject private var store = SeasonStore.shared

    var body: some View {
        if let road = store.road, road.aktiv != false, let text = road.satz ?? road.hinweis?.text {
            NavigationLink(value: MoreDestination.strasse) {
                HStack(spacing: 12) {
                    Image(systemName: "road.lanes").font(.title3)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(road.hinweis?.word ?? "Straße").font(.subheadline.weight(.semibold))
                        Text(Fmt.keepUnits(text)).font(.footnote).multilineTextAlignment(.leading)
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
}
