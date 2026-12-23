import SwiftUI

struct DaySelection: Identifiable {
    let id: String
}

/// One day in detail (tap on a day row): ensemble range, every model's values and the hourly
/// curve where the hourly forecast reaches.
struct DayDetailSheet: View {
    let model: HomeModel
    /// The shown day (the buttons at the bottom go to the day before and after).
    @State private var dayId: String
    @Environment(\.dismiss) private var dismiss
    @Environment(\.isNight) private var night
    /// The day as a picture for messages (made anew for another day and after a load).
    @State private var picture: Image?

    init(dayId: String, model: HomeModel) {
        self.model = model
        _dayId = State(initialValue: dayId)
    }

    private static let showPicture = ProcessInfo.processInfo.arguments.contains("-tagBild")

    private var day: ForecastResponse.Day? { model.forecast?.days.first { $0.date == dayId } }
    private var item: DayItem? { model.days.first { $0.id == dayId } }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    // screenshots: `-tagBild` shows the picture for sharing itself
                    if Self.showPicture, let picture { picture.resizable().scaledToFit() }
                    if let item {
                        header(item)
                        DayPartsCard(parts: parts)
                        if let lead = item.lead { DayLeadCard(lead: lead, low: item.spreadLow, high: item.spreadHigh) }
                    }
                    if let date = Fmt.parse(dayId) { GlossaryNotesView(day: date) }
                    if let ens = day?.ecmwfEns { ensembleCard(ens) }
                    if let models = day?.models, !models.isEmpty { modelsCard(models) }
                    hourly
                }
                .padding(16)
            }
            // a new day starts at the top
            .id(dayId)
            .safeAreaInset(edge: .bottom) { neighbours }
            .sharedChartCursor()
            .screenBackground()
            .navigationTitle(shortTitle)
            .navigationBarTitleDisplayMode(.inline)
            .task(id: "\(dayId) \(model.forecastStand.timeIntervalSince1970)") { picture = renderPicture() }
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    if let picture {
                        ShareLink(item: picture, preview: SharePreview("Wetter am \(title)", image: picture)) {
                            Image(systemName: "square.and.arrow.up")
                        }
                        .accessibilityLabel("Tag als Bild teilen")
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Fertig") { dismiss() }
                }
            }
        }
    }

    private var parts: [DayPart] {
        guard let day = Fmt.parse(dayId) else { return [] }
        return WeatherDerived.dayParts(model.hours, day: day, reference: model.reference)
    }

    private var neighbours: some View {
        let days = model.days
        let index = days.firstIndex { $0.id == dayId }
        let before = index.flatMap { $0 > 0 ? days[$0 - 1] : nil }
        let after = index.flatMap { $0 + 1 < days.count ? days[$0 + 1] : nil }
        return HStack {
            if let before { neighbour(before, icon: "chevron.left", leading: true) }
            Spacer(minLength: 12)
            if let after { neighbour(after, icon: "chevron.right", leading: false) }
        }
        .padding(.horizontal, 16)
        .padding(.top, 22)
        .padding(.bottom, 8)
        // the text fades out behind the buttons
        .background(alignment: .bottom) {
            LinearGradient(
                colors: [BackgroundGradient.bottom(night: night).opacity(0), BackgroundGradient.bottom(night: night)],
                startPoint: .top,
                endPoint: .center
            )
            .ignoresSafeArea(edges: .bottom)
            .allowsHitTesting(false)
        }
    }

    private func neighbour(_ day: DayItem, icon: String, leading: Bool) -> some View {
        Button {
            dayId = day.id
            Haptics.selection()
        } label: {
            HStack(spacing: 6) {
                if leading { Image(systemName: icon) }
                Text(day.label)
                if !leading { Image(systemName: icon) }
            }
            .font(.subheadline.weight(.semibold))
            .padding(.horizontal, 14)
            .frame(minHeight: 44)
            .background(Capsule().fill(BackgroundGradient.top(night: night).opacity(0.92)))
            .overlay(Capsule().strokeBorder(.white.opacity(0.3)))
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(leading ? "Zum Tag davor, \(day.label)" : "Zum nächsten Tag, \(day.label)")
    }

    @MainActor
    private func renderPicture() -> Image? {
        guard let item else { return nil }
        let card = DayPicture(item: item, parts: parts, title: title, place: model.locationLabel, stand: model.forecastStand, night: night)
        let renderer = ImageRenderer(content: card)
        renderer.scale = 3
        return renderer.uiImage.map { Image(uiImage: $0) }
    }

    private var title: String {
        guard let d = Fmt.parse(dayId) else { return dayId }
        return Fmt.longDate(d)
    }

    /// "Do, 5. November": fits between the two buttons.
    private var shortTitle: String {
        guard let d = Fmt.parse(dayId), let date = title.split(separator: ",").last else { return title }
        return "\(Fmt.weekdayShort(d)),\(date)"
    }

    /// "3° wärmer als heute": the highest value next to that of the day before.
    private func change(_ item: DayItem) -> String? {
        let days = model.days
        guard !item.tendency, let i = days.firstIndex(where: { $0.id == item.id }), i > 0,
              let high = item.tmax, let before = days[i - 1].tmax else { return nil }
        // the difference of the shown numbers
        let step = Int(high.rounded()) - Int(before.rounded())
        let day = i == 1 && days[0].label == "Heute" ? "heute" : "am Tag davor"
        if step == 0 { return "So warm wie \(day)" }
        return "\(abs(step))° \(step > 0 ? "wärmer" : "kälter") als \(day)"
    }

    private func header(_ item: DayItem) -> some View {
        HStack(spacing: 14) {
            Image(systemName: item.symbol)
                .symbolRenderingMode(.multicolor)
                .font(.system(size: 44))
            VStack(alignment: .leading, spacing: 2) {
                Text(item.label).font(.title2.weight(.semibold))
                Text("Max \(Fmt.temp(item.tmax)) · Min \(Fmt.temp(item.tmin))")
                    .font(.headline)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                    .layoutPriority(1)
                if let text = item.lead?.wetter {
                    Text(text.prefix(1).uppercased() + text.dropFirst()).font(.subheadline)
                } else if let p = item.rainProb {
                    Text("Regen \(Fmt.percent(p))").font(.subheadline).foregroundStyle(Palette.rain)
                }
                if let step = change(item) {
                    Text(step).font(.footnote).opacity(0.85).fixedSize(horizontal: false, vertical: true)
                }
                if item.tendency {
                    Text("Nur Tendenz").font(.caption.weight(.semibold)).opacity(0.85)
                }
            }
            Spacer()
            if let level = item.confidence {
                ConfidenceBadge(level: ReportWords.confidenceLevel(level) ?? level, word: level)
            }
        }
        .card()
        .accessibilityElement(children: .combine)
    }

    private func ensembleCard(_ e: ForecastResponse.Ensemble) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            CardTitle("ECMWF-Ensemble", systemImage: "point.3.filled.connected.trianglepath.dotted")
            HStack(alignment: .top, spacing: 8) {
                Fact(label: "Höchstwert (80 % der Läufe)", value: range(e.tmaxC))
                Fact(label: "Tiefstwert (80 % der Läufe)", value: range(e.tminC))
            }
            HStack(alignment: .top, spacing: 8) {
                Fact(label: "Niederschlag Median", value: Fmt.precip(e.precipMm?[1]))
                Fact(label: "Regen ab 1 mm", value: Fmt.percent(e.rainProbPct))
                Fact(label: "Überhaupt Regen", value: Fmt.percent(e.rainAnyProbPct))
            }
        }
        .card()
    }

    private func range(_ s: Series<Double>?) -> String {
        guard let s, let lo = s[0], let hi = s[2] else { return Fmt.temp(s?[1]) }
        return "\(Fmt.temp(lo, decimals: 1)) bis \(Fmt.temp(hi, decimals: 1))"
    }

    private func modelsCard(_ models: [String: ForecastResponse.ModelDay?]) -> some View {
        let order = ["icon", "ecmwf", "gfs", "ukmo"]
        let ids = models.keys.sorted { (order.firstIndex(of: $0) ?? 9, $0) < (order.firstIndex(of: $1) ?? 9, $1) }
        return VStack(alignment: .leading, spacing: 8) {
            CardTitle("Die Modelle", systemImage: "square.stack.3d.up")
            ForEach(ids, id: \.self) { id in
                if let m = models[id] ?? nil {
                    HStack(spacing: 10) {
                        Circle().fill(Palette.model(id)).frame(width: 8, height: 8)
                        Text(ModelNames.short(id)).font(.subheadline.weight(.semibold)).frame(width: 62, alignment: .leading)
                        Image(systemName: WeatherSymbol.name(text: m.weather, night: false))
                            .symbolRenderingMode(.multicolor)
                            .frame(width: 26)
                        VStack(alignment: .leading, spacing: 0) {
                            Text("\(Fmt.temp(m.tminC)) / \(Fmt.temp(m.tmaxC))").font(.subheadline.monospacedDigit())
                            Text(m.weather ?? "").font(.caption2).opacity(0.75).lineLimit(1)
                        }
                        Spacer()
                        VStack(alignment: .trailing, spacing: 0) {
                            Text(Fmt.precip(m.precipMm)).font(.caption.monospacedDigit())
                            Text("Böen \(Fmt.wind(m.gustKmh))").font(.caption2).opacity(0.75)
                        }
                    }
                    .accessibilityElement(children: .combine)
                }
            }
        }
        .card()
    }

    @ViewBuilder
    private var hourly: some View {
        if let h = model.hours?.hours, let start = Fmt.parse(dayId) {
            // a day has 23 or 25 hours when the clocks change
            let end = Fmt.calendar.date(byAdding: .day, value: 1, to: start) ?? start.addingTimeInterval(24 * 3600)
            let times = ChartTime.dates(h.time.values.map { $0 ?? "" })
            let inDay = times.map { t -> Date? in
                guard let t, t >= start, t <= end else { return nil }
                return t
            }
            if inDay.compactMap({ $0 }).count > 2 {
                let n = h.time.count
                TimeChart(
                    title: "Temperatur Stunde für Stunde",
                    unit: "°C",
                    series: [
                        ChartSeries("Temperatur", color: Palette.warm, times: inDay, values: h.tC.expanded(n)),
                        ChartSeries("Taupunkt", color: Palette.cold, dashed: true, times: inDay, values: h.dewPointC?.expanded(n) ?? []),
                    ].filter { !$0.isEmpty },
                    domain: start...end,
                    nights: ChartTime.nights((model.hours?.sun ?? []).map { ($0.date, $0.sunrise, $0.sunset) }, within: start...end),
                    minSpan: 4
                )
                TimeChart(
                    title: "Niederschlag",
                    unit: "mm je Stunde",
                    series: [ChartSeries("Niederschlag", color: Palette.rain, style: .bars, times: inDay, values: h.precipMm.expanded(n))],
                    domain: start...end,
                    zeroBased: true,
                    minSpan: 1,
                    decimals: 1,
                    zeroText: "kein Niederschlag im Zeitraum"
                )
                let clouds = h.cloudPct?.expanded(n) ?? []
                if clouds.contains(where: { $0 != nil }) {
                    TimeChart(
                        title: "Bewölkung",
                        unit: "%",
                        series: [ChartSeries("Bewölkung", color: Color.white.opacity(0.85), style: .area, times: inDay, values: clouds)],
                        domain: start...end,
                        zeroBased: true,
                        minSpan: 100
                    )
                }
            }
        }
    }
}

