import SwiftUI

/// "Lauf für Lauf": do the models change their mind from run to run? Below it the AI model of the
/// ECMWF next to the classic one.
struct RunsScreen: View {
    @StateObject private var runs = Loader<RunsResponse>()
    @StateObject private var ai = Loader<AIModelResponse>()
    @StateObject private var models = Loader<ModelHoursResponse>()
    @State private var quantity: RunQuantity = LaunchArgs.option.flatMap(RunQuantity.init(rawValue:)) ?? .regen

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    Picker("Größe", selection: $quantity) {
                        ForEach(RunQuantity.allCases) { q in
                            Text(q.label).tag(q)
                        }
                    }
                    .pickerStyle(.segmented)
                    if runs.fromCache { OfflineBanner(date: runs.date) }
                    runCards
                    if let data = ai.value {
                        AIModelCards(data: data, classic: models.value).id("ki")
                    }
                    SourceProblemsView((runs.value?.sourceErrors ?? []) + (ai.value?.sourceErrors ?? []))
                    StandFooter(date: runs.date, fromCache: runs.fromCache, sources: "Wetterdaten: Open-Meteo.com (CC BY 4.0) · Modelle: ECMWF, NOAA GFS, DWD ICON")
                }
                .padding(16)
            }
            .refreshable {
                Haptics.armRefresh()
                await runs.load(quantity.endpoint)
                await ai.reload()
            }
            .task {
                async let a: Void = ai.loadIfNeeded(.aiModel, maxAge: 3600)
                async let b: Void = models.loadIfNeeded(.modelHours, maxAge: 1800)
                _ = await (a, b)
                if ProcessInfo.processInfo.arguments.contains("-scrollBottom") {
                    try? await Task.sleep(nanoseconds: 400_000_000)
                    proxy.scrollTo("ki", anchor: .top)
                }
            }
        }
        .task(id: quantity) { await runs.loadIfNeeded(quantity.endpoint, maxAge: 1800) }
        .screenBackground()
        .navigationTitle("Lauf für Lauf")
        .navigationBarTitleDisplayMode(.inline)
    }

    /// The answer names its quantity: values of the last choice never stand under the new one.
    @ViewBuilder
    private var runCards: some View {
        if let data = runs.value, data.groesse == quantity.rawValue {
            if let satz = data.satz, !satz.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    CardTitle("Größte Änderung", systemImage: "arrow.triangle.swap", info: "laufsprung")
                    Text(Fmt.keepUnits(satz)).font(.body.weight(.semibold)).fixedSize(horizontal: false, vertical: true)
                }
                .card()
            }
            ForEach(data.modelle) { model in
                RunTableCard(data: data, model: model, quantity: quantity)
            }
            Text("\(quantity.legend). Links der Start des Laufs (Uhrzeit in UTC), der neueste oben. Ändert ein Modell seine Zahl von Lauf zu Lauf stark, ist der Tag noch offen.")
                .font(.caption)
                .opacity(0.85)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 4)
        } else if let error = runs.error {
            StateMessage(kind: .error, text: error) { await runs.load(quantity.endpoint) }.card()
        } else {
            StateMessage(kind: .loading).card()
        }
    }
}

/// One model: days across, its last five runs down, the newest on top; the largest jump is framed.
struct RunTableCard: View {
    let data: RunsResponse
    let model: RunsResponse.Model
    let quantity: RunQuantity

    private struct DayHead: Identifiable {
        let id: String
        let weekday: String
        let day: String
    }

