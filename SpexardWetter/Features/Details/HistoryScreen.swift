import Charts
import SwiftUI

/// The past at the location: the own garden sensor and the DWD stations per day, week, month or
/// year, with records, the normal 1991–2020 and garden minus station.
struct HistoryScreen: View {
    @StateObject private var loader = Loader<HistoryResponse>()
    @AppStorage("historieZeitraum") private var unit: HistoryUnit = LaunchArgs.option.flatMap(HistoryUnit.init(rawValue:)) ?? .tage

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                ClimateLinkRow()
                Picker("Zeitraum", selection: $unit) {
                    ForEach(HistoryUnit.allCases) { u in
                        Text(u.label).tag(u)
                    }
                }
                .pickerStyle(.segmented)

                if loader.fromCache { OfflineBanner(date: loader.date, problem: loader.problem) }
                if let data = loader.value {
                    HistoryContent(data: data, unit: HistoryUnit(rawValue: data.zeitraum ?? "") ?? unit)
                        .opacity(loader.loading ? 0.6 : 1)
                } else if let error = loader.error {
                    StateMessage(kind: .error, text: error) { await loader.reload() }.card()
                } else {
                    StateMessage(kind: .loading).card()
                }
                StandFooter(
                    date: loader.date,
                    fromCache: loader.fromCache,
                    sources: "Garten: eigener Außensensor (Home Assistant) · Stationen: Deutscher Wetterdienst (KL-Tageswerte) · Normal 1991–2020: ERA5"
                )
            }
            .padding(16)
        }
        .screenshotAtBottom()
        .refreshable {
            Haptics.armRefresh()
            await loader.load(unit.endpoint)
        }
        .task(id: unit) { await loader.loadIfNeeded(unit.endpoint, maxAge: 600) }
        .reloadOnReturn { await loader.loadIfNeeded(unit.endpoint, maxAge: 600) }
        .screenBackground()
        .navigationTitle("Historie")
        .navigationBarTitleDisplayMode(.inline)
    }
}

