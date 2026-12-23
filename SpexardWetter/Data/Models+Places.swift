import Foundation
import SwiftUI

// MARK: - /api/v1/orte/suche, /api/v1/ort

/// A place in Germany from the server's search (Open-Meteo geocoding, coordinates rounded to two
/// decimals by the server). Stored on the device only.
struct Place: Codable, Identifiable, Hashable {
    let id: Int
    let name: String
    let region: String?
    let lat: Double
    let lon: Double
    let hoeheM: Double?

    /// "lat=52.09&lon=8.74" (two decimals, point; exactly what the search gave).
    var query: String { String(format: "lat=%.2f&lon=%.2f", lat, lon) }

    /// Id of the current location of the iPhone (never stored).
    static let hereId = -1

    /// The answer for the current location does not stay on the device: its address holds the place.
    var forecastEndpoint: Endpoint { Endpoint(path: "/api/v1/ort?\(query)", mock: "mock_ort", keep: id != Place.hereId) }
}

struct PlaceSearchResponse: Decodable {
    let treffer: [Place]?
    let quelle: String?
}

extension Endpoint {
    static func placeSearch(_ text: String) -> Endpoint {
        let q = text.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed.subtracting(CharacterSet(charactersIn: "&+=?"))) ?? text
        return Endpoint(path: "/api/v1/orte/suche?q=\(q)", mock: "mock_orte_suche")
    }
}

/// The lean forecast for another place: model value of the current hour, 48 hours, 16 days and the
/// DWD warnings of its municipality (no measurements, no professional pages).
struct PlaceForecastResponse: Decodable {
    struct Info: Decodable {
        @Lenient var lat: Double?
        @Lenient var lon: Double?
        /// Model height of Open-Meteo.
        @Lenient var hoeheM: Double?
        /// Name of the DWD warn cell's place, nil when unknown.
        let name: String?
        let kreis: String?
        let land: String?
        let warnzelle: String?
        let heimat: Bool?
    }

    struct Now: Decodable {
        let zeit: String?
        @Lenient var temperaturC: Double?
        @Lenient var niederschlagMm: Double?
        @Lenient var regenWahrscheinlichkeitPct: Double?
        @Lenient var wetterCode: Int?
        let wetter: String?
        @Lenient var windKmh: Double?
        @Lenient var boeenKmh: Double?
        @Lenient var windRichtungGrad: Double?
        @Lenient var istTag: Bool?
    }

    /// 48 hours from the current one, index-aligned with `zeit`.
    struct Hours: Decodable {
        let zeit: [String]
        let temperaturC: [Double?]?
        let niederschlagMm: [Double?]?
        let regenWahrscheinlichkeitPct: [Double?]?
        let wetterCode: [Int?]?
        let windKmh: [Double?]?
        let boeenKmh: [Double?]?
        let windRichtungGrad: [Double?]?
        /// 1 = day, 0 = night.
        let istTag: [Int?]?
    }

    struct Day: Decodable, Identifiable {
        let datum: String
        @Lenient var wetterCode: Int?
        let wetter: String?
        @Lenient var maxC: Double?
        @Lenient var minC: Double?
        @Lenient var niederschlagMm: Double?
        @Lenient var regenWahrscheinlichkeitPct: Double?
        @Lenient var windMaxKmh: Double?
        @Lenient var boeenMaxKmh: Double?
        @Lenient var windRichtungGrad: Double?
        let sonnenaufgang: String?
        let sonnenuntergang: String?

        var id: String { datum }
    }

    let generatedAt: String?
    let ort: Info?
    let jetzt: Now?
    let stunden: Hours?
    let tage: [Day]?
    /// nil = not available, [] = none.
    let warnungen: [DwdWarning]?
    /// The server's notes for this place (frost, strong gusts today or tomorrow; home thresholds).
    /// Lenient like every block added later: a block the app cannot read must not blank the place.
    @Lenient var hinweise: [GlossaryNote]?
    /// DWD radar nowcast at the place for the next two hours (same summary as at home; nil = radar not available).
    @Lenient var nowcast: NowcastResponse.Summary?
    let sourceErrors: [SourceProblem]?

    /// Index of the hour that runs at `date` (0 for a fresh answer); nil when a stored answer has no
    /// hours left.
    private func hourIndex(at date: Date) -> Int? {
        guard let times = stunden?.zeit else { return nil }
        let start = Fmt.calendar.dateInterval(of: .hour, for: date)?.start ?? date
        return times.firstIndex { (Fmt.parse($0) ?? Date.distantPast) >= start }
    }

