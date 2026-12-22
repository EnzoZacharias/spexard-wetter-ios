import SwiftUI

/// The day in up to four parts: when it rains, when it is warm.
struct DayPartsCard: View {
    let parts: [DayPart]

    var body: some View {
        if !parts.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                CardTitle("Tagesverlauf", systemImage: "clock")
                DayPartsRow(parts: parts)
            }
            .card()
        }
    }
}

struct DayPartsRow: View {
    let parts: [DayPart]

    var body: some View {
        HStack(alignment: .top, spacing: 4) {
            ForEach(parts) { part in
                VStack(spacing: 5) {
                    Text(part.kind.name).font(.caption.weight(.semibold))
                    Text(part.hours).font(.caption2).opacity(0.75)
                    Image(systemName: part.symbol)
                        .symbolRenderingMode(.multicolor)
                        .font(.title2)
                        .frame(height: 30)
                    Text(part.tempText).font(.subheadline.weight(.semibold))
                    Text(part.rainText)
                        .font(.caption.weight(part.isWet ? .semibold : .regular))
                        .foregroundStyle(part.isWet ? Palette.rain : .white)
                        .opacity(part.isWet ? 1 : 0.75)
                    if let gust = part.gust, gust >= 45 {
                        Label("\(Fmt.number(gust, decimals: 0)) km/h", systemImage: "wind")
                            .labelStyle(TightLabel())
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(Palette.wind)
                    }
                }
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .frame(maxWidth: .infinity)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(part.spoken)
            }
        }
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
    }
}
