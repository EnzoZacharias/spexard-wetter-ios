import SwiftUI

/// "2,2 Grad kälter als gestern um diese Zeit", and what else has changed at the same stations.
struct YesterdayCard: View {
    let against: AgainstYesterday

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            CardTitle("Gegen gestern um diese Zeit", systemImage: "arrow.left.arrow.right", trailing: "\(Fmt.time(against.hour)) Uhr")
            ForEach(against.rows) { row in
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    Text(row.label).font(.footnote).opacity(0.85).frame(width: 84, alignment: .leading)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(Fmt.keepUnits(row.change)).font(row.id == against.rows.first?.id ? .headline : .subheadline.weight(.semibold))
                        Text(Fmt.keepUnits(row.detail)).font(.caption).opacity(0.8)
                    }
                    Spacer(minLength: 0)
                }
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityElement(children: .combine)
            }
            Text(against.stations).font(.caption).opacity(0.7).fixedSize(horizontal: false, vertical: true)
        }
        .card()
    }
}