/// The leading values of the day with where they come from: spread, rain, gusts, sun, and for today
/// what was already measured.
struct DayLeadCard: View {
    let lead: HoursResponse.LeadDay
    /// The same range as the pale bar in the list of days: it includes what was measured today.
    let low: Double?
    let high: Double?

    private struct Row: Identifiable {
        let id: String
        let icon: String
        let value: String
        let note: String?
    }

    private var rows: [Row] {
        var out: [Row] = []
        if let m = lead.gemessen, let lo = m.minC, let hi = m.maxC {
            let until = Fmt.parse(m.bis).map { " bis \(Fmt.time($0)) Uhr" } ?? ""
            out.append(Row(
                id: "gemessen", icon: "thermometer.medium",
                value: "Schon gemessen: \(Fmt.temp(lo, decimals: 1)) bis \(Fmt.temp(hi, decimals: 1))",
                note: "DWD-Station \(m.station ?? "")\(until)"
            ))
        }
        if let from = lead.spanneC?.first ?? nil, let to = lead.spanneC?.last ?? nil {
            let lo = min(from, low ?? from)
            let hi = max(to, high ?? to)
            let wider = Fmt.temp(lo) != Fmt.temp(from) || Fmt.temp(hi) != Fmt.temp(to)
            out.append(Row(
                id: "spanne", icon: "arrow.up.and.down",
                value: "Möglich: \(Fmt.temp(lo)) bis \(Fmt.temp(hi))",
                note: "Spanne der Modelle und von 8 aus 10 Ensemble-Läufen" + (wider && lead.gemessen != nil ? ", erweitert um das schon Gemessene" : "")
            ))
        }
        if let p = lead.regenPct {
            let amount = lead.regenMm.map { $0 >= 0.1 ? ", etwa \(Fmt.precip($0))" : "" } ?? ""
            var note = "Chance auf mindestens 1 mm" + (lead.regenQuelle.map { " (\($0))" } ?? "")
            if let other = lead.regenVergleichPct {
                note += ", zum Vergleich \(Fmt.percent(other))" + (lead.regenVergleichQuelle.map { " (\($0))" } ?? "")
            }
            out.append(Row(id: "regen", icon: "cloud.rain", value: "Regen \(Fmt.percent(p))\(amount)", note: note))
        } else if let mm = lead.regenMm {
            // the last days: an amount of the models, but no ensemble that could give a chance
            let source = lead.regenQuelle.map { " (\($0))" } ?? ""
            out.append(Row(
                id: "regen", icon: "cloud.rain",
                value: mm >= 0.1 ? "Regen etwa \(Fmt.precip(mm))" : "Kein Regen zu erwarten",
                note: "Für diesen Tag gibt es nur eine Menge, keine Regenwahrscheinlichkeit" + source
            ))
        }
        if let gust = lead.boeenKmh {
            var note: String?
            if let top = lead.boeenMaxKmh, top > gust {
                note = "Das stärkste Modell rechnet mit \(Fmt.wind(top))" + (lead.boeenMaxModell.map { " (\($0))" } ?? "")
            }
            out.append(Row(id: "boeen", icon: "wind", value: "Böen bis \(Fmt.wind(gust))", note: note))
        }
        if let sun = lead.sonneH {
            out.append(Row(id: "sonne", icon: "sun.max", value: "Sonne \(Fmt.value(sun, 1, "Stunden"))", note: nil))
        }
        return out
    }

