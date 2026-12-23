import Foundation

// MARK: - /api/v1/zugweg

/// Where the air is right now that arrives in the next 48 hours, for three heights: calculated
/// backwards by the server with the wind of the GFS model.
struct AirPathResponse: Decodable {
    struct Run: Decodable {
        /// "GFS Lauf 12 UTC"
        let label: String?
    }

    struct Map: Decodable {
        let bounds: RadarResponse.Bounds
    }

    /// What is at the place of the air at the moment.
    struct There: Decodable {
        /// "gemessen" (station of the DWD) or "modell" (GFS).
        let art: String?
        let station: String?
        @Lenient var entfernungKm: Double?
        let zeit: String?
        /// Measured: mm in the last hour, model: mm/h.
        @Lenient var regen: Double?
        let satz: String?
    }

    /// The air that arrives at a full hour; without coordinates it comes from outside the map.
    struct Point: Decodable, Identifiable {
        let zeit: String
        let lat: Double?
        let lon: Double?
        @Lenient var km: Double?
        let richtung: String?
        let ort: String?
        /// In about two of three cases the true place is nearer than this.
        @Lenient var unsicherKm: Double?
        @Lenient var laufDavorKm: Double?
        /// No connection to the air of the hour before.
        let abgerissen: Bool?
        @Lenient var hoeheTemperatur: Double?
        @Lenient var da: There?
        /// Way from now to the arrival as `[lat, lon]`.
        let weg: [[Double]]?
        let satz: String?

        var id: String { zeit }
        var arrival: Date? { Fmt.parse(zeit) }

        /// It rains or snows there right now.
        var isWet: Bool { (da?.regen ?? 0) >= 0.1 }
    }

    struct Height: Decodable, Identifiable {
        let id: String
        /// "1,5 km"
        let label: String
        let wofuer: String?
        /// The nearest wet hour of the next 24 in this height.
        @Lenient var regenAufDemWeg: Rain?
        let punkte: [Point]
    }

    struct Rain: Decodable {
        let satz: String?
    }

    /// Where the air of an arrival was one, two and three days before.
    struct AirMass: Decodable, Identifiable {
        struct Stop: Decodable, Identifiable {
            let vorH: Int
            let ort: String?
            let meer: Bool?
            @Lenient var temperatur: Double?

            var id: Int { vorH }
        }

        let ankunft: String?
        let inH: Int
        let art: String?
        @Lenient var meerAnteil: Double?
        @Lenient var temperatur: Double?
        let stationen: [Stop]?
        let satz: String?
        let wirkung: String?

        var id: Int { inH }
    }

    /// Temperature of the air in 1.5 km height above the location.
    struct Warmth: Decodable {
        /// "warm" | "kalt" | ...
        let art: String?
        let satz: String?
        let time: [String]?
        let werte: Series<Double>?
    }

    let generatedAt: String?
    let location: MapsResponse.Location?
    @Lenient var run: Run?
    let stand: String?
    let map: Map
    let hoehen: [Height]
    /// For 1.5 km, every height has its own.
    @Lenient var regenAufDemWeg: Rain?
    let regenBekannt: Bool?
    let luftmasse: [AirMass]?
    @Lenient var temperatur: Warmth?
    let sourceErrors: [SourceProblem]?
    let attribution: [String]?

    var reference: Date { APIClient.reference(stand ?? generatedAt) }

    /// The "jetzt" of the server's sentences.
    var told: Date? { Fmt.parse(stand ?? generatedAt) }
}

extension AirPathResponse.Height {
    /// The hours that are still to come (a stored answer begins in the past).
    func coming(at reference: Date) -> [AirPathResponse.Point] {
        punkte.filter { point in
            guard let arrival = point.arrival else { return false }
            return arrival > reference
        }
    }
}

/// Lines and boxes of the air path in degrees, for the map.
enum AirPathShape {
    struct Spot: Equatable {
        let lat: Double
        let lon: Double
    }

