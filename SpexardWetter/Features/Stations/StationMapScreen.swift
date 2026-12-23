import SwiftUI

/// Measurement map: what the DWD stations in and around NRW measure right now, nine quantities, the
/// ranking lists and all values of a tapped station.
struct StationMapScreen: View {
    @StateObject private var loader = Loader<StationMapResponse>()
    @AppStorage("messkarteGroesse") private var stored = "temperatur"
    @State private var quantityId: String = LaunchArgs.option ?? ""
    @State private var selected: StationMapResponse.Station?
    @State private var showAll = false

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    if loader.fromCache { OfflineBanner(date: loader.date, problem: loader.problem) }
                    if let data = loader.value {
                        content(data)
                    } else if let error = loader.error {
                        StateMessage(kind: .error, text: error) { await loader.reload() }.card()
                    } else {
                        StateMessage(kind: .loading, text: "Messwerte werden geladen …").card()
                    }
                }
                .padding(16)
            }
            .refreshable {
                Haptics.armRefresh()
                await loader.reload()
            }
            .task {
                await loader.loadIfNeeded(.stationMap, maxAge: 300)
                // screenshots: `-station <id>` opens a station, `-scrollBottom` shows the lists
                if let id = LaunchArgs.value("-station") {
                    selected = loader.value?.stationen.first { $0.id == id }
                }
                if ProcessInfo.processInfo.arguments.contains("-scrollBottom") {
                    try? await Task.sleep(nanoseconds: 700_000_000)
                    proxy.scrollTo("lists", anchor: .top)
                }
            }
        }
        .reloadOnReturn { await loader.reloadIfOld(300) }
        .screenBackground()
        .mapSwitchTitle(.messkarte)
        .sheet(item: $selected) { station in
            if let data = loader.value {
                StationSheet(station: station, data: data, current: currentId)
            }
        }
        .sheet(isPresented: $showAll) {
            if let data = loader.value, let shown = quantity(data) {
                StationListSheet(data: data, quantity: shown)
            }
        }
    }

    private var currentId: String { quantityId.isEmpty ? stored : quantityId }

    private func quantity(_ data: StationMapResponse) -> StationMapResponse.Quantity? {
        data.groessen.first { $0.id == currentId } ?? data.groessen.first
    }

    // MARK: content

    @ViewBuilder
    private func content(_ data: StationMapResponse) -> some View {
        if let q = quantity(data), !data.stationen.isEmpty {
            QuantityChips(quantities: data.groessen, current: q.id) { id in
                quantityId = id
                stored = id
                Haptics.selection()
            }
            if let satz = q.satz, !satz.isEmpty {
                Text(satz)
                    .font(.body.weight(.semibold))
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 2)
            }
            mapCard(data, q)
            rankings(data, q).id("lists")
            SourceProblemsView(data.sourceErrors)
            StandFooter(date: loader.date, fromCache: loader.fromCache, sources: footer(data))
        } else {
            StateMessage(kind: .empty, text: data.sourceErrors?.first?.message ?? "Gerade liegen keine Messwerte vor.").card()
        }
    }

    private func footer(_ data: StationMapResponse) -> String {
        (data.attribution ?? ["Quelle: Deutscher Wetterdienst (Stationsmeldungen)"]).joined(separator: " · ")
    }

    private func mapCard(_ data: StationMapResponse, _ q: StationMapResponse.Quantity) -> some View {
        let plates = Self.plates(data, q)
        let spoken = "Karte von NRW mit Messwerten: \(q.label). \(q.satz ?? "") Alle Stationen stehen in der Liste unter der Karte."
        let hasOther = plates.contains { $0.otherTime }
        return VStack(alignment: .leading, spacing: 10) {
            GeometryReader { geo in
                StationMapView(
                    size: geo.size,
                    bounds: data.map.bounds,
                    focus: Self.nrwBounds(data),
                    plates: plates,
                    home: home(data, q),
                    accessibilityText: spoken,
                    onSelect: { id in
                        selected = data.stationen.first { $0.id == id }
                        Haptics.selection()
                    }
                )
            }
            .frame(height: 400)
            .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
            VStack(alignment: .leading, spacing: 8) {
                HStack(alignment: .firstTextBaseline) {
                    Text(StationWords.measured(q, reference: data.reference) ?? "").font(.footnote.weight(.semibold))
                    Spacer(minLength: 8)
                    Text("Station antippen").font(.footnote).opacity(0.85)
                }
                if let legend = q.legend {
                    ColorClassBar(title: "\(q.label) in \(legend.unit ?? q.einheit ?? "")", legend: legend)
                } else {
                    Text("\(q.label) in \(q.einheit ?? ""), auf Meereshöhe umgerechnet").font(.caption)
                }
                if hasOther {
                    Text("Orange umrandet: zu anderer Zeit gemessen, zählt in den Listen nicht mit.")
                        .font(.caption)
                        .opacity(0.9)
                }
            }
            .padding(.horizontal, 14)
            .padding(.bottom, 14)
        }
        .cardPlate()
    }

    private func home(_ data: StationMapResponse, _ q: StationMapResponse.Quantity) -> MapMark? {
        var own: String?
        // without the unit, like the plates of the stations
        if let value = data.zuhause?.werte?[q.id] ?? nil { own = StationWords.plate(q, value) }
        return MapMark.home(latitude: data.location?.lat, longitude: data.location?.lon, label: data.location?.label, value: own)
    }

    /// The box of the stations in NRW, else the whole map.
    static func nrwBounds(_ data: StationMapResponse) -> RadarResponse.Bounds {
        let own = data.stationen.filter { $0.nrw == true }
        guard own.count > 2,
              let south = own.map(\.lat).min(), let north = own.map(\.lat).max(),
              let west = own.map(\.lon).min(), let east = own.map(\.lon).max() else { return data.map.bounds }
        return RadarResponse.Bounds(south: south, west: west, north: north, east: east)
    }

    /// The plates of the map: the first of each list in front, then from home outwards.
    static func plates(_ data: StationMapResponse, _ q: StationMapResponse.Quantity) -> [StationPlate] {
        let lists = q.listen ?? []
        let firsts = Set(lists.compactMap { $0.ids.first })
        let seconds = Set(lists.flatMap { $0.ids.dropFirst() })
        let count = Double(max(data.stationen.count, 1))
        var out: [StationPlate] = []
        for (i, station) in data.stationen.enumerated() {
            guard let value = station.value(q.id) else { continue }
            let other = StationWords.isOtherTime(station, q)
            var rank = 0.7 * (1 - Double(i) / count)
            if firsts.contains(station.id) { rank = 1 } else if seconds.contains(station.id) { rank = 0.85 }
            // dry stations wait behind the wet ones, a map of zeros hides where it rains
            if other || (q.id == "regen" && value == 0) { rank *= 0.4 }
            var text = StationWords.plate(q, value)
            if q.id == "wind", let arrow = StationWords.arrow(station) { text = "\(arrow) \(text)" }
            out.append(StationPlate(
                id: station.id,
                latitude: station.lat,
                longitude: station.lon,
                text: text,
                color: StationWords.color(q.legend, value),
                otherTime: other,
                rank: rank
            ))
        }
        return out
    }

    // MARK: lists

    private func rankings(_ data: StationMapResponse, _ q: StationMapResponse.Quantity) -> some View {
        let lists = q.listen ?? []
        return VStack(alignment: .leading, spacing: 12) {
            CardTitle(q.kurz ?? q.label, systemImage: "list.number", info: q.glossar)
            if lists.isEmpty {
                Text("Für diese Größe gibt es gerade keine Rangliste.").font(.footnote)
            }
            ForEach(lists) { list in
                RankingList(list: list, data: data, quantity: q) { selected = $0 }
            }
            Button {
                showAll = true
            } label: {
                Text("Alle \(StationWords.ranked(data, q).count) Stationen als Liste")
                    .font(.footnote.weight(.semibold))
                    .frame(maxWidth: .infinity, minHeight: 32)
            }
            .buttonStyle(.bordered)
            .tint(.white)
        }
        .card()
    }
}

