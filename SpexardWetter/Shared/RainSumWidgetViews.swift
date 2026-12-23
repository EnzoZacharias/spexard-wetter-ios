import SwiftUI
import WidgetKit

/// What the "Regenmenge" widget shows: how much rain has fallen in 24 hours, 7 and 30 days, next to
/// the usual amount of the same days (`/api/v1/regenmenge`, only the fields needed here).
struct RainSumWidgetData {
    struct Row: Identifiable {
        let id: String
        /// "24 h", "7 Tage", "30 Tage"
        let name: String
        /// nil = too many hours without a measurement (not 0 mm).
        let mm: Double?
        let normal: Double?
    }

    private struct Answer: Decodable {
        struct Stand: Decodable {
            let ende: String?
        }

        struct Period: Decodable {
            let id: String
            let label: String
            let kurz: String?
            @Lenient var standortMm: Double?
            @Lenient var normalMm: Double?
        }

        let stand: Stand?
        let zeitraeume: [Period]
    }

    let rows: [Row]
    /// End of the sums ("16:50 Uhr").
    let until: String?
    let offline: Bool

    var week: Row? { rows.first { $0.id == "7d" } }

    static func load() async -> RainSumWidgetData? {
        let endpoint = Endpoint(path: "/api/v1/regenmenge", mock: "mock_regenmenge")
        guard let result: Fetched<Answer> = try? await APIClient().fetch(endpoint, timeout: 15) else { return nil }
        let rows = result.value.zeitraeume
            .filter { $0.id != "1h" }
            .map { Row(id: $0.id, name: $0.kurz ?? $0.label, mm: $0.standortMm, normal: $0.normalMm) }
        guard result.value.stand != nil, !rows.isEmpty else { return nil }
        return RainSumWidgetData(rows: rows, until: Fmt.parse(result.value.stand?.ende).map { "\(Fmt.time($0)) Uhr" }, offline: result.fromCache)
    }
}

/// "Regenmenge" widget: has it rained enough for the garden?
struct RainSumWidgetContent: View {
    let family: WidgetFamily
    let data: RainSumWidgetData?
    var placeholder = false

    var body: some View {
        if placeholder {
            WidgetPlaceholder()
        } else if let data {
            Group {
                switch family {
                case .accessoryRectangular: rectangular(data)
                case .systemMedium: medium(data)
                default: small(data)
                }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Regenmenge. " + data.rows.map(Self.spoken).joined(separator: ". "))
        } else {
            WidgetNoData()
        }
    }

    private func small(_ d: RainSumWidgetData) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Label("Regenmenge", systemImage: "drop.fill")
                .font(.system(size: 11, weight: .semibold))
                .lineLimit(1)
            if let week = d.week {
                Spacer(minLength: 0)
                Text(week.name).font(.caption2).opacity(0.85)
                Text(Self.amount(week.mm))
                    .font(.system(size: week.mm == nil ? 17 : 32, weight: week.mm == nil ? .semibold : .light))
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    .widgetAccentable()
                if let normal = week.normal {
                    RainSumBar(mm: week.mm, normal: normal)
                    Text("üblich \(Self.amount(normal))").font(.caption2).opacity(0.85)
                }
            }
            Spacer(minLength: 0)
            if let month = d.rows.first(where: { $0.id == "30d" }) {
                Text("\(month.name): \(Self.amount(month.mm))")
                    .font(.system(size: 11, weight: .medium))
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
            }
        }
        .foregroundStyle(.white)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private func medium(_ d: RainSumWidgetData) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Label("Regenmenge", systemImage: "drop.fill").font(.caption2.weight(.semibold))
                Spacer(minLength: 4)
                if let until = d.until { RefreshTimeButton(text: "\(d.offline ? "Stand" : "bis") \(until)") }
            }
            .opacity(0.9)
            Spacer(minLength: 0)
            ForEach(d.rows) { row in
                HStack(spacing: 10) {
                    Text(row.name).font(.footnote).frame(width: 56, alignment: .leading)
                    Text(Self.amount(row.mm))
                        .font(.footnote.weight(.semibold).monospacedDigit())
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                        .frame(width: 66, alignment: .trailing)
                        .widgetAccentable()
                    if let normal = row.normal {
                        RainSumBar(mm: row.mm, normal: normal)
                        Text("üblich \(Self.amount(normal))")
                            .font(.caption2)
                            .opacity(0.85)
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                            .frame(width: 78, alignment: .trailing)
                    } else {
                        Spacer(minLength: 0)
                    }
                }
            }
            Spacer(minLength: 0)
        }
        .foregroundStyle(.white)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private func rectangular(_ d: RainSumWidgetData) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            if let week = d.week {
                Text("Regen in 7 Tagen").font(.system(size: 12, weight: .semibold))
                Text(Self.amount(week.mm))
                    .font(.system(size: 17, weight: .semibold))
                    .widgetAccentable()
                if let normal = week.normal {
                    Text("üblich \(Self.amount(normal))").font(.system(size: 12))
                }
            }
        }
        .lineLimit(1)
        .minimumScaleFactor(0.7)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// "0 mm", "1,4 mm", from 10 mm on whole numbers; without a value "keine Messung", never 0.
    static func amount(_ mm: Double?) -> String {
        guard let mm, mm.isFinite else { return "keine Messung" }
        let whole = mm == 0 || (mm * 10).rounded() >= 100
        return Fmt.number(mm, decimals: whole ? 0 : 1) + "\u{00A0}mm"
    }

    private static func spoken(_ row: RainSumWidgetData.Row) -> String {
        "\(row.name): \(amount(row.mm))" + (row.normal.map { ", üblich \(amount($0))" } ?? "")
    }
}

/// Fallen rain as a bar, the usual amount as a mark: left of it is drier, right of it wetter than usual.
struct RainSumBar: View {
    let mm: Double?
    let normal: Double

    var body: some View {
        GeometryReader { geo in
            let most = max(normal * 1.6, (mm ?? 0) * 1.05, 1)
            let filled = geo.size.width * CGFloat(min((mm ?? 0) / most, 1))
            let mark = geo.size.width * CGFloat(normal / most)
            ZStack(alignment: .leading) {
                Capsule().fill(.white.opacity(0.22)).frame(height: 6)
                Capsule().fill(Palette.rain).frame(width: filled > 0 ? max(filled, 4) : 0, height: 6)
                Rectangle().fill(.white).frame(width: 2, height: 12).offset(x: mark - 1)
            }
            .frame(maxHeight: .infinity)
        }
        .frame(height: 12)
        .accessibilityHidden(true)
    }
}
