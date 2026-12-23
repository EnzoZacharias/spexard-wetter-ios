import SwiftUI

// MARK: - next hours

/// Small "Meteogramm ›" style link in a card title.
struct MoreLink: View {
    let title: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 2) {
                Text(title)
                Image(systemName: "chevron.right")
            }
            .font(.footnote.weight(.semibold))
            .opacity(0.85)
        }
        .buttonStyle(.plain)
    }
}

enum HourlyMode: String, CaseIterable, Identifiable {
    case regen, wind, luft

    var id: String { rawValue }

    var label: String {
        switch self {
        case .regen: return "Regen"
        case .wind: return "Wind"
        case .luft: return "Luft"
        }
    }
}

struct HourlyStrip: View {
    let items: [HourItem]
    var sunEvents: [SunEvent] = []
    var more: (() -> Void)?
    var title = "Nächste 48 Stunden"
    /// Other places have no dew point and cloud hours: only rain and wind.
    var modes: [HourlyMode] = HourlyMode.allCases
    @State private var mode: HourlyMode = .regen

    private enum Entry: Identifiable {
        case hour(HourItem)
        case sun(SunEvent)

        var date: Date {
            switch self {
            case .hour(let h): return h.id
            case .sun(let s): return s.id
            }
        }

        var id: String {
            switch self {
            case .hour(let h): return "h\(h.id.timeIntervalSince1970)"
            case .sun(let s): return "s\(s.id.timeIntervalSince1970)"
            }
        }
    }

    /// Hours with sunrise and sunset placed between them.
    private var entries: [Entry] {
        (items.map { Entry.hour($0) } + sunEvents.map { Entry.sun($0) }).sorted { $0.date < $1.date }
    }

    /// Width of one hour.
    private static let step: CGFloat = 54

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Label(title, systemImage: "clock")
                    .font(.footnote.weight(.semibold))
                    .textCase(.uppercase)
                    .opacity(0.8)
                    .accessibilityAddTraits(.isHeader)
                Spacer()
                if let more { MoreLink(title: "Meteogramm", action: more) }
            }
            if items.isEmpty {
                Text("Keine Stundenwerte").font(.footnote).opacity(0.8)
            } else {
                Picker("Zusatzwert", selection: $mode) {
                    ForEach(modes) { m in
                        Text(m.label).tag(m)
                    }
                }
                .pickerStyle(.segmented)
                strip
                if dry {
                    Text("Kein messbarer Regen zu erwarten").font(.caption).opacity(0.8)
                }
                if mode == .luft {
                    Text("Tp = Taupunkt (nur solange die Kurzfrist-Modelle rechnen), darunter die Bewölkung")
                        .font(.caption2)
                        .opacity(0.8)
                }
            }
        }
        .card()
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
    }

    /// Rain chosen, but no hour with an amount or a chance worth showing: no empty row under the curve.
    private var dry: Bool {
        mode == .regen && items.contains { $0.precip != nil }
            && items.allSatisfy { ($0.precip ?? 0) < 0.1 && ($0.rainProb ?? 0) < 10 }
    }

    private var strip: some View {
        let shown = entries
        let scale = HourScale(temps: shown.map { entry -> Double? in
            if case .hour(let item) = entry { return item.temp }
            return nil
        })
        return ScrollView(.horizontal) {
            HStack(alignment: .top, spacing: 0) {
                ForEach(shown) { entry in
                    Group {
                        switch entry {
                        case .hour(let item): HourCell(item: item, mode: mode, scale: scale, extraHeight: dry ? 0 : 40)
                        case .sun(let event): SunCell(event: event)
                        }
                    }
                    .frame(width: Self.step)
                }
            }
            .background(alignment: .topLeading) {
                HourCurve(scale: scale, step: Self.step)
                    .padding(.top, HourCell.curveTop)
            }
            .scrollTargetLayout()
            .padding(.vertical, 2)
        }
        .scrollIndicators(.hidden)
        .scrollTargetBehavior(.viewAligned)
        .modifier(StripTicks())
    }
}

/// A light tick for every hour that passes the left edge. Own modifier: its state changes while
/// scrolling without drawing the hours again.
struct StripTicks: ViewModifier {
    @State private var first: String?

    func body(content: Content) -> some View {
        content
            .scrollPosition(id: $first)
            .sensoryFeedback(.selection, trigger: first) { old, new in old != nil && new != nil }
    }
}

/// Where the temperature of every column sits on the curve.
struct HourScale {
    /// Room for the curve with the values above it.
    static let height: CGFloat = 62
    private static let top: CGFloat = 24
    private static let bottom: CGFloat = 6