struct HistoryContent: View {
    let data: HistoryResponse
    let unit: HistoryUnit

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if let garden = data.garten {
                gardenSection(garden)
            } else {
                StateMessage(kind: .empty, text: "Der Gartensensor ist am Server nicht eingerichtet.").card()
            }
            if let station = data.station {
                stationSection(station)
            }
            if let rows = data.vergleich, !rows.isEmpty {
                ComparisonCard(rows: rows, unit: unit, stationName: mainStation?.name)
            }
            ForEach(data.sourceErrors ?? [], id: \.self) { problem in
                Label("\(problem.source ?? "Quelle"): \(problem.message ?? "nicht erreichbar")", systemImage: "exclamationmark.circle")
                    .font(.caption)
                    .opacity(0.8)
            }
        }
    }

    /// The station of the temperatures (first one whose values include `tmax`).
    private var mainStation: HistoryResponse.Station? {
        data.station?.stationen?.first { $0.werte?.contains("tmax") == true }
    }

    // MARK: garden

    @ViewBuilder
    private func gardenSection(_ g: HistoryResponse.Garden) -> some View {
        if let today = g.heute {
            VStack(alignment: .leading, spacing: 8) {
                CardTitle("Heute bisher im Garten", systemImage: "thermometer.medium", trailing: today.stunden.map { "\($0) Stunden mit Daten" })
                HStack(alignment: .top, spacing: 8) {
                    Fact(label: "Tiefstwert", value: HistoryWords.valueAt(today.tminC, today.tminZeit, exact: nil, unit: .tage))
                    Fact(label: "Höchstwert", value: HistoryWords.valueAt(today.tmaxC, today.tmaxZeit, exact: nil, unit: .tage))
                }
                .opacity(today.unplausibel == true ? 0.7 : 1)
                if today.unplausibel == true {
                    HistoryNotCounted(text: "Zählt nicht mit: Der Sensor war heute wohl zeitweise nicht draußen. Seine Werte passen nicht zu den Stationen ringsum.")
                }
                // only notes on today (a frost forecast for another day does not belong to today's values)
                GlossaryNotesView(["frost", "bodenfrost"], day: Fmt.parse(today.datum) ?? Date())
            }
            .card()
        }
        if let sensor = g.sensor, sensor.silent, let text = sensor.text, !text.isEmpty {
            HistoryNotCounted(text: text, systemImage: "sensor").card()
        }
        if let satz = g.satz, !satz.isEmpty {
            HStack(alignment: .top, spacing: 4) {
                Text(satz).font(.callout).fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                InfoButton("anomalie")
            }
            .card()
        }
        let periods = g.perioden ?? []
        if periods.isEmpty {
            StateMessage(kind: .empty, text: "Noch keine Tage vom Gartensensor.").card()
        } else {
            VStack(alignment: .leading, spacing: 8) {
                CardTitle(g.name ?? "Garten", systemImage: "leaf", trailing: g.seit.flatMap { Fmt.parse($0) }.map { "seit \(Fmt.dayMonth($0))" }, info: "tagesmittel")
                HistoryRangeChart(
                    // days with implausible values stay in the list (marked), not in the chart
                    bars: periods.filter { $0.unplausibel != true }.compactMap { p in
                        HistoryRangeChart.Bar(id: p.key, von: p.von, low: p.tminC, high: p.tmaxC, mean: p.tmittelC, normal: p.normal, partial: p.vollstaendig == false)
                    },
                    unit: unit
                )
                HistoryLegend()
                PeriodList(count: periods.count) { limit in
                    ForEach(Array(periods.reversed().prefix(limit))) { p in
                        HistoryPeriodRow(
                            label: p.label ?? p.key,
                            badge: gardenBadge(p),
                            low: HistoryWords.valueAt(p.tminC, p.tminZeit, exact: p.tminGenau, unit: unit),
                            high: HistoryWords.valueAt(p.tmaxC, p.tmaxZeit, exact: p.tmaxGenau, unit: unit),
                            mean: p.tmittelC,
                            deviation: p.abweichungK,
                            facts: gardenFacts(p)
                        )
                        .opacity(p.unplausibel == true ? 0.7 : 1)
                        Divider().overlay(.white.opacity(0.15))
                    }
                }
                Text("Mittel, Kenntage und Abweichung nur aus vollständigen Tagen (ab 20 Stunden mit Daten); der laufende Tag zählt erst, wenn er vorbei ist.")
                    .font(.caption2)
                    .opacity(0.7)
                KenntageChips()
            }
            .card()
        }
        if let r = g.rekorde {
            GardenRecordsCard(records: r)
        }
    }

    private func gardenFacts(_ p: HistoryResponse.GardenPeriod) -> [String] {
        var out = HistoryWords.kenntage(p.kenntage)
        if let n = p.tageUnplausibel, n > 0 {
            out.append(n == 1 ? "1 Tag zählt nicht mit (Sensor nicht draußen)" : "\(n) Tage zählen nicht mit (Sensor nicht draußen)")
        }
        return out
    }

    private func gardenBadge(_ p: HistoryResponse.GardenPeriod) -> String? {
        if p.unplausibel == true { return "zählt nicht mit" }
        if p.heute == true { return "heute bisher" }
        if unit == .tage {
            if p.stunden == 0 { return "keine Daten" }
            return p.vollstaendig == false ? "lückenhaft (\(p.stunden ?? 0) h)" : nil
        }
        guard let days = p.tage else { return nil }
        let complete = p.tageVollstaendig ?? 0
        return p.vollstaendig == true ? nil : "\(complete) von \(days) Tagen"
    }

    // MARK: station

    @ViewBuilder
    private func stationSection(_ s: HistoryResponse.StationBlock) -> some View {
        let periods = s.perioden ?? []
        if !periods.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                CardTitle("DWD-Station", systemImage: "building.columns", trailing: s.seit.flatMap { Fmt.parse($0) }.map { "seit \(HistoryWords.date($0))" }, info: "klimanormal")
                if let station = mainStation {
                    Text(HistoryWords.station(station)).font(.footnote).opacity(0.9)
                }
                HistoryRangeChart(
                    bars: periods.compactMap { p in
                        HistoryRangeChart.Bar(id: p.key, von: p.von, low: p.tminC, high: p.tmaxC, mean: p.tmittelC, normal: p.normal, partial: false)
                    },
                    unit: unit
                )
                HistoryLegend()
                if periods.contains(where: { $0.niederschlagMm != nil }) {
                    HistoryRainChart(periods: periods, unit: unit)
                }
                PeriodList(count: periods.count) { limit in
                    ForEach(Array(periods.reversed().prefix(limit))) { p in
                        HistoryPeriodRow(
                            label: p.label ?? p.key,
                            badge: p.umfang,
                            low: HistoryWords.valueOn(p.tminC, p.tminDatum, unit: unit),
                            high: HistoryWords.valueOn(p.tmaxC, p.tmaxDatum, unit: unit),
                            mean: p.tmittelC,
                            deviation: p.abweichungK,
                            facts: HistoryWords.stationFacts(p, unit: unit)
                        )
                        Divider().overlay(.white.opacity(0.15))
                    }
                }
                if let note = s.hinweis, !note.isEmpty {
                    Text(note).font(.caption2).opacity(0.7)
                }
                if let others = otherStations(s), !others.isEmpty {
                    Text(others).font(.caption2).opacity(0.7)
                }
            }
            .card()
        }
        if let r = s.rekorde {
            StationRecordsCard(records: r)
        }
        StationContextCard(station: s)
    }

    private func otherStations(_ s: HistoryResponse.StationBlock) -> String? {
        let main = mainStation?.id
        let parts = (s.stationen ?? []).filter { $0.id != main }.map { st -> String in
            "\(st.name ?? st.id) (\(HistoryWords.stationRole(st)))"
        }
        guard !parts.isEmpty else { return nil }
        var text = "Außerdem: " + parts.joined(separator: ", ")
        if let n = s.ersatzTage?.days, n > 0 { text += " · an bis zu \(n) Tagen Ersatzwerte" }
        return text
    }
}