    /// The path of a height as lines that begin at home: a new one where the air is torn apart or comes
    /// from outside the map.
    static func lines(_ points: [AirPathResponse.Point], home: Spot?) -> [[Spot]] {
        var out: [[Spot]] = [home.map { [$0] } ?? []]
        for point in points {
            guard let lat = point.lat, let lon = point.lon else {
                out.append([])
                continue
            }
            if point.abgerissen == true { out.append([]) }
            out[out.count - 1].append(Spot(lat: lat, lon: lon))
        }
        return out.filter { $0.count > 1 }
    }

    /// The way of one hour from now to the arrival.
    static func way(_ point: AirPathResponse.Point) -> [Spot] {
        (point.weg ?? []).compactMap { $0.count == 2 ? Spot(lat: $0[0], lon: $0[1]) : nil }
    }

    /// The box around the spots with some room, at least 3 degrees high and 5 wide.
    static func box(_ spots: [Spot]) -> RadarResponse.Bounds? {
        guard let south = spots.map(\.lat).min(), let north = spots.map(\.lat).max(),
              let west = spots.map(\.lon).min(), let east = spots.map(\.lon).max() else { return nil }
        let high = max(north - south, 3) * 0.6
        let wide = max(east - west, 5) * 0.6
        let middle = Spot(lat: (north + south) / 2, lon: (east + west) / 2)
        return RadarResponse.Bounds(south: middle.lat - high, west: middle.lon - wide, north: middle.lat + high, east: middle.lon + wide)
    }

    /// What the map opens with: home and the air of the next 12 hours, up to 24 hours if it is not far.
    static func opening(_ points: [AirPathResponse.Point], home: Spot?, reference: Date) -> RadarResponse.Bounds? {
        var spots = home.map { [$0] } ?? []
        for point in points {
            guard let lat = point.lat, let lon = point.lon, let arrival = point.arrival else { continue }
            let hours = arrival.timeIntervalSince(reference) / 3600
            if hours <= 12 || (hours <= 24 && (point.km ?? .infinity) <= 900) { spots.append(Spot(lat: lat, lon: lon)) }
        }
        return box(spots)
    }
}

extension Endpoint {
    static let airPath = Endpoint(path: "/api/v1/zugweg", mock: "mock_zugweg")
}

/// Choice and texts of the air path that need no view.
enum AirPathWords {
    /// The height the page opens with: rain moves with this wind.
    static let firstHeight = "mitte"
    private static let firstHours: Double = 6

    /// The hour the page opens with: the air that arrives in about six hours, if its place is known.
    static func firstIndex(_ points: [AirPathResponse.Point], reference: Date) -> Int {
        var best = 0
        var distance = Double.infinity
        for (i, point) in points.enumerated() {
            guard point.lat != nil, let arrival = point.arrival else { continue }
            let off = abs(arrival.timeIntervalSince(reference) / 3600 - firstHours)
            if off < distance { (best, distance) = (i, off) }
        }
        return best
    }

    /// "21 Uhr", on other days "Do 3 Uhr".
    static func hour(_ date: Date, reference: Date) -> String {
        let hour = "\(Fmt.calendar.component(.hour, from: date))\u{00A0}Uhr"
        return Fmt.calendar.isDate(date, inSameDayAs: reference) ? hour : "\(Fmt.weekdayShort(date)) \(hour)"
    }

    /// "um 5 Uhr", "morgen um 5 Uhr", "gestern um 17:43 Uhr", "am Freitag um 5 Uhr"
    static func clock(_ date: Date, reference: Date) -> String {
        let full = Fmt.calendar.component(.minute, from: date) == 0
        let time = "um \(full ? "\(Fmt.calendar.component(.hour, from: date))" : Fmt.time(date))\u{00A0}Uhr"
        let from = Fmt.calendar.startOfDay(for: reference)
        switch Fmt.calendar.dateComponents([.day], from: from, to: Fmt.calendar.startOfDay(for: date)).day ?? 0 {
        case 0: return time
        case 1: return "morgen \(time)"
        case -1: return "gestern \(time)"
        default: return "am \(Fmt.weekdayName(date)) \(time)"
        }
    }