    let temps: [Double?]
    let low: Double
    let high: Double

    init(temps: [Double?]) {
        self.temps = temps
        let values = temps.compactMap { $0 }
        let lo = values.min() ?? 0
        let hi = values.max() ?? 1
        // a calm day stays a calm line: at least 4 degrees over the full height
        let pad = max(0, 4 - (hi - lo)) / 2
        low = lo - pad
        high = hi + pad
    }

    func y(_ temp: Double) -> CGFloat {
        let share = CGFloat((temp - low) / max(high - low, 0.1))
        return Self.top + (1 - share) * (Self.height - Self.top - Self.bottom)
    }
}

/// The temperature line behind the hours, coloured from cold to warm.
struct HourCurve: View {
    let scale: HourScale
    let step: CGFloat

    var body: some View {
        let points: [CGPoint] = scale.temps.enumerated().compactMap { i, temp in
            temp.map { CGPoint(x: (CGFloat(i) + 0.5) * step, y: scale.y($0)) }
        }
        let colors = scale.temps.compactMap { $0 }.map { TempBar.color($0) }
        Canvas { context, size in
            guard points.count > 1, let first = points.first, let last = points.last else { return }
            var line = Path()
            line.move(to: first)
            for i in 1..<points.count {
                let a = points[i - 1]
                let b = points[i]
                let middle = (a.x + b.x) / 2
                line.addCurve(to: b, control1: CGPoint(x: middle, y: a.y), control2: CGPoint(x: middle, y: b.y))
            }
            var area = line
            area.addLine(to: CGPoint(x: last.x, y: size.height))
            area.addLine(to: CGPoint(x: first.x, y: size.height))
            area.closeSubpath()
            context.fill(area, with: .linearGradient(
                Gradient(colors: [.white.opacity(0.16), .white.opacity(0.0)]),
                startPoint: CGPoint(x: 0, y: 0),
                endPoint: CGPoint(x: 0, y: size.height)
            ))
            context.stroke(line, with: .linearGradient(
                Gradient(colors: colors),
                startPoint: CGPoint(x: first.x, y: 0),
                endPoint: CGPoint(x: last.x, y: 0)
            ), style: StrokeStyle(lineWidth: 3, lineCap: .round))
        }
        .frame(width: CGFloat(scale.temps.count) * step, height: HourScale.height)
        .accessibilityHidden(true)
    }
}

/// Sunrise or sunset between the hours.
struct SunCell: View {
    let event: SunEvent

    var body: some View {
        VStack(spacing: 6) {
            Text(Fmt.time(event.id))
                .font(.footnote.weight(.semibold))
                .foregroundStyle(Palette.sun)
                .frame(height: 18)
            Image(systemName: event.rise ? "sunrise.fill" : "sunset.fill")
                .symbolRenderingMode(.multicolor)
                .font(.title2)
                .frame(height: 30)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Sonnen\(event.rise ? "aufgang" : "untergang") \(Fmt.time(event.id)) Uhr")
    }
}

struct HourCell: View {
    let item: HourItem
    var mode: HourlyMode = .regen
    let scale: HourScale
    /// Room for rain, wind or air under the curve.
    var extraHeight: CGFloat = 40

    /// Distance of the curve from the top: time, symbol and the gaps between them.
    static let curveTop: CGFloat = 18 + 6 + 30 + 6

    /// Midnight names the new day.
    private var newDay: Bool { Fmt.calendar.component(.hour, from: item.id) == 0 }

    var body: some View {
        VStack(spacing: 6) {
            Text(newDay ? Fmt.weekdayShort(item.id) : Fmt.hour(item.id))
                .font(.footnote.weight(newDay ? .heavy : .regular))
                .frame(height: 18)
            Image(systemName: item.symbol)
                .symbolRenderingMode(.multicolor)
                .font(.title2)
                .frame(height: 30)
            ZStack(alignment: .top) {
                Color.clear
                if let temp = item.temp {
                    Text(Fmt.temp(temp))
                        .font(.callout.weight(.semibold))
                        .fixedSize()
                        .offset(y: scale.y(temp) - 24)
                }
            }
            .frame(height: HourScale.height)
            if extraHeight > 0 {
                extra.frame(height: extraHeight, alignment: .top)
            }
        }
        .overlay(alignment: .leading) {
            if newDay { Rectangle().fill(.white.opacity(0.35)).frame(width: 1) }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityText)
    }

