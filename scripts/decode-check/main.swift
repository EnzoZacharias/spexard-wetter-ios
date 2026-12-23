// Reads answers of the weather server with the app's own types and reports every one that the app
// could not show. Without a simulator, so it runs before the build (CI) and on any machine with a
// Swift toolchain:
//
//     scripts/decode-check/run.sh SpexardWetter/Resources
//
// The folder may also hold fresh answers of a server, named like the example files
// (`mock_historie_tage.json` = `/api/v1/historie?zeitraum=tage`).
import Foundation

/// The check has no launch arguments; in the app this comes from `App/Navigation.swift` (SwiftUI).
enum LaunchArgs {
    static func value(_ name: String) -> String? { nil }
}

typealias Check = (Data) throws -> String

func check<T: Decodable>(_ type: T.Type, _ describe: @escaping (T) -> String?) -> Check {
    return { data in
        let value = try APIClient.decode(data, as: T.self)
        guard let text = describe(value) else {
            throw APIError.decoding("\(T.self): gelesen, aber ohne Inhalt")
        }
        return text
    }
}

/// Longest matching prefix of the file name wins. The closure says what was read (nil = empty).
let checks: [String: Check] = [
    "glossar": check(GlossaryResponse.self) { $0.entries.isEmpty ? nil : "\($0.entries.count) Begriffe" },
    "mock_glossar_hinweise": check(GlossaryNotesResponse.self) { "\($0.hinweise.count) Hinweise" },
    "mock_now": check(WeatherNow.self) { WeatherDerived.currentTemp($0).value.map { "\($0) Grad" } },
    "mock_hours": check(HoursResponse.self) { answer in
        let days = answer.tage?.count ?? 0
        guard answer.hours.time.count > 0, days > 0 else { return nil }
        return "\(answer.hours.time.count) Stunden, \(days) Tage"
    },
    "mock_forecast": check(ForecastResponse.self) { $0.days.isEmpty ? nil : "\($0.days.count) Tage" },
    "mock_alerts": check(AlertsResponse.self) { $0.warnungen?.status },
    "mock_nowcast": check(NowcastResponse.self) { $0.steps.isEmpty ? nil : $0.headline },
    "mock_nowcast_full": check(NowcastResponse.self) { $0.steps.isEmpty ? nil : $0.headline },
    "mock_radar": check(RadarResponse.self) { _ in "ok" },
    "mock_radar_umkreis": check(RadarSummaryResponse.self) { $0.umkreis?.text },
    "mock_bericht": check(ReportResponse.self) { $0.schlagzeile },
    "mock_gefahren_kreis": check(AlertsResponse.self) { $0.warnungen?.status },
    "mock_gefahren_matrix": check(HazardMatrixResponse.self) { _ in "ok" },
    "mock_messwerte": check(MeasurementsResponse.self) { _ in "ok" },
    "mock_meteogramm": check(MeteogramResponse.self) { _ in "ok" },
    "mock_modelle_stunden": check(ModelHoursResponse.self) { _ in "ok" },
    "mock_ensembles_temperatur": check(EnsembleTempResponse.self) { _ in "ok" },
    "mock_ensembles_regen": check(EnsembleRainResponse.self) { _ in "ok" },
    "mock_ensembles_tage": check(EnsembleDaysResponse.self) { _ in "ok" },
    "mock_trend": check(TrendResponse.self) { _ in "ok" },
    "mock_large_scale": check(LargeScaleResponse.self) { _ in "ok" },
    "mock_grosswetterlage_katalog": check(GwlCatalogResponse.self) { _ in "ok" },
    "mock_profil_sonde": check(SoundingResponse.self) { _ in "ok" },
    "mock_profil_schnitt": check(CrossSectionResponse.self) { _ in "ok" },
    "mock_verifikation": check(VerificationResponse.self) { _ in "ok" },
    "mock_status": check(StatusResponse.self) { _ in "ok" },
    "mock_umwelt": check(EnvironmentResponse.self) { _ in "ok" },
    "mock_ort": check(PlaceForecastResponse.self) { _ in "ok" },
    "mock_orte_suche": check(PlaceSearchResponse.self) { "\($0.treffer?.count ?? 0) Treffer" },
    "mock_historie": check(HistoryResponse.self) { answer in
        guard let garden = answer.garten, let station = answer.station else { return nil }
        return "\(garden.perioden?.count ?? 0) Zeiträume Garten, \(station.perioden?.count ?? 0) Station"
    },
    "mock_karten": check(MapsResponse.self) { _ in "ok" },
    "mock_boden": check(SoilResponse.self) { answer in
        guard let soil = answer.boden, let course = soil.verlauf, let gauges = answer.pegel?.orte, !gauges.isEmpty else { return nil }
        return "\(course.datum.count) Tage Boden, \(gauges.filter { $0.standCm != nil }.count) von \(gauges.count) Pegeln"
    },
    "mock_beste_zeit": check(BestTimeResponse.self) { answer in
        answer.taetigkeiten.isEmpty ? nil : answer.taetigkeiten.map { "\($0.name) \($0.fenster?.count ?? 0)" }.joined(separator: ", ")
    },
    "mock_zugweg": check(AirPathResponse.self) { answer in
        answer.hoehen.isEmpty ? "noch nicht berechnet" : answer.hoehen.map { "\($0.label): \($0.punkte.count) Stunden" }.joined(separator: ", ")
    },
    "mock_klima": check(ClimateResponse.self) { answer in
        guard answer.tag != nil, answer.monat != nil, answer.jahr != nil, let stripes = answer.streifen else { return nil }
        return "\(ClimateWords.days(answer.jahr).count) Tage, \(stripes.mittelC.count) Jahre"
    },
]

let folder = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "SpexardWetter/Resources"
let names = ((try? FileManager.default.contentsOfDirectory(atPath: folder)) ?? [])
    .filter { $0.hasSuffix(".json") }
    .sorted()
var failed = 0
var read = 0
for file in names {
    let name = String(file.dropLast(5))
    let base = name.components(separatedBy: "_szenario_").first ?? name
    let key = checks.keys.filter { base.hasPrefix($0) }.max { $0.count < $1.count }
    guard let key, let run = checks[key] else {
        print("--   \(file): kein Typ hinterlegt")
        continue
    }
    do {
        let data = try Data(contentsOf: URL(fileURLWithPath: folder + "/" + file))
        print("ok   \(file): \(try run(data))")
        read += 1
    } catch {
        print("FEHLER \(file): \(error.localizedDescription)")
        failed += 1
    }
}
print("\(read) Antworten gelesen, \(failed) nicht lesbar")

// the rules only hold for the example answers of the repository, not for fresh ones
if names.contains("mock_hours_szenario_regen.json") {
    var rules = RuleCheck(folder: folder)
    do {
        try rules.run()
    } catch {
        print("FEHLER Regeln: \(error.localizedDescription)")
        failed += 1
    }
    rules.problems.forEach { print("FEHLER Regel: \($0)") }
    failed += rules.problems.count
    print("\(rules.count) Regeln geprüft, \(rules.problems.count) verletzt")
}
exit(failed == 0 && read > 0 ? 0 : 1)