    /// The main sentence of an hour. "Morgen" and "liegt jetzt" of a stored answer count from the time it
    /// was `told`, so there both are said again for the clock of today.
    static func sentence(_ point: AirPathResponse.Point, told: Date?, reference: Date) -> String? {
        guard let told, let arrival = point.arrival else { return point.satz }
        let place: String
        if let text = point.satz, let cut = text.range(of: " hier ist, liegt jetzt ") {
            place = String(text[cut.upperBound...])
        } else if let km = point.km, let direction = point.richtung {
            place = "\(Fmt.value(km, 0, "km")) im \(direction)."
        } else {
            return nil
        }
        return "Was \(clock(arrival, reference: reference)) hier ist, lag \(clock(told, reference: reference)) \(place)"
    }

    /// "in 6 Stunden"
    static func ahead(_ date: Date, reference: Date) -> String {
        let hours = max(1, Int((date.timeIntervalSince(reference) / 3600).rounded()))
        return hours == 1 ? "in 1 Stunde" : "in \(hours) Stunden"
    }

    /// Midnight first, then noon, then 6 and 18 o'clock: the order in which hours get a label. Nil = none.
    static func rank(_ date: Date) -> Int? {
        switch Fmt.calendar.component(.hour, from: date) {
        case 0: return 0
        case 12: return 1
        case 6, 18: return 2
        default: return nil
        }
    }

    /// Where the measured or calculated value comes from.
    static func source(_ there: AirPathResponse.There?, reference: Date) -> String? {
        guard let there else { return nil }
        if there.art == "modell" { return "Berechnet vom Modell GFS. Messwerte gibt es hier nur aus NRW und der Umgebung." }
        var text = "Gemessen"
        if let time = Fmt.parse(there.zeit) { text += " \(clock(time, reference: reference))" }
        if let km = there.entfernungKm { text += ", \(Fmt.value(km, 0, "km")) neben dem berechneten Ort" }
        return text + "."
    }

    /// Temperature of the air there and, known for 1.5 km only, at its arrival: the two may differ a lot.
    static func warmth(_ data: AirPathResponse, _ height: AirPathResponse.Height, _ point: AirPathResponse.Point, stored: Bool) -> String? {
        guard let there = point.hoeheTemperatur else { return nil }
        let start = "Die Luft, die hier in \(height.label) Höhe ankommt, \(stored ? "hatte" : "hat") dort \(Fmt.value(there, 0, "°C"))"
        let why = "Unterwegs ändert sich das: Sinkt Luft, wird sie wärmer, steigt sie, wird sie kälter."
        guard height.id == firstHeight, let course = data.temperatur, let i = course.time?.firstIndex(of: point.zeit),
              let here = course.werte?[i] else { return "\(start). \(why)" }
        if here.rounded() == there.rounded() { return "\(start), bei der Ankunft etwa genauso viel." }
        return "\(start), bei der Ankunft \(Fmt.value(here, 0, "°C")). \(why)"
    }

    /// How sure the place is, and what the run before said.
    static func certainty(_ point: AirPathResponse.Point) -> String? {
        guard let off = point.unsicherKm else { return nil }
        var text = "In etwa zwei von drei Fällen stimmt der Ort auf \(Fmt.value(off, 0, "km")) genau, so groß ist der Kreis auf der Karte."
        if let before = point.laufDavorKm {
            text += before < 10
                ? " Der Lauf davor sah die Luft an derselben Stelle."
                : " Der Lauf davor sah sie \(Fmt.value(roundKm(before), 0, "km")) daneben."
        }
        return text
    }

    /// No false precision: tens below 100 km, fifties below 1000 km, then hundreds.
    static func roundKm(_ km: Double) -> Double {
        let step: Double = km < 100 ? 10 : (km < 1000 ? 50 : 100)
        return max((km / step).rounded() * step, 10)
    }

    /// The air of the same hour in the other heights comes from somewhere else.
    static func others(_ heights: [AirPathResponse.Height], except id: String, at zeit: String) -> [(height: AirPathResponse.Height, point: AirPathResponse.Point)] {
        heights.compactMap { height in
            guard height.id != id, let point = height.punkte.first(where: { $0.zeit == zeit }), point.lat != nil else { return nil }
            return (height, point)
        }
    }