// MARK: - pieces

/// Why values of the garden sensor are not counted, or that the sensor is silent.
struct HistoryNotCounted: View {
    let text: String
    var systemImage = "exclamationmark.triangle"

    var body: some View {
        Label {
            Text(text).fixedSize(horizontal: false, vertical: true)
        } icon: {
            Image(systemName: systemImage).foregroundStyle(Palette.sun)
        }
        .font(.footnote)
        .accessibilityElement(children: .combine)
    }
}

/// The DWD climatological days, each opening its glossary text.
struct KenntageChips: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Kenntage nach DWD").font(.caption2.weight(.semibold)).opacity(0.75)
            ScrollView(.horizontal) {
                HStack(spacing: 6) {
                    InfoChip("frosttag", label: "Frosttag")
                    InfoChip("eistag", label: "Eistag")
                    InfoChip("sommertag", label: "Sommertag")
                    InfoChip("heisser_tag", label: "Heißer Tag")
                    InfoChip("tropennacht", label: "Tropennacht")
                }
            }
            .scrollIndicators(.hidden)
        }
    }
}

/// The newest rows of a period list; "Alle anzeigen" shows the rest.
struct PeriodList<Content: View>: View {
    let count: Int
    @ViewBuilder let content: (Int) -> Content
    @State private var expanded = false

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            content(expanded ? count : min(count, 7))
            if count > 7 {
                Button(expanded ? "Weniger anzeigen" : "Alle \(count) anzeigen") {
                    withAnimation(.snappy) { expanded.toggle() }
                }
                .font(.footnote.weight(.semibold))
                .buttonStyle(.plain)
                .opacity(0.85)
            }
        }
    }
}

/// One period: lowest and highest value, mean, deviation from the normal, Kenntage.
struct HistoryPeriodRow: View {
    let label: String
    let badge: String?
    let low: String
    let high: String
    let mean: Double?
    let deviation: Double?
    let facts: [String]

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(label).font(.subheadline.weight(.semibold))
                if let badge {
                    Text(badge)
                        .font(.caption2.weight(.semibold))
                        .padding(.horizontal, 6)
                        .padding(.vertical, 1)
                        .background(Capsule().fill(.white.opacity(0.16)))
                }
                Spacer(minLength: 4)
                if let mean {
                    Text("Ø " + Fmt.temp(mean, decimals: 1)).font(.subheadline.monospacedDigit())
                }
                if let deviation {
                    Text(HistoryWords.signed(deviation) + " K")
                        .font(.caption.weight(.semibold).monospacedDigit())
                        .foregroundStyle(HistoryWords.deviationColor(deviation))
                        .frame(minWidth: 50, alignment: .trailing)
                }
            }
            HStack(spacing: 12) {
                Label(low, systemImage: "arrow.down").foregroundStyle(Palette.cold)
                Label(high, systemImage: "arrow.up").foregroundStyle(Palette.warm)
            }
            .font(.footnote.monospacedDigit())
            .labelStyle(TightLabel())
            if !facts.isEmpty {
                Text(facts.joined(separator: " · ")).font(.caption).opacity(0.8)
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(accessibilityText)
    }

    private var accessibilityText: String {
        var parts = [label]
        if let badge { parts.append(badge) }
        parts.append("Tiefstwert \(low)")
        parts.append("Höchstwert \(high)")
        if let mean { parts.append("Mittel \(Fmt.temp(mean, decimals: 1))") }
        if let deviation { parts.append("\(HistoryWords.signed(deviation)) Kelvin zum Normal") }
        return (parts + facts).joined(separator: ", ")
    }
}

struct TightLabel: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 3) {
            configuration.icon.font(.caption2.weight(.bold))
            configuration.title
        }
    }
}

/// Lowest to highest value per period as a bar, the normal range behind it.
struct HistoryRangeChart: View {
    struct Bar: Identifiable {
        let id: String
        let date: Date
        /// First day of the period (the axis label sits in the middle of the period).
        let start: Date
        let low: Double
        let high: Double
        let mean: Double?
        let normalLow: Double?
        let normalHigh: Double?
        let partial: Bool