/// The nine quantities as chips in one scrolling row.
struct QuantityChips: View {
    let quantities: [StationMapResponse.Quantity]
    let current: String
    let onSelect: (String) -> Void

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(quantities) { q in
                        chip(q)
                    }
                }
            }
            // the row runs to the edges of the screen, the first chip starts at the margin of the page
            .contentMargins(.horizontal, 16, for: .scrollContent)
            .onAppear { proxy.scrollTo(current, anchor: .center) }
        }
        .padding(.horizontal, -16)
    }

    private func chip(_ q: StationMapResponse.Quantity) -> some View {
        let selected = q.id == current
        return Button {
            if !selected { onSelect(q.id) }
        } label: {
            Text(q.kurz ?? q.label)
                .font(.footnote.weight(.semibold))
                .padding(.horizontal, 13)
                .frame(minHeight: 36)
                .foregroundStyle(selected ? Color(red: 0.05, green: 0.2, blue: 0.45) : Color.white)
                .background(Capsule().fill(selected ? Color.white : Color.white.opacity(0.18)))
        }
        .buttonStyle(.plain)
        .id(q.id)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

/// "Am wärmsten": the first five of a list with their value.
struct RankingList: View {
    let list: StationMapResponse.Ranking
    let data: StationMapResponse
    let quantity: StationMapResponse.Quantity
    let onSelect: (StationMapResponse.Station) -> Void

    private var stations: [StationMapResponse.Station] {
        list.ids.compactMap { id in data.stationen.first { $0.id == id } }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(list.titel).font(.subheadline.weight(.semibold)).padding(.bottom, 2)
            ForEach(Array(stations.enumerated()), id: \.element.id) { i, station in
                Button {
                    onSelect(station)
                } label: {
                    StationValueRow(position: i + 1, station: station, quantity: quantity, place: nil)
                }
                .buttonStyle(.plain)
            }
        }
    }
}

struct StationValueRow: View {
    let position: Int
    let station: StationMapResponse.Station
    let quantity: StationMapResponse.Quantity
    /// Name of the home place: adds distance and direction below the name.
    let place: String?

    var body: some View {
        let value = station.value(quantity.id)
        HStack(spacing: 10) {
            Text("\(position)").font(.footnote.monospacedDigit()).opacity(0.75).frame(width: 26, alignment: .trailing)
            VStack(alignment: .leading, spacing: 1) {
                Text(station.name).font(.subheadline)
                if let place { Text(StationWords.whereText(station, place: place)).font(.caption).opacity(0.8) }
            }
            Spacer(minLength: 8)
            if let value, let hex = StationWords.color(quantity.legend, value) {
                RoundedRectangle(cornerRadius: 3).fill(MapProbe.color(hex)).frame(width: 12, height: 12)
            }
            Text(StationWords.value(quantity, value)).font(.subheadline.weight(.semibold).monospacedDigit())
        }
        .frame(minHeight: 34)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}
