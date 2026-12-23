import SwiftUI

/// White Christmas in one sentence, and the 30 years from 1991 to 2020 as 30 squares, oldest first.
struct ChristmasCard: View {
    let christmas: WinterResponse.Christmas

    private enum Kind { case three, few, zero }

    private static func kind(_ days: Int?) -> Kind {
        switch days ?? 0 {
        case 3...: return .three
        case 1...2: return .few
        default: return .zero
        }
    }

    private static func color(_ kind: Kind) -> Color {
        switch kind {
        case .three: return .white
        case .few: return Palette.rain.opacity(0.75)
        case .zero: return .white.opacity(0.16)
        }
    }

    private var stat: WinterResponse.Statistic? { christmas.statistik?.first }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            CardTitle("Weiße Weihnacht?", systemImage: "snowflake", info: "weisse_weihnacht")
            if let satz = christmas.satz {
                Text(satz).font(.title3.weight(.semibold)).fixedSize(horizontal: false, vertical: true)
            }
            if let stat, let years = stat.verlauf, !years.isEmpty {
                squares(years, stat)
            }
            if let text = christmas.satzStatistik {
                Text(text).font(.footnote).fixedSize(horizontal: false, vertical: true)
            }
            if let record = christmas.rekord, let cm = record.cm, let year = record.jahr {
                Text("Am meisten lag \(String(year)): \(Fmt.number(cm, decimals: 0)) cm.").font(.footnote)
            }
            Text(source).font(.caption).opacity(0.8).fixedSize(horizontal: false, vertical: true)
        }
        .card()
    }

    private var source: String {
        var parts: [String] = []
        if let name = stat?.station {
            parts.append("DWD-Station \(name), \(Fmt.value(stat?.entfernungKm, 0, "km"))")
        }
        if let runs = christmas.ensLaeufe { parts.append("Vorhersage aus \(runs) ECMWF-Läufen") }
        return parts.joined(separator: " · ")
    }

    private func squares(_ years: [WinterResponse.Year], _ stat: WinterResponse.Statistic) -> some View {
        let columns: [GridItem] = Array(repeating: GridItem(.flexible(), spacing: 4), count: 15)
        let all = stat.alleDreiTage ?? 0
        let some = max((stat.mindestensEinTag ?? 0) - all, 0)
        let none = max((stat.jahre ?? years.count) - all - some, 0)
        return VStack(alignment: .leading, spacing: 6) {
            LazyVGrid(columns: columns, spacing: 4) {
                ForEach(years) { year in
                    RoundedRectangle(cornerRadius: 4)
                        .fill(Self.color(Self.kind(year.tage)))
                        .aspectRatio(1, contentMode: .fit)
                }
            }
            HStack {
                Text(years.first.map { String($0.jahr) } ?? "")
                Spacer()
                Text(years.last.map { String($0.jahr) } ?? "")
            }
            .font(.caption2.monospacedDigit())
            .opacity(0.8)
            VStack(alignment: .leading, spacing: 4) {
                legend(.three, "\(all) Mal weiß an allen drei Tagen")
                legend(.few, "\(some) Mal an ein oder zwei Tagen")
                legend(.zero, "\(none) Mal ohne Schnee")
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Von \(stat.jahre ?? years.count) Jahren: \(all) mit Schnee an allen drei Tagen, \(some) mit Schnee an ein oder zwei Tagen, \(none) ohne Schnee.")
    }

    private func legend(_ kind: Kind, _ text: String) -> some View {
        HStack(spacing: 6) {
            RoundedRectangle(cornerRadius: 3).fill(Self.color(kind)).frame(width: 13, height: 13)
            Text(text).font(.caption)
        }
    }
}

/// Snow depth of the morning at the nearest station.
struct SnowDepthCard: View {
    let station: WinterResponse.Station

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            CardTitle("Schnee am Boden", systemImage: "ruler", info: "schneehoehe")
            HStack(alignment: .top, spacing: 12) {
                Fact(label: "Schneehöhe", value: Fmt.value(station.schneehoeheCm, 0, "cm"))
                Fact(label: "Neuschnee in 24 h", value: Fmt.value(station.neuschneeCm, 0, "cm"))
            }
            Text(source).font(.caption).opacity(0.8)
        }
        .card()
    }

    private var source: String {
        var text = "DWD-Station \(station.name ?? "")"
        if let km = station.entfernungKm { text += ", \(Fmt.number(km, decimals: 0)) km" }
        if let day = Fmt.parse(station.tag) { text += ", gemessen am Morgen des \(Fmt.dayMonth(day))" }
        return text
    }
}

/// Start screen, 1 to 26 December: the answer in two sentences; the 30 years stand on the winter page.
struct ChristmasHomeCard: View {
    @ObservedObject private var store = SeasonStore.shared
    @Environment(\.openRoute) private var openRoute

    var body: some View {
        if let christmas = store.winter?.weihnachten, christmas.aktiv == true, let answer = christmas.satz {
            Button {
                openRoute(.more(.strasse))
            } label: {
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        CardTitle("Weiße Weihnacht?", systemImage: "snowflake")
                        Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).opacity(0.6)
                    }
                    Text(answer).font(.headline)
                    if let past = christmas.satzStatistik {
                        Text(past).font(.footnote).opacity(0.9)
                    }
                }
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .card()
            .accessibilityElement(children: .combine)
            .accessibilityHint("Öffnet Straße und Winter")
        }
    }
}