        init?(id: String, von: String?, low: Double?, high: Double?, mean: Double?, normal: HistoryResponse.Normal?, partial: Bool) {
            // noon, so that the calendar of any time zone puts the bar into the right day
            guard let start = Fmt.parse(von), let low, let high else { return nil }
            self.id = id
            date = start.addingTimeInterval(12 * 3600)
            self.start = start
            self.low = low
            self.high = high
            self.mean = mean
            normalLow = normal?.tminC
            normalHigh = normal?.tmaxC
            self.partial = partial
        }
    }

    let bars: [Bar]
    let unit: HistoryUnit

    private var yDomain: ClosedRange<Double> {
        let values = bars.flatMap { [$0.low, $0.high, $0.normalLow, $0.normalHigh].compactMap { $0 } }
        let lo = (values.min() ?? 0) - 1
        let hi = (values.max() ?? 1) + 1
        return lo...max(hi, lo + 4)
    }

    /// Few periods (two months, three years) get slim fixed bars instead of half the chart each.
    private var barWidth: MarkDimension { bars.count <= 4 ? .fixed(24) : .ratio(0.5) }
    private var normalWidth: MarkDimension { bars.count <= 4 ? .fixed(46) : .ratio(0.92) }

    var body: some View {
        if bars.isEmpty {
            EmptyView()
        } else {
            Chart {
                ForEach(bars) { b in
                    if let nl = b.normalLow, let nh = b.normalHigh {
                        BarMark(
                            x: .value("Zeitraum", b.date, unit: unit.calendarComponent),
                            yStart: .value("Normal Tiefstwert", nl),
                            yEnd: .value("Normal Höchstwert", nh),
                            width: normalWidth
                        )
                        .foregroundStyle(.white.opacity(0.13))
                    }
                    BarMark(
                        x: .value("Zeitraum", b.date, unit: unit.calendarComponent),
                        yStart: .value("Tiefstwert", b.low),
                        yEnd: .value("Höchstwert", max(b.high, b.low + 0.2)),
                        width: barWidth
                    )
                    // cold at the bottom, warm at the top, like the day bars of the forecast
                    .foregroundStyle(
                        LinearGradient(colors: [TempBar.color(b.low), TempBar.color(b.high)], startPoint: .bottom, endPoint: .top)
                    )
                    .opacity(b.partial ? 0.5 : 1)
                    .cornerRadius(3)
                }
                RuleMark(y: .value("Null", 0.0))
                    .foregroundStyle(.white.opacity(yDomain.contains(0) ? 0.35 : 0))
                    .lineStyle(StrokeStyle(lineWidth: 1, dash: [3, 3]))
            }
            .environment(\.calendar, Fmt.calendar)
            .chartYScale(domain: yDomain)
            .chartXAxis {
                AxisMarks(values: HistoryWords.axisDates(bars.map(\.start), unit: unit)) { value in
                    AxisValueLabel(anchor: .top) {
                        if let d = value.as(Date.self) {
                            Text(HistoryWords.axisLabel(d, unit: unit)).foregroundStyle(.white.opacity(0.75))
                        }
                    }
                }
            }
            .chartYAxis {
                AxisMarks(position: .leading, values: .automatic(desiredCount: 4)) { value in
                    AxisGridLine().foregroundStyle(.white.opacity(0.12))
                    AxisValueLabel {
                        if let v = value.as(Double.self) {
                            Text(Fmt.temp(v)).foregroundStyle(.white.opacity(0.75))
                        }
                    }
                }
            }
            .chartFinger(bars.map { HistoryWords.middle($0.date, unit: unit) }) { date in
                guard let b = bars.first(where: { HistoryWords.middle($0.date, unit: unit) == date }) else { return "" }
                var text = "\(HistoryWords.periodName(b.start, unit: unit)): \(Fmt.temp(b.low, decimals: 1)) bis \(Fmt.temp(b.high, decimals: 1))"
                if let nl = b.normalLow, let nh = b.normalHigh { text += ", normal \(Fmt.temp(nl)) bis \(Fmt.temp(nh))" }
                return text
            }
            .frame(height: 170)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Tiefst- und Höchstwerte je \(unit.label.dropLast())")
            .accessibilityValue(summary)
        }
    }

    private var summary: String {
        guard let lo = bars.min(by: { $0.low < $1.low }), let hi = bars.max(by: { $0.high < $1.high }) else { return "" }
        return "Tiefster Wert \(Fmt.temp(lo.low, decimals: 1)), höchster Wert \(Fmt.temp(hi.high, decimals: 1))"
    }
}