    @ViewBuilder
    private var extra: some View {
        switch mode {
        case .luft:
            // dew point and cloud cover of the hour (dew point only for short-range hours)
            VStack(spacing: 2) {
                Text(item.dewPoint.map { "Tp " + Fmt.temp($0) } ?? " ")
                    .font(.caption2.weight(.semibold))
                Text(item.cloud.map { "\(Int($0.rounded())) %" } ?? "–")
                    .font(.caption2)
                    .opacity(0.9)
            }
            .foregroundStyle(Palette.cold)
        case .wind:
            VStack(spacing: 1) {
                HStack(spacing: 2) {
                    if let dir = item.windDir {
                        // the arrow points where the wind blows to (from the direction + 180°)
                        Image(systemName: "location.north.fill")
                            .font(.system(size: 9))
                            .rotationEffect(.degrees(dir + 180))
                    }
                    Text(item.wind.map { Fmt.number($0, decimals: 0) } ?? "–")
                        .font(.caption.weight(.semibold))
                }
                if let gust = item.gust {
                    Text("bis " + Fmt.number(gust, decimals: 0))
                        .font(.caption2.weight(gust >= 45 ? .bold : .regular))
                }
            }
            .foregroundStyle(Palette.wind)
        case .regen:
            VStack(spacing: 2) {
                Text(rainText).font(.caption2.weight(.semibold))
                if let mm = item.precip, mm >= 0.1 {
                    Capsule()
                        .fill(Palette.rainStrong)
                        // full width from 4 mm in an hour on
                        .frame(width: 8 + 34 * CGFloat(min(mm / 4, 1)), height: 5)
                    Text(Fmt.number(mm, decimals: 1) + " mm").font(.system(size: 10))
                }
            }
            .foregroundStyle(Palette.rain)
        }
    }

    private var accessibilityText: String {
        var text = "\(newDay ? Fmt.weekdayName(item.id) + " " : "")\(item.label): \(Fmt.temp(item.temp))"
        if let p = item.rainProb, p >= 10 { text += ", Regenrisiko \(Fmt.percent(p))" }
        if let mm = item.precip, mm > 0 { text += ", \(Fmt.precip(mm))" }
        if let w = item.wind { text += ", Wind \(Fmt.wind(w))\(item.windDir.map { " aus " + Fmt.compass($0) } ?? "")" }
        if let g = item.gust { text += ", Böen bis \(Fmt.wind(g))" }
        if let d = item.dewPoint { text += ", Taupunkt \(Fmt.temp(d))" }
        if let c = item.cloud { text += ", Bewölkung \(Fmt.percent(c))" }
        return text
    }

    /// Rain chance from 10 %, otherwise nothing (keeps the strip calm).
    private var rainText: String {
        guard let p = item.rainProb, p >= 10 else { return " " }
        return Fmt.percent(p)
    }
}

// MARK: - days

struct DailyList: View {
    let items: [DayItem]
    let range: ClosedRange<Double>
    var onSelect: ((String) -> Void)?
    var more: (() -> Void)?
    /// All days at once (screenshots); else one week with a button for the rest.
    var showAll = false
    @State private var expanded = false

    private static let week = 7

    private var shown: [DayItem] {
        showAll || expanded || items.count <= Self.week + 1 ? items : Array(items.prefix(Self.week))
    }

