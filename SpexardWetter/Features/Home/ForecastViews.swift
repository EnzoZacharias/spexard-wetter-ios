import SwiftUI

// MARK: - next 24 hours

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
    var title = "Nächste 24 Stunden"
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

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Label(title, systemImage: "clock")
                    .font(.footnote.weight(.semibold))
                    .textCase(.uppercase)
                    .opacity(0.8)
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
                .frame(width: CGFloat(modes.count) * 80)
                ScrollView(.horizontal) {
                    HStack(alignment: .top, spacing: 18) {
                        ForEach(entries) { entry in
                            switch entry {
                            case .hour(let item): HourCell(item: item, mode: mode)
                            case .sun(let event): SunCell(event: event)
                            }
                        }
                    }
                    .padding(.vertical, 2)
                }
                .scrollIndicators(.hidden)
                if mode == .luft {
                    Text("Tp = Taupunkt (nur solange die Kurzfrist-Modelle rechnen), darunter die Bewölkung")
                        .font(.caption2)
                        .opacity(0.7)
                }
            }
        }
        .card()
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
    }
}

/// Sunrise or sunset between the hours.
struct SunCell: View {
    let event: SunEvent

    var body: some View {
        VStack(spacing: 8) {
            Text(Fmt.time(event.id)).font(.footnote)
            Image(systemName: event.rise ? "sunrise.fill" : "sunset.fill")
                .symbolRenderingMode(.multicolor)
                .font(.title2)
                .frame(height: 30)
            Text(event.rise ? "Aufgang" : "Untergang")
                .font(.caption.weight(.semibold))
        }
        .frame(minWidth: 56)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Sonnen\(event.rise ? "aufgang" : "untergang") \(Fmt.time(event.id)) Uhr")
    }
}

struct HourCell: View {
    let item: HourItem
    var mode: HourlyMode = .regen

    var body: some View {
        VStack(spacing: 8) {
            Text(item.label)
                .font(.footnote)
            Image(systemName: item.symbol)
                .symbolRenderingMode(.multicolor)
                .font(.title2)
                .frame(height: 30)
            Text(Fmt.temp(item.temp))
                .font(.title3.weight(.semibold))
            if mode == .luft {
                // dew point and cloud cover of the hour (dew point only for short-range hours)
                VStack(spacing: 2) {
                    Text(item.dewPoint.map { "Tp " + Fmt.temp($0) } ?? " ")
                        .font(.caption2.weight(.semibold))
                    Text(item.cloud.map { "\(Int($0.rounded())) %" } ?? " ")
                        .font(.system(size: 9))
                        .opacity(0.8)
                    Image(systemName: "cloud.fill")
                        .font(.system(size: 9))
                        .opacity(0.25 + 0.75 * ((item.cloud ?? 0) / 100))
                }
                .foregroundStyle(Palette.cold)
                .frame(height: 40)
            } else if mode == .wind {
                VStack(spacing: 2) {
                    if let dir = item.windDir {
                        // the arrow points where the wind blows to (from the direction + 180°)
                        Image(systemName: "location.north.fill")
                            .font(.caption2)
                            .rotationEffect(.degrees(dir + 180))
                    }
                    Text(item.wind.map { Fmt.number($0, decimals: 0) } ?? "–")
                        .font(.caption2.weight(.semibold))
                    Text(item.gust.map { "Böen " + Fmt.number($0, decimals: 0) } ?? " ")
                        .font(.system(size: 9))
                        .opacity(0.75)
                }
                .foregroundStyle(Palette.wind)
                .frame(height: 40)
            } else {
                VStack(spacing: 2) {
                    Text(rainText)
                        .font(.caption2.weight(.semibold))
                    Text(mmText)
                        .font(.system(size: 9))
                        .opacity(0.8)
                }
                .foregroundStyle(Palette.rain)
                .frame(height: 40)
            }
        }
        .frame(minWidth: 44)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityText)
    }

    private var mmText: String {
        guard let mm = item.precip, mm >= 0.1 else { return " " }
        return Fmt.precip(mm)
    }

    private var accessibilityText: String {
        var text = "\(item.label): \(Fmt.temp(item.temp))"
        if let p = item.rainProb, p >= 10 { text += ", Regenrisiko \(Fmt.percent(p))" }
        if let mm = item.precip, mm > 0 { text += ", \(Fmt.precip(mm))" }
        if let w = item.wind { text += ", Wind \(Fmt.wind(w))\(item.windDir.map { " aus " + Fmt.compass($0) } ?? "")" }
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
                    .frame(maxWidth: .infinity, minHeight: 32)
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
                    Text(item.rainText ?? " ").font(.caption.weight(.semibold))
                    if let amount = item.amountText {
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
        if let rain = item.rainText { parts.append("Regen \(rain)" + (item.amountText.map { ", \($0)" } ?? "")) }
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