struct HistoryLegend: View {
    var body: some View {
        HStack(spacing: 12) {
            HStack(spacing: 4) {
                RoundedRectangle(cornerRadius: 2)
                    .fill(LinearGradient(colors: [TempBar.color(-1), TempBar.color(10), TempBar.color(16)], startPoint: .bottom, endPoint: .top))
                    .frame(width: 6, height: 12)
                Text("Tiefst bis Höchst")
            }
            HStack(spacing: 4) {
                RoundedRectangle(cornerRadius: 2).fill(.white.opacity(0.25)).frame(width: 14, height: 12)
                Text("Normal 1991–2020")
                InfoButton("klimanormal", compact: true)
            }
        }
        .font(.caption2)
        .opacity(0.9)
    }
}

/// Precipitation per period at the station, the normal amount of the same days as a tick.
struct HistoryRainChart: View {
    let periods: [HistoryResponse.StationPeriod]
    let unit: HistoryUnit

    private struct Item: Identifiable {
        let id: String
        let date: Date
        let start: Date
        let mm: Double
        let normal: Double?
    }

    private var items: [Item] {
        periods.compactMap { p in
            guard let start = Fmt.parse(p.von), let mm = p.niederschlagMm else { return nil }
            return Item(id: p.key, date: start.addingTimeInterval(12 * 3600), start: start, mm: mm, normal: unit == .tage ? nil : p.niederschlagNormalMm)
        }
    }

    var body: some View {
        let list = items
        let few = list.count <= 4
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text("Niederschlag").font(.caption.weight(.semibold))
                Spacer()
                Text(unit == .tage ? "mm je Tag" : "mm, Strich: Normal").font(.caption2).opacity(0.7)
            }
            Chart {
                ForEach(list) { item in
                    BarMark(
                        x: .value("Zeitraum", item.date, unit: unit.calendarComponent),
                        y: .value("Niederschlag", item.mm),
                        width: few ? .fixed(24) : .ratio(0.6)
                    )
                    .foregroundStyle(Palette.rain)
                    if let normal = item.normal {
                        RectangleMark(
                            x: .value("Zeitraum", item.date, unit: unit.calendarComponent),
                            y: .value("Normal", normal),
                            width: few ? .fixed(36) : .ratio(0.8),
                            height: .fixed(2)
                        )
                        .foregroundStyle(.white.opacity(0.8))
                    }
                }
            }
            .environment(\.calendar, Fmt.calendar)
            .chartXAxis {
                AxisMarks(values: HistoryWords.axisDates(list.map(\.start), unit: unit)) { value in
                    AxisValueLabel(anchor: .top) {
                        if let d = value.as(Date.self) {
                            Text(HistoryWords.axisLabel(d, unit: unit)).foregroundStyle(.white.opacity(0.75))
                        }
                    }
                }
            }
            .chartYAxis {
                AxisMarks(position: .leading, values: .automatic(desiredCount: 3)) { value in
                    AxisGridLine().foregroundStyle(.white.opacity(0.12))
                    AxisValueLabel {
                        if let v = value.as(Double.self) {
                            Text(Fmt.number(v, decimals: 0)).foregroundStyle(.white.opacity(0.75))
                        }
                    }
                }
            }
            .chartFinger(list.map { HistoryWords.middle($0.date, unit: unit) }) { date in
                guard let item = list.first(where: { HistoryWords.middle($0.date, unit: unit) == date }) else { return "" }
                var text = "\(HistoryWords.periodName(item.start, unit: unit)): \(Fmt.precip(item.mm))"
                if let normal = item.normal { text += ", normal \(Fmt.precip(normal))" }
                return text
            }
            .frame(height: 90)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Niederschlag je \(unit.label.dropLast())")
            .accessibilityValue("zusammen \(Fmt.precip(list.reduce(0) { $0 + $1.mm }))")
        }
    }
}

struct GardenRecordsCard: View {
    let records: HistoryResponse.GardenRecords

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            CardTitle("Rekorde im Garten", systemImage: "trophy", trailing: records.seit.flatMap { Fmt.parse($0) }.map { "seit \(Fmt.dayMonth($0))" })
            Grid(alignment: .leading, horizontalSpacing: 12, verticalSpacing: 6) {
                row("Höchstwert", records.hoechstwert, kelvin: false, withTime: true)
                row("Tiefstwert", records.tiefstwert, kelvin: false, withTime: true)
                row("Wärmster Tag (Mittel)", records.waermsterTag, kelvin: false, withTime: false)
                row("Kältester Tag (Mittel)", records.kaeltesterTag, kelvin: false, withTime: false)
                row("Größte Spanne eines Tages", records.groessteSpanne, kelvin: true, withTime: false)
            }
            if let n = records.tage {
                Text("Aus \(n) vollständigen Tagen; der laufende Tag zählt noch nicht mit.").font(.caption2).opacity(0.7)
            }
        }
        .card()
    }

    @ViewBuilder
    private func row(_ title: String, _ r: HistoryResponse.Record?, kelvin: Bool, withTime: Bool) -> some View {
        if let r, let value = kelvin ? r.wertK : r.wertC {
            GridRow {
                Text(title).font(.footnote).opacity(0.8)
                Text(kelvin ? Fmt.value(value, 1, "K") : Fmt.temp(value, decimals: 1)).font(.footnote.weight(.semibold).monospacedDigit())
                Text(HistoryWords.recordWhen(r, withTime: withTime)).font(.caption).opacity(0.8)
            }
            .accessibilityElement(children: .combine)
        }
    }
}

