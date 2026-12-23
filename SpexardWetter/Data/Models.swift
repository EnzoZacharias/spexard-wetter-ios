import Foundation

/// A series from the server (`[1.2, null, 3.4]`). The server collapses a constant series into a
/// sentence ("0.0 mm in allen Stunden", "0 % in der gesamten Vorhersage"): such a value decodes as
/// `constant`, which every index then returns. Anything else unreadable decodes as an empty series
/// instead of failing the whole answer.
struct Series<T: Decodable>: Decodable {
    let values: [T?]
    /// Value of a collapsed series, else nil.
    let constant: T?
    /// The server's sentence of a collapsed series.
    let text: String?

    init(values: [T?] = []) {
        self.values = values
        constant = nil
        text = nil
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        if let list = try? container.decode([T?].self) {
            values = list
            constant = nil
            text = nil
        } else if let sentence = try? container.decode(String.self) {
            values = []
            text = sentence
            constant = Self.collapsedValue(sentence)
        } else {
            values = []
            constant = nil
            text = nil
        }
    }

    subscript(index: Int) -> T? {
        if values.indices.contains(index) { return values[index] }
        return values.isEmpty ? constant : nil
    }

    var count: Int { values.count }
    var isCollapsed: Bool { values.isEmpty && text != nil }

    /// `length` values aligned with a time axis (a collapsed series repeats its value).
    func expanded(_ length: Int) -> [T?] {
        (0..<max(length, 0)).map { self[$0] }
    }

    /// "0.0 mm in allen Stunden" -> 0 (numbers), "ja in allen ..." -> true, "keine Daten" -> nil.
    static func collapsedValue(_ text: String) -> T? {
        guard let head = Self.collapsedHead(text) else { return nil }
        if T.self == String.self { return head as? T }
        if T.self == Bool.self {
            if head == "ja" { return true as? T }
            if head == "nein" { return false as? T }
            return nil
        }
        let first = head.split(separator: " ").first.map(String.init) ?? head
        guard let number = Double(first.replacingOccurrences(of: ",", with: ".")) else { return nil }
        if T.self == Double.self { return number as? T }
        if T.self == Int.self { return Int(number.rounded()) as? T }
        return nil
    }

    private static func collapsedHead(_ text: String) -> String? {
        let trimmed = text.trimmingCharacters(in: .whitespaces)
        for marker in [" in allen ", " in der gesamten "] {
            if let range = trimmed.range(of: marker, options: .backwards) {
                let rest = trimmed[range.upperBound...]
                guard !rest.isEmpty, !rest.contains(" ") else { continue }
                return String(trimmed[..<range.lowerBound]).trimmingCharacters(in: .whitespaces)
            }
        }
        return nil
    }
}

/// A value that decodes as nil instead of failing the answer when the server sends something else
/// (a word instead of a number, a missing key).
@propertyWrapper
struct Lenient<T: Decodable>: Decodable {
    var wrappedValue: T?

    init(wrappedValue: T?) {
        self.wrappedValue = wrappedValue
    }

    init(from decoder: Decoder) throws {
        wrappedValue = try? decoder.singleValueContainer().decode(T.self)
    }
}

extension KeyedDecodingContainer {
    func decode<T>(_ type: Lenient<T>.Type, forKey key: Key) throws -> Lenient<T> {
        (try? decodeIfPresent(type, forKey: key)) ?? Lenient(wrappedValue: nil)
    }
}

/// Name of a DWD station the way people write it: the lists of the DWD know no umlauts, turn names
/// around and shout ("Guetersloh/Ems", "Lippspringe, Bad", "GUETERSLOH/EMS").
@propertyWrapper
struct StationName: Decodable {
    private var name: String?

    var wrappedValue: String? {
        get { name }
        set { name = newValue.map(Self.tidy) }
    }

    init(wrappedValue: String?) { name = wrappedValue.map(Self.tidy) }

    init(from decoder: Decoder) throws {
        self.init(wrappedValue: try? decoder.singleValueContainer().decode(String.self))
    }

    /// Only names that are known: "ue" and "oe" are often right (Coesfeld, Soest).
    private static let spellings = [
        "Guetersloh": "Gütersloh", "brueck": "brück", "Muenster": "Münster", "Duesseldorf": "Düsseldorf",
        "Koeln": "Köln", "Luedenscheid": "Lüdenscheid", "Luegde": "Lügde", "Moehne": "Möhne", "muehl": "mühl",
        "Buende": "Bünde", "Loehne": "Löhne", "Hoexter": "Höxter",
    ]

    static func tidy(_ raw: String) -> String {
        var name = raw == raw.uppercased() ? raw.capitalized : raw
        if name.hasSuffix(", Bad") { name = "Bad " + name.dropLast(5) }
        for (plain, right) in spellings { name = name.replacingOccurrences(of: plain, with: right) }
        return name
    }
}

extension KeyedDecodingContainer {
    func decode(_ type: StationName.Type, forKey key: Key) throws -> StationName {
        (try? decodeIfPresent(type, forKey: key)) ?? StationName(wrappedValue: nil)
    }
}

/// Entry of `source_errors`: a source that failed or is stale.
struct SourceProblem: Decodable, Hashable {
    let source: String?
    let message: String?
}

// MARK: - /api/v1/tools/weather_now

struct WeatherNow: Decodable {
    struct Location: Decodable {
        let label: String?
        let elevationM: Double?
    }