    static func othersText(_ others: [(height: AirPathResponse.Height, point: AirPathResponse.Point)], stored: Bool) -> String? {
        guard !others.isEmpty else { return nil }
        let parts = others.map { item in
            "\(Fmt.value(item.point.km, 0, "km")) im \(item.point.richtung ?? "") (\(item.height.label) Höhe)"
        }
        return "Zur selben Stunde kommt in anderen Höhen andere Luft an. Sie \(stored ? "war beim Abruf" : "ist jetzt") \(parts.joined(separator: " und "))."
    }

    /// Rain on the way of the chosen height; a dry one names the heights that are wet.
    static func rain(_ data: AirPathResponse, _ height: AirPathResponse.Height) -> String {
        func known(_ height: AirPathResponse.Height) -> String? {
            height.regenAufDemWeg?.satz ?? (height.id == firstHeight ? data.regenAufDemWeg?.satz : nil)
        }
        if let text = known(height) { return text }
        guard data.regenBekannt == true else { return "Dazu liegen gerade keine Werte vor." }
        let dry = "Die Luft der nächsten 24 Stunden in \(height.label) Höhe zieht gerade nirgends durch Niederschlag."
        let wet = data.hoehen.filter { known($0) != nil }.map(\.label)
        return wet.isEmpty ? dry : "\(dry) In \(wet.joined(separator: " und ")) Höhe ist das anders: Wähle sie über der Karte."
    }

    /// The sentence without the kind of air at its end, which stands above it already:
    /// "... Sie zog nur über Land: Festlandsluft." becomes "... Sie zog nur über Land."
    static func massText(_ mass: AirPathResponse.AirMass) -> String {
        guard let text = mass.satz else { return "Ihr Weg führt aus der berechneten Karte hinaus." }
        guard let kind = mass.art, text.hasSuffix(": \(kind).") else { return text }
        return String(text.dropLast(kind.count + 3)) + "."
    }

    /// The way of the air counted back from its arrival: right at any time, unlike the "jetzt" and "gestern"
    /// in the sentence of a stored answer.
    static func massWay(_ mass: AirPathResponse.AirMass) -> String {
        let stops = (mass.stationen ?? []).filter { $0.ort != nil }.sorted { $0.vorH > $1.vorH }
        guard !stops.isEmpty else { return "Ihr Weg führt aus der berechneten Karte hinaus." }
        let parts = stops.enumerated().map { i, stop in
            let days = stop.vorH / 24
            return "\(days)\u{00A0}\(days == 1 ? "Tag" : "Tage") \(i == 0 ? "vor der Ankunft" : "vorher") \(stop.ort ?? "")"
        }
        return "Ihr Weg: \(parts.joined(separator: ", "))."
    }

    /// In a stored answer the air that has arrived meanwhile falls away.
    static func masses(_ all: [AirPathResponse.AirMass]?, stored: Bool, reference: Date) -> [AirPathResponse.AirMass] {
        guard stored else { return all ?? [] }
        return (all ?? []).filter { mass in
            guard let arrival = Fmt.parse(mass.ankunft) else { return false }
            return arrival > reference
        }
    }

    /// First and last hour that are left of a stored course in 1.5 km height.
    static func warmthLeft(_ list: [(date: Date, value: Double)], reference: Date) -> String? {
        guard list.count > 1, let first = list.first, let last = list.last else { return nil }
        let from = "\(clock(first.date, reference: reference)) \(Fmt.value(first.value, 0, "°C"))"
        return "In 1,5 km Höhe hat die Luft \(from) und \(clock(last.date, reference: reference)) \(Fmt.value(last.value, 0, "°C"))."
    }

    /// "GFS (Lauf 12 UTC)" from the label "GFS Lauf 12 UTC".
    static func run(_ label: String?) -> String {
        guard let label else { return "GFS" }
        return label.hasPrefix("GFS ") ? "GFS (\(label.dropFirst(4)))" : "GFS (\(label))"
    }

    static func massTitle(_ hours: Int) -> String { hours == 0 ? "Jetzt" : "In \(hours) Stunden" }
}
