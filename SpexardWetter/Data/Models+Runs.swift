import Foundation

// MARK: - /api/v1/modelle/laeufe

/// The last five runs (00 and 12 UTC) of ECMWF, GFS and ICON per day: does a model change its mind?
struct RunsResponse: Decodable {
    struct Run: Decodable, Identifiable {
        /// Start of the run (UTC).
        let lauf: String
        /// One value per entry of `tage`; nil = the run began later that day or does not reach it.
        let werte: [Double?]

        var id: String { lauf }

        /// "Mi 00": weekday and hour of the start in UTC, as forecasters name a run.
        var label: String {
            guard lauf.count >= 13, let day = Fmt.parse(String(lauf.prefix(10))) else { return "–" }
            return "\(Fmt.weekdayShort(day)) \(lauf.dropFirst(11).prefix(2))"
        }
    }

    struct Model: Decodable, Identifiable {
        let id: String
        let label: String
        /// The newest first.
        let laeufe: [Run]
    }

    struct Jump: Decodable {
        let datum: String
        let modell: String
        @Lenient var von: Double?
        @Lenient var auf: Double?
    }

    let generatedAt: String?
    /// "regen", "tmax", "tmin", "boeen".
    let groesse: String
    let einheit: String?
    let tage: [String]
    let modelle: [Model]
    let sprung: Jump?
    let satz: String?
    let sourceErrors: [SourceProblem]?

    /// The two cells of the largest jump: the newest run of the model and the one before.
    func inJump(model: String, run: Int, day: String) -> Bool {
        guard let sprung else { return false }
        return sprung.modell == model && sprung.datum == day && run <= 1
    }
}

enum RunQuantity: String, CaseIterable, Identifiable {
    case regen, tmax, tmin, boeen

    var id: String { rawValue }

    var label: String {
        switch self {
        case .regen: return "Regen"
        case .tmax: return "Höchst"
        case .tmin: return "Tiefst"
        case .boeen: return "Böen"
        }
    }

    var legend: String {
        switch self {
        case .regen: return "Regen in mm am Tag"
        case .tmax: return "Höchste Temperatur in °C"
        case .tmin: return "Tiefste Temperatur in °C"
        case .boeen: return "Stärkste Böe in km/h"
        }
    }

    var spokenUnit: String {
        switch self {
        case .regen: return "Millimeter"
        case .tmax, .tmin: return "Grad"
        case .boeen: return "Kilometer pro Stunde"
        }
    }

    /// Number of a small cell: one decimal only for rain below 10 mm, a dot for a dry day.
    func cell(_ value: Double?) -> String {
        guard let value, value.isFinite else { return "–" }
        guard self == .regen else { return Fmt.number(value, decimals: 0) }
        if value < 0.1 { return "·" }
        return Fmt.number(value, decimals: value < 9.95 ? 1 : 0)
    }

    var endpoint: Endpoint {
        Endpoint(path: "/api/v1/modelle/laeufe?groesse=\(rawValue)", mock: "mock_laeufe_\(rawValue)")
    }
}

// MARK: - /api/v1/modelle/ki

/// The AI model of the ECMWF (AIFS): 10 days in steps of 6 hours, no gusts.
struct AIModelResponse: Decodable {
    struct Day: Decodable {
        let datum: String
        @Lenient var tminC: Double?
        @Lenient var tmaxC: Double?
        @Lenient var regenMm: Double?
        @Lenient var windMaxKmh: Double?
    }

    struct Hours: Decodable {
        let zeit: [String]
        let tC: Series<Double>?
        let regenMm: Series<Double>?
        let windKmh: Series<Double>?
    }

    let generatedAt: String?
    let label: String?
    let lauf: String?
    let tage: [Day]
    let stunden: Hours?
    let sourceErrors: [SourceProblem]?
}

extension Endpoint {
    static let aiModel = Endpoint(path: "/api/v1/modelle/ki", mock: "mock_ki")
}
