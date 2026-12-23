import SwiftUI

/// Is that normal? The newest day among 109 years, the last twelve months on the usual span, the last
/// month since 1881 and one stripe per year. Sentences and limits come from the server.
struct ClimateScreen: View {
    @StateObject private var loader = Loader<ClimateResponse>()

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                if loader.fromCache { OfflineBanner(date: loader.date, problem: loader.problem) }
                if let data = loader.value {
                    ClimateDayCard(today: data.heute, day: data.tag)
                    if let year = data.jahr { ClimateYearCard(year: year, station: data.tag?.station) }
                    if let month = data.monat { ClimateMonthCard(month: month) }
                    if let stripes = data.streifen { ClimateStripesCard(stripes: stripes) }
                    if let note = data.hinweis {
                        VStack(alignment: .leading, spacing: 8) {
                            CardTitle("Womit verglichen wird", systemImage: "ruler")
                            Text(Fmt.keepUnits(note)).font(.footnote).fixedSize(horizontal: false, vertical: true)
                        }
                        .card()
                    }
                    SourceProblemsView(data.sourceErrors)
                } else if let error = loader.error {
                    StateMessage(kind: .error, text: error) { await loader.reload() }.card()
                } else {
                    StateMessage(kind: .loading).card()
                }
                StandFooter(date: loader.date, fromCache: loader.fromCache, sources: "Quelle: Deutscher Wetterdienst (Klimastationen, Gebietsmittel, 1\u{2011}km\u{2011}Raster)")
            }
            .padding(16)
        }
        .screenshotAtBottom()
        .refreshable {
            Haptics.armRefresh()
            await loader.load(.climate)
        }
        .task { await loader.loadIfNeeded(.climate, maxAge: 3600) }
        .reloadOnReturn { await loader.loadIfNeeded(.climate, maxAge: 3600) }
        .screenBackground()
        .navigationTitle("Einordnung")
        .navigationBarTitleDisplayMode(.inline)
    }
}

/// Top of the history page: the answer in one sentence, a tap opens the screen.
struct ClimateLinkRow: View {
    @StateObject private var loader = Loader<ClimateResponse>()

    var body: some View {
        PageLinkRow(.einordnung, title: "Ist das normal?", text: loader.value?.tag?.satz ?? loader.value?.heute?.satz)
            .task { await loader.loadIfNeeded(.climate, maxAge: 3600) }
    }
}

/// The newest day on the usual span of its date.
struct ClimateDayCard: View {
    let today: ClimateResponse.Today?
    let day: ClimateResponse.Day?

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            CardTitle("Ist das normal?", systemImage: "thermometer.medium", info: "perzentile")
            if let text = day?.satz ?? today?.satz {
                Text(Fmt.keepUnits(text)).font(.title3.weight(.semibold)).fixedSize(horizontal: false, vertical: true)
            }
            if let today, let low = today.p10C, let high = today.p90C {
                ClimateSpanBar(low: low, middle: today.p50C, high: high, value: day?.hochC, record: today.rekordHoch)
                key(today.rekordHoch)
            }
            if day != nil, let text = today?.satz {
                Text(Fmt.keepUnits(text)).font(.footnote).fixedSize(horizontal: false, vertical: true)
            }
            if let text = today?.rekordSatz {
                Text(Fmt.keepUnits(text)).font(.footnote).opacity(0.85).fixedSize(horizontal: false, vertical: true)
            }
        }
        .card()
    }

    /// What the colour and the ring on the bar mean.
    private func key(_ record: ClimateResponse.Extreme?) -> some View {
        HStack(spacing: 12) {
            HStack(spacing: 4) {
                Capsule().fill(TempBar.color(10)).frame(width: 14, height: 6)
                Text("üblich")
            }
            if record != nil {
                HStack(spacing: 4) {
                    Circle().stroke(.white, lineWidth: 1.5).frame(width: 7, height: 7)
                    Text(Fmt.parse(today?.datum).map { "Rekord für den \(Fmt.dayMonth($0))" } ?? "Rekord dieses Tages")
                }
            }
        }
        .font(.caption2)
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
        .accessibilityHidden(true)
    }
}

/// Bar of the daily highs around this date: the usual span, its middle, the value of the day and the record.
struct ClimateSpanBar: View {
    let low: Double
    let middle: Double?
    let high: Double
    let value: Double?
    let record: ClimateResponse.Extreme?

    private var range: ClosedRange<Double> {
        let from = min(low, value ?? low) - 4
        let to = max(high, value ?? high, record?.wertC ?? high) + 1.5
        return from...to
    }

