import SwiftUI

/// "2,2 Grad kälter als gestern um diese Zeit", and what else has changed at the same stations.
struct YesterdayCard: View {
    let against: AgainstYesterday
    /// Column of the names; it grows with the text so that "Temperatur" stays in one piece.
    @ScaledMetric(relativeTo: .footnote) private var nameWidth: CGFloat = 84
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            CardTitle("Gegen gestern um diese Zeit", systemImage: "arrow.left.arrow.right", trailing: "\(Fmt.time(against.hour)) Uhr")
            ForEach(against.rows) { row in
                Group {
                    if typeSize.isAccessibilitySize {
                        VStack(alignment: .leading, spacing: 2) {
                            name(row)
                            change(row)
                        }
                    } else {
                        HStack(alignment: .firstTextBaseline, spacing: 10) {
                            name(row).frame(width: nameWidth, alignment: .leading)
                            change(row)
                            Spacer(minLength: 0)
                        }
                    }
                }
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityElement(children: .combine)
            }
            Text(against.stations).font(.caption).opacity(0.7).fixedSize(horizontal: false, vertical: true)
        }
        .card()
    }

    private func name(_ row: AgainstYesterday.Row) -> some View {
        Text(row.label).font(.footnote).opacity(0.85)
    }

    private func change(_ row: AgainstYesterday.Row) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(Fmt.keepUnits(row.change)).font(row.id == against.rows.first?.id ? .headline : .subheadline.weight(.semibold))
            Text(Fmt.keepUnits(row.detail)).font(.caption).opacity(0.8)
        }
    }
}
