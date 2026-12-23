import SwiftUI

/// What is at the place of the air right now and how sure the place is.
struct AirThereCard: View {
    let data: AirPathResponse
    let height: AirPathResponse.Height
    let point: AirPathResponse.Point
    /// Without a connection: everything here is of an earlier time.
    let stored: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            CardTitle(stored ? "Was dort beim Abruf war" : "Was dort gerade ist", systemImage: "scope")
            if point.lat == nil {
                Text("Die Karte endet am westlichen Atlantik und am Ural. Wähle eine frühere Stunde.").font(.subheadline)
            } else {
                Text(Fmt.keepUnits(point.da?.satz ?? "Für diesen Ort liegt kein Wert vor.")).font(.subheadline.weight(.semibold))
                if let source = AirPathWords.source(point.da, reference: data.reference) { Text(source).font(.caption).opacity(0.75) }
                if let warmth = point.hoeheTemperatur {
                    Text(Fmt.keepUnits("Die Luft selbst zieht in \(height.label) Höhe und \(stored ? "hatte" : "hat") dort \(Fmt.value(warmth, 0, "°C")).")).font(.footnote)
                }
                if let sure = AirPathWords.certainty(point) { Text(Fmt.keepUnits(sure)).font(.footnote) }
                if let others = AirPathWords.othersText(AirPathWords.others(data.hoehen, except: height.id, at: point.zeit), stored: stored) {
                    Text(Fmt.keepUnits(others)).font(.footnote)
                }
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        .card()
    }
}

/// Rain on the way, and what it does not mean.
struct AirRainCard: View {
    let data: AirPathResponse
    let height: AirPathResponse.Height
    let stored: Bool

    private var text: String {
        stored ? "Ohne Verbindung ist nicht bekannt, wo gerade Niederschlag fällt." : AirPathWords.rain(data, height)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            CardTitle("Regen auf dem Weg", systemImage: "cloud.rain")
            Text(Fmt.keepUnits(text)).font(.subheadline.weight(.semibold)).fixedSize(horizontal: false, vertical: true)
            Text("Das ist keine Regenvorhersage: Luft zieht mit dem Wind ihrer Höhe, Schauer entstehen und vergehen unterwegs.")
                .font(.footnote)
                .opacity(0.85)
                .fixedSize(horizontal: false, vertical: true)
            AirPathLink(title: "Regenradar", systemImage: "map", route: .tab(.radar))
        }
        .card()
    }
}

/// Where the air of now, tomorrow and the day after was up to three days before.
struct AirMassCard: View {
    let masses: [AirPathResponse.AirMass]
    let stored: Bool
    let reference: Date

    private func title(_ mass: AirPathResponse.AirMass) -> String {
        guard stored, let arrival = Fmt.parse(mass.ankunft) else { return AirPathWords.massTitle(mass.inH) }
        return "Ankunft \(AirPathWords.hour(arrival, reference: reference))"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            CardTitle("Woher die Luft kommt", systemImage: "wind", info: "trajektorie")
            ForEach(Array(masses.enumerated()), id: \.element.id) { i, mass in
                if i > 0 { Divider().overlay(.white.opacity(0.2)) }
                VStack(alignment: .leading, spacing: 3) {
                    HStack(alignment: .firstTextBaseline) {
                        Text(mass.art ?? "Unbekannt").font(.headline)
                        Spacer(minLength: 8)
                        Text(title(mass)).font(.footnote).opacity(0.85)
                    }
                    Text(Fmt.keepUnits(stored ? AirPathWords.massWay(mass) : AirPathWords.massText(mass))).font(.footnote)
                    // the same effect is said once
                    if let effect = mass.wirkung, !masses.prefix(i).contains(where: { $0.wirkung == effect }) {
                        Text(Fmt.keepUnits(effect)).font(.footnote).opacity(0.85)
                    }
                }
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityElement(children: .combine)
            }
        }
        .card()
    }
}

/// Temperature in 1.5 km height for 48 hours: does warmer or colder air follow?
struct AirWarmthCard: View {
    let warmth: AirPathResponse.Warmth
    let reference: Date
    /// Only the hours that are still to come, without the sentence of the server.
    let stored: Bool

    private var points: [(date: Date, value: Double)] {
        (warmth.time ?? []).enumerated().compactMap { i, time in
            guard let date = Fmt.parse(time), let value = warmth.werte?[i], !stored || date > reference else { return nil }
            return (date, value)
        }
    }

    var body: some View {
        let list = points
        VStack(alignment: .leading, spacing: 10) {
            CardTitle("Wärmere oder kältere Luft?", systemImage: "thermometer.medium", info: "warmluftadvektion")
            if let text = stored ? AirPathWords.warmthLeft(list, reference: reference) : warmth.satz {
                Text(Fmt.keepUnits(text)).font(.subheadline.weight(.semibold)).fixedSize(horizontal: false, vertical: true)
            }
            if list.count > 1 { AirWarmthChart(dates: list.map(\.date), values: list.map(\.value)) }
            GlossaryNotesView(["warmluftadvektion"], compact: true)
            Text("Temperatur in 1,5 km Höhe über Spexard. Am Boden zählen dazu Sonne, Wolken und Wind.")
                .font(.caption)
                .opacity(0.75)
                .fixedSize(horizontal: false, vertical: true)
        }
        .card()
    }
}