    /// The hours from `date` on as items of the hourly strip.
    func hourItems(from date: Date) -> [HourItem] {
        guard let h = stunden, let first = hourIndex(at: date) else { return [] }
        func at<T>(_ list: [T?]?, _ i: Int) -> T? {
            guard let list, list.indices.contains(i) else { return nil }
            return list[i]
        }
        return h.zeit.indices.dropFirst(first).compactMap { i -> HourItem? in
            guard let date = Fmt.parse(h.zeit[i]) else { return nil }
            let day = at(h.istTag, i).map { $0 == 1 } ?? true
            // 48 hours pass midnight twice: the new day by its weekday
            let label = Fmt.calendar.component(.hour, from: date) == 0 ? Fmt.weekdayShort(date) + " 0 Uhr" : Fmt.hour(date) + " Uhr"
            return HourItem(
                id: date,
                label: label,
                symbol: WeatherSymbol.name(code: at(h.wetterCode, i), night: !day),
                temp: at(h.temperaturC, i),
                rainProb: at(h.regenWahrscheinlichkeitPct, i),
                precip: at(h.niederschlagMm, i),
                wind: at(h.windKmh, i),
                windDir: at(h.windRichtungGrad, i),
                gust: at(h.boeenKmh, i)
            )
        }
    }

    /// The next rain of the coming 12 hours, with the website's rule (`web/src/components/orte/words.ts`):
    /// "Niederschlag ab etwa 02:00 Uhr", "Niederschlag bis etwa 18:00 Uhr" (wet now) or
    /// "In den nächsten 12 Stunden trocken". An hourly sum covers the hour before its time. Counted
    /// from `date`: a stored answer has fewer hours left.
    func rainNext(at date: Date) -> String? {
        guard let s = stunden, let first = hourIndex(at: date) else { return nil }
        let lookahead = min(12, s.zeit.count - first - 1)
        guard lookahead >= 2 else { return nil }
        let n = lookahead + 1
        func wet(_ i: Int) -> Bool {
            guard let list = s.niederschlagMm, list.indices.contains(first + i), let v = list[first + i] else { return false }
            return v >= 0.1
        }
        func clock(_ i: Int) -> String { Fmt.time(Fmt.parse(s.zeit[first + i])) }
        if wet(0) || wet(1) {
            var end = 1
            while end < n && wet(end) { end += 1 }
            return end >= n ? "Niederschlag die nächsten \(lookahead) Stunden" : "Niederschlag bis etwa \(clock(end - 1)) Uhr"
        }
        for i in 1..<n where wet(i) {
            return "Niederschlag ab etwa \(clock(i - 1)) Uhr"
        }
        // drizzle in the weather code without a measurable amount: not dry, but nothing to speak of
        let drops = (1..<n).contains { i in
            guard let codes = s.wetterCode, codes.indices.contains(first + i), let code = codes[first + i] else { return false }
            return code >= 51
        }
        if drops { return "In den nächsten \(lookahead) Stunden höchstens einzelne Tropfen" }
        return "In den nächsten \(lookahead) Stunden trocken"
    }

    /// Sunrises and sunsets inside the hours from `date` on.
    func sunEvents(from date: Date) -> [SunEvent] {
        let dates = hourItems(from: date).map(\.id)
        guard let first = dates.first, let last = dates.last else { return [] }
        var out: [SunEvent] = []
        for day in tage ?? [] {
            if let rise = Fmt.parse(day.sonnenaufgang), rise > first, rise < last { out.append(SunEvent(id: rise, rise: true)) }
            if let set = Fmt.parse(day.sonnenuntergang), set > first, set < last { out.append(SunEvent(id: set, rise: false)) }
        }
        return out
    }

    /// The record of the day of `date`.
    func day(at date: Date) -> Day? {
        let key = WeatherDerived.dayKey(date)
        return tage?.first { $0.datum == key }
    }

    func dayItems(reference: Date) -> [DayItem] {
        let today = WeatherDerived.dayKey(reference)
        return (tage ?? []).compactMap { d -> DayItem? in
            // a stored answer may start with days that are over
            guard d.datum >= today, let date = Fmt.parse(d.datum) else { return nil }
            return DayItem(
                id: d.datum,
                date: date,
                label: Fmt.weekday(date, reference: reference),
                dateLabel: Fmt.dayMonth(date),
                symbol: WeatherSymbol.name(code: d.wetterCode, night: false),
                tmin: d.minC,
                tmax: d.maxC,
                rainProb: d.regenWahrscheinlichkeitPct,
                confidence: nil,
                modelMm: d.niederschlagMm
            )
        }
    }
}

/// What the "Ort" widget shows for a place of choice (`/api/v1/ort`): the model value of the
/// current hour, today's range, the next hours and the first DWD warning of its municipality.
struct PlaceWidgetData {
    let name: String
    let temp: Double?
    let symbol: String
    let sky: String?
    let max: Double?
    let min: Double?
    let rainProb: Double?
    /// "Niederschlag ab etwa 02:00 Uhr" (next 12 hours).
    let rainNext: String?
    /// Every third hour from now (medium widget).
    let hours: [HourItem]
    let warningTitle: String?
    let warningLevel: Int?
    /// The hour the model value counts for.
    let time: Date?
    let offline: Bool