    var body: some View {
        let range = range
        GeometryReader { geo in
            let width = geo.size.width
            let place = { (v: Double) -> CGFloat in width * CGFloat((v - range.lowerBound) / (range.upperBound - range.lowerBound)) }
            ZStack(alignment: .topLeading) {
                Capsule().fill(.white.opacity(0.16)).frame(height: 10).offset(y: 24)
                Capsule()
                    .fill(LinearGradient(colors: [TempBar.color(low), TempBar.color(high)], startPoint: .leading, endPoint: .trailing))
                    .frame(width: max(place(high) - place(low), 6), height: 10)
                    .offset(x: place(low), y: 24)
                if let middle {
                    Rectangle().fill(Color(red: 0.03, green: 0.07, blue: 0.16)).frame(width: 2, height: 10).position(x: place(middle), y: 29)
                }
                if let record {
                    Circle().stroke(.white, lineWidth: 2).frame(width: 9, height: 9).position(x: place(record.wertC), y: 29)
                }
                label(ClimateWords.whole(low)).position(x: place(low), y: 48)
                label(ClimateWords.whole(high)).position(x: place(high), y: 48)
                if let value {
                    Text(Fmt.temp(value, decimals: 1))
                        .font(.footnote.weight(.bold).monospacedDigit())
                        .fixedSize()
                        .position(x: clamp(place(value), width, 20), y: 8)
                    Circle()
                        .fill(.white)
                        .overlay(Circle().stroke(Color(red: 0.03, green: 0.07, blue: 0.16), lineWidth: 2.5))
                        .frame(width: 17, height: 17)
                        .position(x: place(value), y: 29)
                }
            }
        }
        .frame(height: 56)
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Höchstwerte um diese Zeit")
        .accessibilityValue(spoken)
    }

    private func label(_ text: String) -> some View {
        Text(text).font(.caption2.monospacedDigit()).opacity(0.85).fixedSize()
    }

    private func clamp(_ x: CGFloat, _ width: CGFloat, _ half: CGFloat) -> CGFloat {
        min(max(x, half), max(width - half, half))
    }

    private var spoken: String {
        var text = "Üblich sind \(ClimateWords.whole(low)) bis \(ClimateWords.whole(high))"
        if let value { text += ", gemessen \(Fmt.temp(value, decimals: 1))" }
        if let record { text += ", Rekord \(Fmt.temp(record.wertC, decimals: 1)) im Jahr \(record.jahr)" }
        return text
    }
}

/// The last month among all years: temperature, rain and sunshine on a bar from one end to the other.
struct ClimateMonthCard: View {
    let month: ClimateResponse.Month

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            CardTitle(month.name ?? "Letzter Monat", systemImage: "calendar", trailing: month.gebiet)
            if let text = month.satz {
                Text(Fmt.keepUnits(text)).font(.subheadline.weight(.semibold)).fixedSize(horizontal: false, vertical: true)
            }
            if let rank = month.temperatur { row("Temperatur", "thermometer.medium", rank, "am kältesten", "am wärmsten", Palette.warm) }
            if let rank = month.niederschlag { row("Regen", "drop.fill", rank, "am trockensten", "am nassesten", Palette.rain) }
            if let rank = month.sonne { row("Sonne", "sun.max.fill", rank, "am trübsten", "am sonnigsten", Palette.sun) }
        }
        .card()
    }

    private func row(_ name: String, _ symbol: String, _ rank: ClimateResponse.Rank, _ least: String, _ most: String, _ color: Color) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .firstTextBaseline) {
                Label(name, systemImage: symbol).font(.footnote.weight(.semibold))
                Spacer(minLength: 8)
                Text(ClimateWords.value(rank)).font(.footnote.weight(.semibold).monospacedDigit())
            }
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(.white.opacity(0.18)).frame(height: 6)
                    Circle().fill(color).frame(width: 14, height: 14)
                        .position(x: 7 + (geo.size.width - 14) * CGFloat(rank.position), y: 7)
                }
            }
            .frame(height: 14)
            HStack {
                Text(least)
                Spacer(minLength: 8)
                Text(most)
            }
            .font(.caption2)
            .opacity(0.7)
            if let text = rank.text {
                Text(text).font(.footnote).fixedSize(horizontal: false, vertical: true)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(name)
        .accessibilityValue("\(ClimateWords.value(rank)), \(rank.text ?? "")")
    }
}