    private var remark: String? {
        var parts: [String] = []
        if let from = Fmt.parse(lead.ab) { parts.append("Regen, Böen und Himmel gelten ab \(Fmt.time(from)) Uhr.") }
        if let only = lead.nurModell { parts.append("So weit rechnet nur \(only).") }
        return parts.isEmpty ? nil : parts.joined(separator: " ")
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            ForEach(rows) { row in
                HStack(alignment: .top, spacing: 10) {
                    Image(systemName: row.icon).font(.callout).frame(width: 24).opacity(0.9)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(row.value).font(.callout.weight(.semibold))
                        if let note = row.note { Text(note).font(.caption).opacity(0.8) }
                    }
                    .fixedSize(horizontal: false, vertical: true)
                }
                .accessibilityElement(children: .combine)
            }
            if let remark { Text(remark).font(.caption).opacity(0.8).fixedSize(horizontal: false, vertical: true) }
        }
        .card()
    }
}

/// One day as a picture: made for sending to somebody without the app.
struct DayPicture: View {
    let item: DayItem
    let parts: [DayPart]
    let title: String
    let place: String
    /// When the server gave the values (the picture may be sent from a stored answer).
    let stand: Date
    let night: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.title3.weight(.semibold))
                Text(place).font(.subheadline).opacity(0.85)
            }
            HStack(spacing: 16) {
                Image(systemName: item.symbol)
                    .symbolRenderingMode(.multicolor)
                    .font(.system(size: 54))
                VStack(alignment: .leading, spacing: 2) {
                    Text("\(Fmt.temp(item.tmin)) bis \(Fmt.temp(item.tmax))").font(.largeTitle.weight(.semibold))
                    if let sky = item.lead?.wetter {
                        Text(sky.prefix(1).uppercased() + sky.dropFirst()).font(.headline)
                    }
                }
            }
            if !parts.isEmpty { DayPartsRow(parts: parts) }
            VStack(alignment: .leading, spacing: 4) {
                if let rain = item.rainWords { Label(rain, systemImage: "cloud.rain") }
                if let gust = item.gust { Label("Böen bis \(Fmt.wind(gust))", systemImage: "wind") }
                if item.tendency { Label("Nur Tendenz", systemImage: "questionmark.circle") }
            }
            .font(.subheadline.weight(.medium))
            Text("Stand \(Fmt.dayMonth(stand)) \(Fmt.time(stand)) Uhr · Daten: DWD, Open-Meteo.com (CC BY 4.0)")
                .font(.caption2)
                .opacity(0.8)
        }
        .foregroundStyle(.white)
        .padding(20)
        .frame(width: 360, alignment: .leading)
        .background(BackgroundGradient(night: night))
        .environment(\.locale, Fmt.locale)
    }
}