    static func load(_ place: Place) async -> PlaceWidgetData? {
        await timeline(place, hours: 0).first?.data
    }

    /// Now and the next full hours from one load: when the system lets the widget wait, the hour
    /// moves on and warnings that are over go away.
    static func timeline(_ place: Place, hours count: Int = 4) async -> [(date: Date, data: PlaceWidgetData)] {
        guard let result: Fetched<PlaceForecastResponse> = try? await APIClient().fetch(place.forecastEndpoint, timeout: 15) else { return [] }
        let start = APIClient.isMock ? (Fmt.parse(result.value.jetzt?.zeit) ?? Date()) : Date()
        var dates: [Date] = [start]
        if count > 0, let next = Fmt.calendar.dateInterval(of: .hour, for: start)?.end {
            for i in 0..<count { dates.append(next.addingTimeInterval(Double(i) * 3600)) }
        }
        var out: [(date: Date, data: PlaceWidgetData)] = []
        for date in dates {
            guard let data = PlaceWidgetData(result.value, name: place.name, offline: result.fromCache, at: date) else { continue }
            out.append((date: date, data: data))
        }
        return out
    }

    /// The answer seen at `date`; nil when it says nothing about that time any more.
    init?(_ data: PlaceForecastResponse, name: String, offline: Bool, at date: Date) {
        let items = data.hourItems(from: date)
        let today = data.day(at: date)
        if let now = data.jetzt, Fmt.parse(now.zeit).map({ date < $0.addingTimeInterval(3600) }) ?? true {
            temp = now.temperaturC
            symbol = WeatherSymbol.name(code: now.wetterCode, night: now.istTag == false)
            sky = now.wetter.map { $0.prefix(1).uppercased() + $0.dropFirst() }
            time = Fmt.parse(now.zeit)
        } else if let hour = items.first {
            // "jetzt" of the answer is over: the forecast of the running hour
            temp = hour.temp
            symbol = hour.symbol
            sky = nil
            time = hour.id
        } else {
            return nil
        }
        self.name = name
        max = today?.maxC
        min = today?.minC
        rainProb = today?.regenWahrscheinlichkeitPct
        rainNext = data.rainNext(at: date)
        hours = Array(items.enumerated().filter { $0.offset % 3 == 0 }.map { $0.element }.prefix(5))
        let top = (data.warnungen ?? [])
            .filter { !$0.isOver(at: date) }
            .max { ($0.stufe ?? 0) < ($1.stufe ?? 0) }
        warningTitle = top?.title
        warningLevel = top?.stufe
        self.offline = offline
    }
}

/// The favourite places and the chosen one, only on this device (UserDefaults). nil = home.
@MainActor
final class PlaceStore: ObservableObject {
    static let shared = PlaceStore()

    @Published private(set) var favorites: [Place] = []
    @Published private(set) var selected: Place?

    private let favoritesKey = "orteFavoriten"
    private let selectedKey = "orteAuswahl"

    private init() {
        let defaults = UserDefaults.standard
        if let data = defaults.data(forKey: favoritesKey), let list = try? JSONDecoder().decode([Place].self, from: data) {
            favorites = list
        }
        if let data = defaults.data(forKey: selectedKey), let place = try? JSONDecoder().decode(Place.self, from: data) {
            selected = place
        }
        // screenshots: `-mock -place` shows the example place
        if APIClient.isMock {
            favorites = []
            selected = nil
            if ProcessInfo.processInfo.arguments.contains("-place"), let place = Self.mockPlace {
                favorites = [place]
                selected = place
            }
        }
    }

    /// The first hit of the bundled example search.
    static var mockPlace: Place? {
        guard let url = Bundle.main.url(forResource: "mock_orte_suche", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let answer = try? APIClient.decode(data, as: PlaceSearchResponse.self) else { return nil }
        return answer.treffer?.first
    }

    func isFavorite(_ place: Place) -> Bool { favorites.contains { $0.id == place.id } }

    /// Show this place (nil = home); a chosen place goes into the favourites.
    func select(_ place: Place?) {
        selected = place
        if let place, !isFavorite(place) { favorites.append(place) }
        save()
    }

    /// Show the current location: neither a favourite nor kept for the next start.
    func showHere(_ place: Place) {
        selected = place
        save()
    }

    func toggleFavorite(_ place: Place) {
        if isFavorite(place) {
            favorites.removeAll { $0.id == place.id }
        } else {
            favorites.append(place)
        }
        save()
    }

    func remove(at offsets: IndexSet) {
        favorites.remove(atOffsets: offsets)
        save()
    }

    private func save() {
        guard !APIClient.isMock else { return }
        let defaults = UserDefaults.standard
        defaults.set(try? JSONEncoder().encode(favorites), forKey: favoritesKey)
        if let selected, selected.id != Place.hereId {
            defaults.set(try? JSONEncoder().encode(selected), forKey: selectedKey)
        } else {
            defaults.removeObject(forKey: selectedKey)
        }
    }
}