    private var heads: [DayHead] {
        data.tage.map { text -> DayHead in
            guard let date = Fmt.parse(text) else { return DayHead(id: text, weekday: "", day: "–") }
            return DayHead(id: text, weekday: Fmt.weekdayShort(date), day: "\(Fmt.calendar.component(.day, from: date)).")
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Circle().fill(Palette.model(model.id)).frame(width: 10, height: 10)
                Text(model.label).font(.subheadline.weight(.semibold))
            }
            .accessibilityAddTraits(.isHeader)
            Grid(horizontalSpacing: 2, verticalSpacing: 2) {
                headRow
                ForEach(Array(model.laeufe.enumerated()), id: \.element.id) { k, run in
                    runRow(run, number: k)
                }
            }
        }
        .dynamicTypeSize(...DynamicTypeSize.xLarge)
        .card()
    }

    private var headRow: some View {
        GridRow {
            Text("Lauf")
                .font(.system(size: 11))
                .frame(width: 42, alignment: .leading)
            ForEach(heads) { head in
                VStack(spacing: 0) {
                    Text(head.weekday)
                    Text(head.day)
                }
                .font(.system(size: 11, weight: .medium))
                .frame(maxWidth: .infinity)
            }
        }
        .opacity(0.85)
        .accessibilityHidden(true)
    }

    private func runRow(_ run: RunsResponse.Run, number: Int) -> some View {
        GridRow {
            Text(run.label)
                .font(.system(size: 12, weight: number == 0 ? .bold : .regular).monospacedDigit())
                .frame(width: 42, alignment: .leading)
                .accessibilityLabel("Lauf \(run.label) UTC: \(spoken(run))")
            ForEach(Array(data.tage.enumerated()), id: \.offset) { i, day in
                cell(run.werte.indices.contains(i) ? run.werte[i] : nil, framed: data.inJump(model: model.id, run: number, day: day))
            }
        }
    }

    private func cell(_ value: Double?, framed: Bool) -> some View {
        Text(quantity.cell(value))
            .font(.system(size: 12, weight: framed ? .bold : .medium).monospacedDigit())
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            .frame(maxWidth: .infinity, minHeight: 26)
            .background(RoundedRectangle(cornerRadius: 4).fill(tint(value)))
            .overlay {
                if framed { RoundedRectangle(cornerRadius: 4).stroke(.white, lineWidth: 2) }
            }
            .accessibilityHidden(true)
    }

    private func spoken(_ run: RunsResponse.Run) -> String {
        var parts: [String] = []
        for (i, day) in data.tage.enumerated() {
            guard run.werte.indices.contains(i), let value = run.werte[i], let date = Fmt.parse(day) else { continue }
            parts.append("\(Fmt.weekdayShort(date)) \(Fmt.number(value, decimals: quantity == .regen ? 1 : 0))")
        }
        return parts.joined(separator: ", ") + " \(quantity.spokenUnit)"
    }

    /// The number always stands in the cell, the colour only guides the eye.
    private func tint(_ value: Double?) -> Color {
        guard let value, value.isFinite else { return .clear }
        switch quantity {
        case .regen:
            guard value >= 0.1 else { return .white.opacity(0.05) }
            return Palette.rainStrong.opacity(0.25 + 0.6 * min(1, value / 25).squareRoot())
        case .boeen:
            guard value >= 30 else { return .white.opacity(0.05) }
            return Color(red: 0.85, green: 0.35, blue: 0.15).opacity(0.25 + 0.6 * min(1, (value - 30) / 50))
        case .tmax, .tmin:
            // blue at -10, green around 10, red at 35 degrees
            let t = min(max((value + 10) / 45, 0), 1)
            return Color(hue: 0.62 * (1 - t), saturation: 0.75, brightness: 0.75).opacity(0.6)
        }
    }
}

/// The AI model of the ECMWF: its temperature next to the classic model, and the values per day.
struct AIModelCards: View {
    let data: AIModelResponse
    let classic: ModelHoursResponse?

    private var domain: ClosedRange<Date>? {
        let dates = ChartTime.dates(data.stunden?.zeit ?? []).compactMap { $0 }
        guard let first = dates.first, let last = dates.last, last > first else { return nil }
        return first...last
    }

