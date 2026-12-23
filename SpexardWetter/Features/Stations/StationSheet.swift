import SwiftUI

/// Everything one station measures, where it stands and what its height does to the temperature.
struct StationSheet: View {
    let station: StationMapResponse.Station
    let data: StationMapResponse
    let current: String
    @Environment(\.dismiss) private var dismiss

    private struct Row: Identifiable {
        let id: String
        let label: String
        let value: String
        let note: String?
    }

    private var place: String { RadarScreen.shortPlace(data.location?.label) }

    private var rows: [Row] {
        var out: [Row] = []
        for q in data.groessen {
            guard let value = station.value(q.id) else { continue }
            var text = StationWords.value(q, value)
            if q.id == "wind" { text += windText }
            var note: String?
            if let time = Fmt.parse(station.time(q.id)) {
                if q.isHourly {
                    note = "Stunde bis \(Fmt.time(time)) Uhr"
                } else if station.zeiten?[q.id] != nil {
                    note = "\(Fmt.time(time)) Uhr"
                }
            }
            out.append(Row(id: q.id, label: q.label, value: text, note: note))
            if q.id == "taupunkt", let humidity = station.value("feuchte") {
                out.append(Row(id: "feuchte", label: "Relative Feuchte", value: Fmt.percent(humidity), note: nil))
            }
        }
        return out
    }

    /// " aus Südost", ", windstill", ", wechselnde Richtung"
    private var windText: String {
        if station.value("wind") == 0 { return ", windstill" }
        if let from = station.value("windrichtung") { return " aus \(Fmt.compass(from))" }
        return station.werte.keys.contains("windrichtung") ? ", wechselnde Richtung" : ""
    }

    private var whereLine: String {
        var parts = [StationWords.whereText(station, place: place)]
        if let height = station.hoeheM { parts.append("\(Fmt.number(height, decimals: 0)) m über dem Meer") }
        if let time = Fmt.parse(station.zeit) { parts.append("gemessen um \(StationWords.clock(time, reference: data.reference))") }
        return parts.filter { !$0.isEmpty }.joined(separator: ", ")
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    Text(whereLine).font(.subheadline).fixedSize(horizontal: false, vertical: true)
                    VStack(spacing: 0) {
                        ForEach(rows) { row in
                            line(row)
                            if row.id != rows.last?.id { Divider() }
                        }
                    }
                    if let text = StationWords.heightText(station, home: data.location?.elevationM, place: place) {
                        Label(text, systemImage: "mountain.2").font(.footnote)
                    }
                    Text("Quelle: Deutscher Wetterdienst (Stationsmeldungen)").font(.caption).opacity(0.75)
                }
                .padding(20)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .navigationTitle(station.name)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Fertig") { dismiss() }
                }
            }
        }
        .presentationDetents([.medium, .large])
    }

    private func line(_ row: Row) -> some View {
        HStack(alignment: .firstTextBaseline) {
            VStack(alignment: .leading, spacing: 1) {
                Text(row.label).font(.subheadline)
                if let note = row.note { Text(note).font(.caption).opacity(0.75) }
            }
            Spacer(minLength: 12)
            Text(row.value)
                .font(.subheadline.weight(row.id == current ? .bold : .semibold).monospacedDigit())
                .multilineTextAlignment(.trailing)
        }
        .padding(.vertical, 9)
        .accessibilityElement(children: .combine)
    }
}

/// All stations of one quantity, the largest value first (also the way for VoiceOver).
struct StationListSheet: View {
    let data: StationMapResponse
    let quantity: StationMapResponse.Quantity
    @State private var search = ""
    @Environment(\.dismiss) private var dismiss

    private var place: String { RadarScreen.shortPlace(data.location?.label) }

    var body: some View {
        let ranked = Array(StationWords.ranked(data, quantity).enumerated())
        let hits = search.isEmpty ? ranked : ranked.filter { $0.element.name.localizedCaseInsensitiveContains(search) }
        NavigationStack {
            List(hits, id: \.element.id) { item in
                StationValueRow(position: item.offset + 1, station: item.element, quantity: quantity, place: place)
            }
            .listStyle(.plain)
            .searchable(text: $search, prompt: "Station suchen")
            .navigationTitle(quantity.label)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Fertig") { dismiss() }
                }
            }
        }
    }
}