struct StationRecordsCard: View {
    let records: HistoryResponse.StationRecords

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            CardTitle("Rekorde der Station", systemImage: "trophy", trailing: records.seit.flatMap { Fmt.parse($0) }.map { "seit \(HistoryWords.date($0))" })
            Grid(alignment: .leading, horizontalSpacing: 12, verticalSpacing: 6) {
                row("Höchstwert", records.hoechstwertC) { Fmt.temp($0, decimals: 1) }
                row("Tiefstwert", records.tiefstwertC) { Fmt.temp($0, decimals: 1) }
                row("Tiefster Wert in 5 cm", records.bodenfrostTiefstC, info: "bodenfrost") { Fmt.temp($0, decimals: 1) }
                row("Größte Tagesmenge Niederschlag", records.niederschlagTagMm) { Fmt.precip($0) }
                row("Stärkste Böe", records.boeKmh, info: "boee") { Fmt.wind($0) }
                row("Höchste Schneedecke", records.schneeCm) { Fmt.value($0, 0, "cm") }
            }
            Text("Aus den Tageswerten der Stationen in diesem Zeitraum, keine Rekorde aller Zeiten.").font(.caption2).opacity(0.7)
        }
        .card()
    }

    @ViewBuilder
    private func row(_ title: String, _ v: HistoryResponse.StationValue?, info: String? = nil, format: (Double) -> String) -> some View {
        if let v, let value = v.wert {
            let text = format(value)
            GridRow {
                HStack(spacing: 0) {
                    Text(title).font(.footnote).opacity(0.8)
                    if let info { InfoButton(info, compact: true) }
                }
                Text(text).font(.footnote.weight(.semibold).monospacedDigit())
                Text(v.datum.flatMap { Fmt.parse($0) }.map(HistoryWords.date) ?? "").font(.caption).opacity(0.8)
            }
        }
    }
}

/// The server's sentences on the station values: how rare the wettest day is, sunshine and heating.
struct StationContextCard: View {
    let station: HistoryResponse.StationBlock

    private struct Item: Identifiable {
        let id: String
        let icon: String
        let text: String
        let note: String?
    }

    private static let degreeDays = "Ein Tag zählt, wenn sein Mittel unter 15 °C liegt, mit den Graden, die bis 20 °C im Zimmer fehlen."

    private var items: [Item] {
        let all: [(String, String, HistoryResponse.Context?)] = [
            ("Starkregen", "cloud.heavyrain", station.starkregen),
            ("Sonne", "sun.max", station.sonne),
            ("Heizen", "thermometer.snowflake", station.heizen),
        ]
        return all.compactMap { entry -> Item? in
            guard let text = entry.2?.satz, !text.isEmpty else { return nil }
            let own: String? = entry.0 == "Heizen" ? Self.degreeDays : nil
            return Item(id: entry.0, icon: entry.1, text: text, note: entry.2?.hinweis ?? own)
        }
    }

    var body: some View {
        if !items.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                CardTitle("Regen, Sonne und Heizen", systemImage: "text.magnifyingglass")
                ForEach(items) { item in
                    row(item)
                }
            }
            .card()
        }
    }

    private func row(_ item: Item) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Image(systemName: item.icon).frame(width: 22).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(item.text).font(.footnote).fixedSize(horizontal: false, vertical: true)
                if let note = item.note, !note.isEmpty {
                    Text(note).font(.caption2).opacity(0.7).fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .accessibilityElement(children: .combine)
    }
}