    private var temperature: [ChartSeries] {
        var out: [ChartSeries] = []
        if let hours = data.stunden, let values = hours.tC {
            out.append(ChartSeries("KI (AIFS)", color: Palette.model("aifs"), times: ChartTime.dates(hours.zeit), values: values.expanded(hours.zeit.count)))
        }
        if let classic, let values = classic.models["ecmwf"]?.tC, let domain {
            // only the hours of the AI model: the axis ends there
            let times = ChartTime.dates(classic.time).map { date -> Date? in
                guard let date, domain.contains(date) else { return nil }
                return date
            }
            out.append(ChartSeries("ECMWF", color: Palette.model("ecmwf"), dashed: true, times: times, values: values.expanded(classic.time.count)))
        }
        return out
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 8) {
                CardTitle("Das KI-Modell", systemImage: "cpu", trailing: runText, info: "ki_modell")
                Text("Es rechnet keine Physik, sondern hat aus Jahrzehnten von Wetterdaten gelernt. Liegt es nah am klassischen Modell, spricht das für die Vorhersage.")
                    .font(.footnote)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .card()
            if let domain {
                TimeChart(
                    title: "Temperatur: KI und ECMWF",
                    subtitle: "Die KI rechnet in Schritten von 6 Stunden, dazwischen ist geglättet.",
                    unit: "°C",
                    series: temperature,
                    domain: domain,
                    minSpan: 4,
                    height: 180
                )
            }
            AIModelTable(data: data, classic: classic)
        }
    }

    private var runText: String? {
        guard let run = data.lauf, run.count >= 13, let day = Fmt.parse(String(run.prefix(10))) else { return nil }
        return "Lauf \(Fmt.weekdayShort(day)) \(run.dropFirst(11).prefix(2)) UTC"
    }
}

/// Lowest and highest temperature and rain per day, AI and classic model side by side.
struct AIModelTable: View {
    let data: AIModelResponse
    let classic: ModelHoursResponse?

    private func classicDay(_ date: String) -> ModelHoursResponse.Day? {
        classic?.days?["ecmwf"]?.first { $0.date == date }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            CardTitle("Tag für Tag", systemImage: "tablecells")
            Grid(alignment: .trailing, horizontalSpacing: 10, verticalSpacing: 7) {
                GridRow {
                    Text("Tag")
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .gridColumnAlignment(.leading)
                    // empty cells instead of cells over two columns, those kept the table narrow
                    Text("").accessibilityHidden(true)
                    Text("KI").foregroundStyle(Palette.model("aifs"))
                    Text("").accessibilityHidden(true)
                    Text("ECMWF").foregroundStyle(Palette.model("ecmwf"))
                }
                .font(.caption.weight(.semibold))
                ForEach(data.tage, id: \.datum) { day in
                    row(day)
                }
            }
            .dynamicTypeSize(...DynamicTypeSize.xxLarge)
            Text("Tiefst- und Höchstwert, daneben der Regen am Tag. Böen liefert das KI-Modell nicht.")
                .font(.caption)
                .opacity(0.8)
        }
        .card()
    }

    private func row(_ day: AIModelResponse.Day) -> some View {
        let other = classicDay(day.datum)
        return GridRow {
            Text(label(day.datum)).fontWeight(.semibold)
            Text(range(day.tminC, day.tmaxC))
            Text(Fmt.precip(day.regenMm)).foregroundStyle(Palette.rain)
            Text(range(other?.tminC, other?.tmaxC))
            Text(Fmt.precip(other?.precipMm)).foregroundStyle(Palette.rain)
        }
        .font(.footnote.monospacedDigit())
        .lineLimit(1)
        .minimumScaleFactor(0.75)
    }

    private func label(_ text: String) -> String {
        guard let date = Fmt.parse(text) else { return text }
        return "\(Fmt.weekdayShort(date)) \(Fmt.dayMonth(date))"
    }

    private func range(_ low: Double?, _ high: Double?) -> String {
        if low == nil && high == nil { return "–" }
        return "\(Fmt.temp(low)) / \(Fmt.temp(high))"
    }
}

/// Model comparison: the way to "Lauf für Lauf" and the AI model.
struct RunsLinkRow: View {
    var body: some View {
        NavigationLink(value: MoreDestination.laeufe) {
            HStack(spacing: 12) {
                Image(systemName: MoreDestination.laeufe.systemImage).font(.title3)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Lauf für Lauf").font(.subheadline.weight(.semibold))
                    Text("Ändern die Modelle ihre Meinung? Dazu das KI-Modell").font(.footnote)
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