    struct Pair: Decodable {
        @Lenient var model: Double?
        @Lenient var measured: Double?
        @StationName var station: String?
        /// Gusts only: strongest measured gust of the last hour.
        @Lenient var measuredMax60min: Double?

        /// Measured value when there is one, else the model value.
        var best: (value: Double, measured: Bool)? {
            if let measured { return (measured, true) }
            if let model { return (model, false) }
            return nil
        }
    }

    struct Precipitation: Decodable {
        @Lenient var model15min: Double?
        @Lenient var measured10min: Double?
        @Lenient var measured60min: Double?
        @StationName var station: String?
    }

    struct Temperature: Decodable {
        let model: Double?
        let measured: Double?
        @StationName var station: String?
        /// The own outdoor sensor (Home Assistant), only while its last report is current.
        let local: Double?
    }

    struct Sky: Decodable {
        let model: String?
        let measured: String?
        @StationName var station: String?
    }

    struct Now: Decodable {
        let temperatureC: Temperature?
        let humidityPct: Pair?
        let windSpeedKmh: Pair?
        let windDirectionDeg: Pair?
        let windGustsKmh: Pair?
        let dewPointC: Pair?
        let pressureMslHpa: Pair?
        let cloudCoverPct: Pair?
        let visibilityM: Pair?
        let precipitationMm: Precipitation?
        let weather: Sky?
    }

    struct LocalSensor: Decodable {
        let name: String?
        let temperatureC: Double?
        let time: String?
        let ageMin: Int?
        let current: Bool?
    }

    let location: Location?
    let modelTime: String?
    let measuredTime: String?
    let now: Now?
    let localSensor: LocalSensor?
}

// MARK: - /api/v1/vorhersage/stunden

struct HoursResponse: Decodable {
    struct Hours: Decodable {
        let time: Series<String>
        let tC: Series<Double>
        let precipMm: Series<Double>
        let rainProbPct: Series<Double>
        let windKmh: Series<Double>
        let windDirDeg: Series<Double>
        let gustMaxKmh: Series<Double>
        /// Mean of the models (`gustMaxKmh`: the strongest one).
        let gustKmh: Series<Double>?
        let symbol: Series<Int>
        /// "kurzfrist" (ICON-D2, ECMWF, GFS, AROME, with dew point and EPS) or "global".
        let basis: Series<String>?
        /// Spread of the models.
        let tMinC: Series<Double>?
        let tMaxC: Series<Double>?
        /// Only for "kurzfrist" hours (null for "global").
        let dewPointC: Series<Double>?
        /// Wettest model.
        let precipMaxMm: Series<Double>?
        /// "1/4" = models with at least 0.1 mm / models with data.
        let wetModels: Series<String>?
        let cloudPct: Series<Double>?
        /// Sunshine minutes of the hour before (DWD MOSMIX, where it has hours).
        let sunMin: Series<Double>?
    }

    struct Sun: Decodable {
        let date: String
        let sunrise: String?
        let sunset: String?
    }

    struct Day: Decodable {
        let date: String
        @Lenient var cloudMeanPct: Double?
        @Lenient var sunH: Double?
    }

    /// The leading values of a day, decided once on the server (`tage`): every page of the website,
    /// the app, the widgets and Siri show the same rain chance, amount, gust and temperatures.
    struct LeadDay: Decodable {
        /// What the nearest station measured today since midnight.
        struct Measured: Decodable {
            let minC: Double?
            let maxC: Double?
            @StationName var station: String?
            let bis: String?
        }

        let datum: String
        let tag: Int?
        /// Today only: rain, gusts and sky count from this time on.
        let ab: String?
        /// WMO weather code.
        @Lenient var symbol: Int?
        let wetter: String?
        @Lenient var tminC: Double?
        @Lenient var tmaxC: Double?
        /// Spread of the models and of 8 in 10 ensemble runs: [lowest, highest].
        let spanneC: [Double?]?
        /// Share of the runs with at least 1 mm.
        @Lenient var regenPct: Double?
        let regenQuelle: String?
        /// The other ensemble, for the opened day.
        @Lenient var regenVergleichPct: Double?
        let regenVergleichQuelle: String?
        @Lenient var regenMm: Double?
        @Lenient var boeenKmh: Double?
        @Lenient var boeenMaxKmh: Double?
        let boeenMaxModell: String?
        @Lenient var sonneH: Double?
        let konfidenz: String?
        /// Only a tendency from this day on.
        let tendenz: Bool?
        /// The only model that reaches this day.
        let nurModell: String?
        @Lenient var gemessen: Measured?
    }

    let generatedAt: String?
    let hours: Hours
    let sun: [Sun]?
    let days: [Day]?
    /// Missing on servers before 2.0.0.dev10.
    let tage: [LeadDay]?
    let mosmixStation: String?
}

// MARK: - /api/v1/tools/weather_forecast?days=16

struct ForecastResponse: Decodable {
    struct ModelDay: Decodable {
        let tminC: Double?
        let tmaxC: Double?
        let precipMm: Double?
        let gustKmh: Double?
        let weather: String?
    }

    struct Ensemble: Decodable {
        /// P10, P50, P90
        let tmaxC: Series<Double>?
        let tminC: Series<Double>?
        let precipMm: Series<Double>?
        let rainProbPct: Double?
        let rainAnyProbPct: Double?
    }

    struct Confidence: Decodable {
        let level: String?
    }

    struct Day: Decodable {
        let date: String
        let weekday: String?
        let models: [String: ModelDay?]?
        let ecmwfEns: Ensemble?
        let confidence: Confidence?
    }

    let days: [Day]
}