    /// First day that is only a tendency (the divider sits above it).
    private var firstTendency: String? { items.first(where: \.tendency)?.id }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Label("Die nächsten Tage", systemImage: "calendar")
                    .font(.footnote.weight(.semibold))
                    .textCase(.uppercase)
                    .opacity(0.8)
                    .accessibilityAddTraits(.isHeader)
                Spacer()
                if let more { MoreLink(title: "Trend", action: more) }
            }
            if items.isEmpty {
                Text("Keine Tageswerte").font(.footnote).opacity(0.8)
            }
            ForEach(shown) { item in
                if item.id == firstTendency {
                    TendencyDivider()
                } else {
                    Divider().overlay(.white.opacity(0.25))
                }
                if let onSelect {
                    Button {
                        onSelect(item.id)
                    } label: {
                        DayRow(item: item, range: range).contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityHint("Zeigt den Tag im Detail")
                } else {
                    DayRow(item: item, range: range)
                }
            }
            if shown.count < items.count || expanded {
                Divider().overlay(.white.opacity(0.25))
                Button {
                    withAnimation(.snappy) { expanded.toggle() }
                } label: {
                    HStack(spacing: 4) {
                        Text(expanded ? "Nur eine Woche" : "Alle \(items.count) Tage")
                        Image(systemName: expanded ? "chevron.up" : "chevron.down")
                    }
                    .font(.footnote.weight(.semibold))
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .card()
        // dense rows with fixed columns: grow with the text size, but not beyond what still fits
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
    }
}

/// "Ab hier nur Tendenz": models and runs lie too far apart for a day forecast.
struct TendencyDivider: View {
    var body: some View {
        HStack(spacing: 8) {
            Rectangle().fill(.white.opacity(0.3)).frame(height: 1)
            Text("Ab hier nur Tendenz").font(.caption2.weight(.semibold)).opacity(0.85).fixedSize()
            Rectangle().fill(.white.opacity(0.3)).frame(height: 1)
        }
        .padding(.vertical, 2)
        .accessibilityElement(children: .combine)
    }
}

/// One day on the common temperature scale: the solid bar is the forecast, the pale one the spread
/// of the models and ensemble runs. Tendency days have only the spread.
struct DayRow: View {
    let item: DayItem
    let range: ClosedRange<Double>

    private var low: Double? { item.tendency ? item.spreadLow : item.tmin }
    private var high: Double? { item.tendency ? item.spreadHigh : item.tmax }

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 8) {
                VStack(alignment: .leading, spacing: 0) {
                    Text(item.label)
                        .font(.body.weight(.semibold))
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                    Text(item.dateLabel).font(.caption2).opacity(0.75)
                }
                .frame(width: 84, alignment: .leading)
                Group {
                    if item.tendency {
                        Color.clear
                    } else {
                        Image(systemName: item.symbol)
                            .symbolRenderingMode(.multicolor)
                            .font(.title3)
                    }
                }
                .frame(width: 30, height: 26)
                VStack(alignment: .leading, spacing: 0) {
                    // the amount alone where there is no chance worth a word
                    Text(item.rainText ?? item.amountText ?? " ").font(.caption.weight(.semibold))
                    if item.rainText != nil, let amount = item.amountText {
                        Text(amount).font(.caption2).opacity(0.9)
                    }
                }
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .foregroundStyle(Palette.rain)
                .frame(width: 46, alignment: .leading)
                Text(Fmt.temp(low))
                    .font(.callout)
                    .opacity(0.85)
                    .frame(width: 32, alignment: .trailing)
                DayRangeBar(item: item, range: range)
                    .frame(height: 6)
                Text(Fmt.temp(high))
                    .font(.callout.weight(item.tendency ? .regular : .semibold))
                    .frame(width: 32, alignment: .trailing)
            }
            if let gust = item.gustText, !item.tendency {
                Label(gust, systemImage: "wind")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(Palette.wind)
                    .padding(.leading, 92)
            }
        }
        .padding(.vertical, 4)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spoken)
    }

    private var spoken: String {
        var parts = ["\(item.label) \(item.dateLabel)"]
        if item.tendency { parts.append("nur Tendenz") } else if let text = item.lead?.wetter { parts.append(text) }
        parts.append("\(Fmt.temp(low)) bis \(Fmt.temp(high))")
        if item.rainText != nil || item.amountText != nil, let rain = item.rainWords { parts.append(rain) }
        if let gust = item.gustText, !item.tendency { parts.append(gust) }
        return parts.joined(separator: ", ")
    }
}

/// Pale: lowest to highest value of models and runs. Solid: the day's own low to high.
struct DayRangeBar: View {
    let item: DayItem
    let range: ClosedRange<Double>

    var body: some View {
        GeometryReader { geo in
            let span = max(range.upperBound - range.lowerBound, 0.1)
            let width = geo.size.width
            ZStack(alignment: .leading) {
                Capsule().fill(.white.opacity(0.10))
                if let lo = item.spreadLow, let hi = item.spreadHigh {
                    Capsule()
                        .fill(.white.opacity(0.32))
                        .frame(width: max(width * CGFloat((hi - lo) / span), 6))
                        .offset(x: width * CGFloat((lo - range.lowerBound) / span))
                }
                if !item.tendency, let lo = item.tmin ?? item.tmax, let hi = item.tmax ?? item.tmin {
                    Capsule()
                        .fill(LinearGradient(colors: [TempBar.color(lo), TempBar.color(hi)], startPoint: .leading, endPoint: .trailing))
                        .frame(width: max(width * CGFloat((hi - lo) / span), 6))
                        .offset(x: width * CGFloat((lo - range.lowerBound) / span))
                }
            }
        }
        .accessibilityHidden(true)
    }
}
