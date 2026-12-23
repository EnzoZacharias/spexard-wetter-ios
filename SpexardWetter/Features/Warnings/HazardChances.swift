import SwiftUI

/// Warnings screen: how likely gusts and rain are on the next days, with the coldest ground and the sun.
struct HazardChancesCard: View {
    let data: HazardChancesResponse
    let reference: Date

    private struct Row: Identifiable {
        let id: String
        let values: [String]
        /// Values that stand out (gusts likely, frost on the ground).
        let marked: [Bool]
    }

    private var days: [HazardChancesResponse.Day] { Array(data.openDays(reference: reference).prefix(3)) }

    private var rows: [Row] {
        var out: [Row] = []
        func add(_ name: String, _ value: (HazardChancesResponse.Day) -> Double?, _ text: (Double?) -> String, marked: (Double) -> Bool = { _ in false }) {
            let values = days.map(value)
            guard values.contains(where: { $0 != nil }) else { return }
            out.append(Row(id: name, values: values.map(text), marked: values.map { $0.map(marked) ?? false }))
        }
        add("Böen ab 46 km/h", { $0.pBoeGe46kmhPct }, Fmt.percent, marked: { $0 >= 50 })
        // no rows of zeros: the stronger classes appear with their first per cent
        if days.contains(where: { ($0.pBoeGe74kmhPct ?? 0) > 0 }) {
            add("Böen ab 74 km/h", { $0.pBoeGe74kmhPct }, Fmt.percent, marked: { $0 >= 10 })
        }
        if days.contains(where: { ($0.pBoeGe102kmhPct ?? 0) > 0 }) {
            add("Böen ab 102 km/h", { $0.pBoeGe102kmhPct }, Fmt.percent, marked: { $0 > 0 })
        }
        add("Stärkste Böe", { $0.boeMaxKmh }, Fmt.wind)
        add("Regen über 1 mm", { $0.pRrGt1mm12hPct }, Fmt.percent, marked: { $0 >= 50 })
        add("Tiefstwert am Boden", { $0.t5cmMinC }, { Fmt.temp($0, decimals: 1) }, marked: { $0 < 0 })
        add("Sonne", { $0.sonneH }, { Fmt.value($0, 1, "h") })
        return out
    }

    var body: some View {
        let days = days
        if !days.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                CardTitle("Wie wahrscheinlich?", systemImage: "percent", info: "mosmix")
                Grid(alignment: .trailing, horizontalSpacing: 10, verticalSpacing: 8) {
                    GridRow {
                        Text("")
                        ForEach(days) { day in
                            Text(Fmt.parse(day.datum).map { Fmt.weekday($0, reference: reference, short: true) } ?? day.datum)
                        }
                    }
                    .font(.caption)
                    .opacity(0.85)
                    ForEach(rows) { row in
                        GridRow {
                            Text(row.id)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .gridColumnAlignment(.leading)
                            ForEach(Array(row.values.enumerated()), id: \.offset) { i, value in
                                Text(value)
                                    .fontWeight(row.marked[i] ? .bold : .regular)
                                    .foregroundStyle(row.marked[i] ? Palette.sun : .white)
                                    .monospacedDigit()
                            }
                        }
                        .font(.subheadline)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                        .accessibilityElement(children: .combine)
                    }
                }
                // four columns do not fit with the largest text sizes
                .dynamicTypeSize(...DynamicTypeSize.xxLarge)
                Text("Chance in 12 Stunden des Tages\(station). Ab 50 km/h warnt der DWD vor Windböen, ab 65 km/h vor Sturmböen.")
                    .font(.caption)
                    .opacity(0.85)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .card()
        }
    }

    private var station: String {
        guard let name = data.station?.name else { return "" }
        return ", Punktprognose des DWD für \(name)"
    }
}