/// Garden minus station: how much milder or colder the own garden is than the DWD station.
struct ComparisonCard: View {
    let rows: [HistoryResponse.Comparison]
    let unit: HistoryUnit
    let stationName: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            CardTitle("Garten gegen Station", systemImage: "arrow.left.arrow.right")
            Text("Garten minus \(stationName ?? "DWD-Station"): positiv heißt im Garten wärmer. Tiefstwert = meist die Nacht, Höchstwert = der Tag.")
                .font(.caption)
                .opacity(0.85)
                .fixedSize(horizontal: false, vertical: true)
            Grid(alignment: .leading, horizontalSpacing: 14, verticalSpacing: 5) {
                GridRow {
                    Text("").font(.caption2)
                    Text("Tiefstwert").font(.caption2).opacity(0.7)
                    Text("Höchstwert").font(.caption2).opacity(0.7)
                }
                ForEach(Array(rows.reversed().prefix(7))) { r in
                    GridRow {
                        Text(r.label ?? r.key).font(.footnote)
                        diff(r.tminDiffK)
                        diff(r.tmaxDiffK)
                    }
                    .accessibilityElement(children: .combine)
                }
            }
        }
        .card()
    }

    private func diff(_ v: Double?) -> some View {
        Text(v.map { HistoryWords.signed($0) + " K" } ?? "–")
            .font(.footnote.weight(.semibold).monospacedDigit())
            .foregroundStyle(v.map(HistoryWords.deviationColor) ?? .white)
    }
}

// MARK: - words

enum HistoryWords {
    private static let fullDate: DateFormatter = {
        let f = DateFormatter()
        f.locale = Fmt.locale
        f.timeZone = Fmt.zone
        f.dateFormat = "d.M.yyyy"
        return f
    }()

    /// "2.7.2025", in the current year "2.7.".
    static func date(_ d: Date) -> String {
        let cal = Fmt.calendar
        return cal.component(.year, from: d) == cal.component(.year, from: Date()) ? Fmt.dayMonth(d) : fullDate.string(from: d)
    }

    /// Where the bar of a period stands in the chart.
    static func middle(_ d: Date, unit: HistoryUnit) -> Date {
        guard let span = Fmt.calendar.dateInterval(of: unit.calendarComponent, for: d) else { return d }
        return span.start.addingTimeInterval(span.duration / 2)
    }

    /// "Mo 2.11.", "Woche ab 2.11.", "November 2026", "2026".
    static func periodName(_ start: Date, unit: HistoryUnit) -> String {
        switch unit {
        case .tage: return "\(Fmt.weekdayShort(start)) \(date(start))"
        case .wochen: return "Woche ab \(date(start))"
        case .monate: return monthName.string(from: start)
        case .jahre: return String(Fmt.calendar.component(.year, from: start))
        }
    }

    private static let monthName: DateFormatter = {
        let f = DateFormatter()
        f.locale = Fmt.locale
        f.timeZone = Fmt.zone
        f.dateFormat = "LLLL yyyy"
        return f
    }()

    /// "+2,7" / "−1,2" (real minus sign).
    static func signed(_ v: Double) -> String {
        (v > 0 ? "+" : "") + Fmt.number(v, decimals: 1)
    }

    static func deviationColor(_ v: Double) -> Color {
        if v >= 0.5 { return Palette.warm }
        if v <= -0.5 { return Palette.cold }
        return .white
    }

    /// "−0,5° um 04 Uhr" (only the hour known) / "−0,5° 04:12" / with the day for longer periods.
    static func valueAt(_ value: Double?, _ time: String?, exact: Bool?, unit: HistoryUnit) -> String {
        guard let value else { return "–" }
        var text = Fmt.temp(value, decimals: 1)
        if let t = Fmt.parse(time) {
            let clock = exact == true ? Fmt.time(t) : "gegen \(Fmt.hour(t)) Uhr"
            text += unit == .tage ? " \(clock)" : " am \(Fmt.weekdayShort(t)) \(Fmt.dayMonth(t))"
        }
        return text
    }

    /// Station value with its day for periods longer than a day.
    static func valueOn(_ value: Double?, _ day: String?, unit: HistoryUnit) -> String {
        guard let value else { return "–" }
        var text = Fmt.temp(value, decimals: 1)
        if unit != .tage, let d = Fmt.parse(day) {
            text += " am \(Fmt.dayMonth(d))"
        }
        return text
    }

    static func recordWhen(_ r: HistoryResponse.Record, withTime: Bool) -> String {
        guard let d = Fmt.parse(r.datum) else { return "" }
        var text = "\(Fmt.weekdayShort(d)) \(date(d))"
        if withTime, let t = Fmt.parse(r.zeit) {
            text += r.genau == true ? " \(Fmt.time(t))" : " gegen \(Fmt.hour(t)) Uhr"
        }
        return text
    }

