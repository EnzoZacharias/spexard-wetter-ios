import SwiftUI

/// What is at the place of the air right now and how sure the place is.
struct AirThereCard: View {
    let data: AirPathResponse
    let height: AirPathResponse.Height
    let point: AirPathResponse.Point

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            CardTitle("Was dort gerade ist", systemImage: "scope")
            if point.lat == nil {
                Text("Die Karte endet am westlichen Atlantik und am Ural. Wähle eine frühere Stunde.").font(.subheadline)
            } else {
                Text(Fmt.keepUnits(point.da?.satz ?? "Für diesen Ort liegt gerade kein Wert vor.")).font(.subheadline.weight(.semibold))
                if let source = AirPathWords.source(point.da) { Text(source).font(.caption).opacity(0.75) }
                if let warmth = point.hoeheTemperatur {
                    Text("Die Luft selbst zieht in \(height.label) Höhe und hat dort \(Fmt.value(warmth, 0, "°C")).").font(.footnote)
                }
                if let sure = AirPathWords.certainty(point) { Text(sure).font(.footnote) }
                if let others = AirPathWords.othersText(AirPathWords.others(data.hoehen, except: height.id, at: point.zeit)) {
                    Text(others).font(.footnote)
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
    @Environment(\.openRoute) private var openRoute

    private var text: String {
        if let known = data.regenAufDemWeg?.satz { return known }
        return data.regenBekannt == true
            ? "Auf dem Weg der nächsten 24 Stunden fällt gerade kein Niederschlag."
            : "Dazu liegen gerade keine Werte vor."
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            CardTitle("Regen auf dem Weg", systemImage: "cloud.rain")
            Text(Fmt.keepUnits(text)).font(.subheadline.weight(.semibold)).fixedSize(horizontal: false, vertical: true)
            Text("Das ist keine Regenvorhersage: Luft zieht mit dem Wind ihrer Höhe, Schauer entstehen und vergehen unterwegs.")
                .font(.footnote)
                .opacity(0.85)
                .fixedSize(horizontal: false, vertical: true)
            AirPathLink(title: "Regen in den nächsten 2 Stunden", systemImage: "map", route: .tab(.radar))
        }
        .card()
    }
}

/// Where the air of now, tomorrow and the day after was up to three days before.
struct AirMassCard: View {
    let masses: [AirPathResponse.AirMass]

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            CardTitle("Woher die Luft kommt", systemImage: "wind", info: "trajektorie")
            ForEach(Array(masses.enumerated()), id: \.element.id) { i, mass in
                if i > 0 { Divider().overlay(.white.opacity(0.2)) }
                VStack(alignment: .leading, spacing: 3) {
                    HStack(alignment: .firstTextBaseline) {
                        Text(mass.art ?? "Unbekannt").font(.headline)
                        Spacer(minLength: 8)
                        Text(AirPathWords.massTitle(mass.inH)).font(.footnote).opacity(0.85)
                    }
                    Text(Fmt.keepUnits(mass.satz ?? "Ihr Weg führt aus der berechneten Karte hinaus.")).font(.footnote)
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

    private var points: [(date: Date, value: Double)] {
        (warmth.time ?? []).enumerated().compactMap { i, time in
            guard let date = Fmt.parse(time), let value = warmth.werte?[i] else { return nil }
            return (date, value)
        }
    }

    var body: some View {
        let list = points
        VStack(alignment: .leading, spacing: 10) {
            CardTitle("Wärmere oder kältere Luft?", systemImage: "thermometer.medium", info: "warmluftadvektion")
            if let text = warmth.satz {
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