    /// "1 Frosttag", "2 Sommertage" (only the ones that occurred).
    static func kenntage(_ k: HistoryResponse.Kenntage?) -> [String] {
        guard let k else { return [] }
        func word(_ n: Int?, _ one: String, _ many: String) -> String? {
            guard let n, n > 0 else { return nil }
            return "\(n) \(n == 1 ? one : many)"
        }
        return [
            word(k.eistage, "Eistag", "Eistage"),
            word(k.frosttage, "Frosttag", "Frosttage"),
            word(k.sommertage, "Sommertag", "Sommertage"),
            word(k.heisseTage, "heißer Tag", "heiße Tage"),
            word(k.tropennaechte, "Tropennacht", "Tropennächte"),
        ].compactMap { $0 }
    }

    static func stationFacts(_ p: HistoryResponse.StationPeriod, unit: HistoryUnit) -> [String] {
        var out: [String] = []
        if let mm = p.niederschlagMm {
            var text = "Niederschlag " + Fmt.precip(mm)
            if unit != .tage, let normal = p.niederschlagNormalMm, normal > 0 {
                text += " (Normal \(Fmt.precip(normal)))"
            }
            out.append(text)
        }
        if let gust = p.boeMaxKmh { out.append("Böe " + Fmt.wind(gust)) }
        if let snow = p.schneeMaxCm, snow > 0 { out.append("Schnee \(Fmt.value(snow, 0, "cm"))") }
        if let fresh = p.neuschneeCm, fresh > 0 { out.append("Neuschnee \(Fmt.value(fresh, 0, "cm"))") }
        if let hours = p.sonneH { out.append("Sonne \(Fmt.value(hours, 0, "h"))") }
        if let n = p.bodenfrosttage, n > 0 { out.append(unit == .tage ? "Bodenfrost" : "\(n) Tage Bodenfrost") }
        return out + kenntage(p.kenntage)
    }

    /// "Bielefeld-Deppendorf, 105 m, 19 km N: Temperatur, Niederschlag, Schnee".
    static func station(_ s: HistoryResponse.Station) -> String {
        var head = s.name ?? s.id
        var where_: [String] = []
        if let h = s.hoeheM { where_.append("\(Fmt.number(h, decimals: 0)) m") }
        if let km = s.entfernungKm { where_.append("\(Fmt.number(km, decimals: 0)) km \(s.richtung ?? "")".trimmingCharacters(in: .whitespaces)) }
        if !where_.isEmpty { head += " (\(where_.joined(separator: ", ")))" }
        let values = measures(s)
        return values.isEmpty ? head : "\(head): \(values.joined(separator: ", "))"
    }

    /// What the station is the main source of: the server's words, else from the value names.
    static func measures(_ s: HistoryResponse.Station) -> [String] {
        if let words = s.misst { return words }
        let names: [String: String] = ["tmax": "Temperatur", "rr_mm": "Niederschlag", "snow_cm": "Schnee", "tg5": "Erdboden", "fx_kmh": "Wind"]
        return (s.werte ?? []).compactMap { names[$0] }
    }

    /// "Niederschlag, Schneehöhe" or "Ersatz an fehlenden Tagen".
    static func stationRole(_ s: HistoryResponse.Station) -> String {
        let values = measures(s)
        return values.isEmpty ? "Ersatz an fehlenden Tagen" : values.joined(separator: ", ")
    }

    /// Axis labels in the middle of every n-th period (n from `axisStride`), the newest one always.
    static func axisDates(_ starts: [Date], unit: HistoryUnit) -> [Date] {
        let sorted = starts.sorted()
        let step = axisStride(unit, sorted.count)
        let cal = Fmt.calendar
        return sorted.indices.filter { (sorted.count - 1 - $0) % step == 0 }.map { i in
            let start = sorted[i]
            let end = cal.date(byAdding: unit.calendarComponent, value: 1, to: start) ?? start.addingTimeInterval(86400)
            return start.addingTimeInterval(end.timeIntervalSince(start) / 2)
        }
    }

    static func axisStride(_ unit: HistoryUnit, _ count: Int) -> Int {
        switch unit {
        case .tage: return count > 20 ? 7 : (count > 10 ? 2 : 1)
        case .wochen: return count > 14 ? 4 : (count > 7 ? 2 : 1)
        case .monate: return count > 12 ? 3 : (count > 6 ? 2 : 1)
        case .jahre: return 1
        }
    }

    static func axisLabel(_ d: Date, unit: HistoryUnit) -> String {
        let cal = Fmt.calendar
        switch unit {
        case .tage: return Fmt.dayMonth(d)
        case .wochen: return "KW \(cal.component(.weekOfYear, from: d))"
        case .monate:
            let month = cal.component(.month, from: d)
            let names = ["Jan", "Feb", "Mär", "Apr", "Mai", "Jun", "Jul", "Aug", "Sep", "Okt", "Nov", "Dez"]
            return month == 1 ? "\(names[0]) \(cal.component(.year, from: d) % 100)" : names[month - 1]
        case .jahre: return "\(cal.component(.year, from: d))"
        }
    }
}
