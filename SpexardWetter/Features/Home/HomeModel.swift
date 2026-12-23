import Foundation
import Observation
import WidgetKit

@Observable
final class HomeModel {
    /// The answers behind the home screen.
    enum Part: CaseIterable {
        case now, hours, forecast, alerts, nowcast, radar, report, environment
    }

    /// Why and since when a stored answer is shown.
    struct Stored: Equatable {
        let date: Date
        let problem: FetchProblem?
    }

    var now: WeatherNow?
    var hours: HoursResponse?
    private var hoursDate: Date?
    /// Only for the opened day (models and ensemble); the list of days comes with `hours`.
    var forecast: ForecastResponse?
    var alerts: AlertsResponse?
    var nowcast: NowcastResponse?
    var radarSummary: RadarSummaryResponse?
    var report: ReportResponse?
    /// Pollen, UV, air, sun and moon (nil while the server has no `/api/v1/umwelt`).
    var environment: EnvironmentResponse?
    var nowcastError: String?
    var errorText: String?
    var loading = false
    var lastUpdate: Date?
    /// Answers that come from the memory of the app, with their stand.
    private(set) var stored: [Part: Stored] = [:]
    /// The minute the screen counts from (moved on by `tick()`).
    private var clock = Date()

    @ObservationIgnored private var running: Task<Void, Never>?
    /// Counts the loads: only the newest one may say that nothing is running any more.
    @ObservationIgnored private var round = 0
    /// The server address the running load asks.
    @ObservationIgnored private var runningAddress = ""
    @ObservationIgnored private var lastTry = Date.distantPast
    /// The last load of everything (retries ask only for what failed).
    @ObservationIgnored private var lastFull = Date.distantPast
    /// Retries in a row that left something open.
    @ObservationIgnored private var retries = 0
    /// The parts the running load asks for.
    @ObservationIgnored private var wanted: Set<Part> = []
    @ObservationIgnored private var problems: [Part: String] = [:]
    private static var lastWidgetReload = Date.distantPast

    /// "Now" for the display: the real clock, or the time of the example data in mock mode.
    var reference: Date {
        if APIClient.isMock, let t = Fmt.parse(LaunchArgs.value("-time")) ?? Fmt.parse(now?.measuredTime) { return t }
        // `clock` makes the open start page move on; screens of other tabs ask in between
        return max(clock, Date())
    }

    // MARK: stored answers

    /// The parts that make the screen look current; the others name their own stand.
    private static let mainParts: [Part] = [.now, .hours, .alerts]

    /// Oldest stored answer among the main values (nil = everything is fresh).
    var offlineSince: Date? { Self.mainParts.compactMap { stored[$0]?.date }.min() }

    /// When the server gave the shown hours and days (in mock mode the time of the example data).
    var forecastStand: Date {
        if APIClient.isMock { return reference }
        return hoursDate ?? lastUpdate ?? clock
    }

    /// Why (the most common reason of the main parts).
    var offlineProblem: FetchProblem? { Self.mainParts.compactMap { stored[$0]?.problem }.first }

    // MARK: loading

    /// Loads everything, or only `parts`. Calls while a load is running wait for that one, unless
    /// the server address was changed meanwhile: then the new address is asked at once.
    @MainActor
    func load(only parts: Set<Part>? = nil) async {
        let address = ServerSettings.current
        let asked: Set<Part> = parts ?? Set(Part.allCases)
        while let current = running {
            guard address == runningAddress else {
                current.cancel()
                break
            }
            // a retry of single parts does not stand in for a load of everything
            let covered = asked.isSubset(of: wanted)
            await current.value
            if covered { return }
        }
        round += 1
        let id = round
        wanted = asked
        runningAddress = address
        let task = Task { @MainActor in
            await self.loadParts(asked)
            if self.round == id { self.running = nil }
        }
        running = task
        await task.value
    }

    /// Coming back to the app: a load when the last one is older than `maxAge`.
    @MainActor
    func loadIfOld(maxAge: TimeInterval = 300) async {
        clock = Date()
        if let lastUpdate, Date().timeIntervalSince(lastUpdate) < maxAge, stored.isEmpty { return }
        guard Date().timeIntervalSince(lastTry) > 20 else { return }
        await load()
    }

    /// Every minute while the screen is open: the hours, "Heute" and day or night move on, and the
    /// answers are asked again after ten minutes. What failed is asked again on its own after 1, 2, 4
    /// and then every 5 minutes, so one dead source does not make the app reload everything.
    @MainActor
    func tick() async {
        clock = Date()
        guard !APIClient.isMock else { return }
        if Date().timeIntervalSince(lastFull) >= 600 {
            await load()
            return
        }
        let failed = Set(stored.keys).union(problems.keys)
        guard !failed.isEmpty else { return }
        let pause: TimeInterval = min(60 * pow(2, Double(min(retries, 3))), 300)
        // the loop wakes a second after the full minute
        if Date().timeIntervalSince(lastTry) >= pause - 5 { await load(only: failed) }
    }

    @MainActor
    private func loadParts(_ parts: Set<Part>) async {
        let full = parts.count == Part.allCases.count
        loading = true
        lastTry = Date()
        if full { lastFull = lastTry }
        clock = Date()
        // a load that was replaced leaves the state to its successor
        defer { if !Task.isCancelled { loading = false } }
        showStored()
        let api = APIClient()
        // every answer appears as soon as it is there: a slow one holds nothing back
        async let a: Bool = part(.now, api, .now) { (value: WeatherNow) in self.now = value }
        async let b: Bool = part(.hours, api, .hours) { (value: HoursResponse) in self.hours = value }
        async let c: Bool = part(.forecast, api, .forecast16) { (value: ForecastResponse) in self.forecast = value }
        async let d: Bool = part(.alerts, api, .alerts) { (value: AlertsResponse) in self.alerts = value }
        async let e: Bool = part(.nowcast, api, .nowcast) { (value: NowcastResponse) in self.nowcast = value }
        async let f: Bool = part(.radar, api, .radarSummary) { (value: RadarSummaryResponse) in self.radarSummary = value }
        async let g: Bool = part(.report, api, ReportKind.heute.endpoint) { (value: ReportResponse) in self.report = value }
        async let h: Bool = part(.environment, api, .environment) { (value: EnvironmentResponse) in self.environment = value }
        let fresh: [Bool] = await [a, b, c, d, e, f, g, h]
        guard !Task.isCancelled else { return }
        dropOutdated()
        retries = full || (stored.isEmpty && problems.isEmpty) ? 0 : retries + 1
        // without `tage` (older server) the days come from the forecast
        let needed: [Part] = hours?.tage == nil ? [.now, .hours, .forecast] : [.now, .hours]
        let texts = Set(needed.compactMap { problems[$0] })
        errorText = texts.isEmpty ? nil : texts.sorted().joined(separator: "\n")
        if fresh.contains(true) {
            if lastUpdate == nil || parts.isSuperset(of: Self.mainParts) { lastUpdate = Date() }
            Haptics.refreshed()
            reloadWidgets()
        }
    }

    /// First start of the app: the stored answers right away, the server's after.
    @MainActor
    private func showStored() {
        if now == nil { now = keep(.now, .now) }
        if hours == nil { hours = keep(.hours, .hours) }
        if forecast == nil { forecast = keep(.forecast, .forecast16) }
        if alerts == nil { alerts = keep(.alerts, .alerts) }
        if nowcast == nil { nowcast = keep(.nowcast, .nowcast) }
    }

    @MainActor
    private func keep<T: Decodable>(_ part: Part, _ endpoint: Endpoint) -> T? {
        guard let answer: Fetched<T> = APIClient.cached(endpoint) else { return nil }
        // young answers appear without a word, the fresh ones follow in a moment
        if answer.age > 900 { stored[part] = Stored(date: answer.date, problem: .asking) }
        if part == .hours { hoursDate = answer.date }
        return answer.value
    }

    /// Asks for one part; true when the server gave a fresh answer.
    @MainActor
    private func part<T: Decodable>(_ part: Part, _ api: APIClient, _ endpoint: Endpoint, _ set: @MainActor (T) -> Void) async -> Bool {
        guard wanted.contains(part) else { return false }
        do {
            let answer: Fetched<T> = try await api.fetch(endpoint)
            // answers of an address that was replaced meanwhile do not count
            guard !Task.isCancelled else { return false }
            set(answer.value)
            if part == .hours { hoursDate = answer.date }
            stored[part] = answer.fromCache ? Stored(date: answer.date, problem: answer.problem) : nil
            problems[part] = nil
            if part == .nowcast { nowcastError = nil }
            return !answer.fromCache
        } catch {
            if !APIClient.isCancellation(error) {
                problems[part] = error.localizedDescription
                if part == .nowcast { nowcastError = error.localizedDescription }
            }
            return false
        }
    }

    /// Stored answers that say nothing about now any more.
    @MainActor
    private func dropOutdated() {
        func age(_ part: Part) -> TimeInterval { stored[part].map { Date().timeIntervalSince($0.date) } ?? 0 }
        if age(.radar) > 1800 { radarSummary = nil }
        if age(.environment) > 12 * 3600 { environment = nil }
        if age(.report) > 24 * 3600 { report = nil }
    }

    /// The widgets ask the server themselves: at most every 15 minutes because of the app.
    private func reloadWidgets() {
        guard !APIClient.isMock, Date().timeIntervalSince(Self.lastWidgetReload) > 900 else { return }
        Self.lastWidgetReload = Date()
        WidgetCenter.shared.reloadAllTimelines()
    }

    // MARK: warnings and rain

    /// The warnings that still run.
    var warningBlock: WarningBlock? { alerts?.warnungen?.running(at: reference) }

    /// The warning block when it has something for the banner.
    var bannerBlock: WarningBlock? {
        guard let block = warningBlock, block.known, block.top != nil else { return nil }
        return block
    }

    /// The radar nowcast while its two hours are not over.
    var currentNowcast: NowcastResponse? {
        guard let nowcast, !nowcast.isOver(at: reference) else { return nil }
        return nowcast
    }

    /// Why there is no radar: the error, or that the last answer is too old.
    var nowcastProblem: String? {
        if let nowcast, nowcast.isOver(at: reference), let last = Fmt.parse(nowcast.summary?.radarAnalysis) {
            return "Das letzte Radarbild ist von \(Fmt.relativeDateTime(last, reference: reference)). Für jetzt sagt es nichts mehr."
        }
        return nowcastError
    }

    // MARK: current

    var locationLabel: String { now?.location?.label ?? "Spexard" }

    var currentTemp: CurrentTemp { WeatherDerived.currentTemp(now) }

    var skyText: String? { WeatherDerived.skyText(now) }

    var isNight: Bool { isNight(at: reference) }

    func isNight(at date: Date) -> Bool { WeatherDerived.isNight(at: date, sun: hours?.sun) }

    var todaySun: HoursResponse.Sun? {
        let key = WeatherDerived.dayKey(reference)
        return hours?.sun?.first { $0.date == key }
    }

    var todayRange: (min: Double?, max: Double?) { WeatherDerived.todayRange(days, reference: reference) }

    // MARK: hours and days

    var hourItems: [HourItem] { WeatherDerived.hourItems(hours, reference: reference, limit: 48) }

    var sunEvents: [SunEvent] {
        let items = hourItems
        guard let first = items.first?.id, let last = items.last?.id else { return [] }
        return WeatherDerived.sunEvents(hours, from: first, to: last)
    }

    var days: [DayItem] {
        WeatherDerived.days(hours, forecast: forecast, reference: reference, current: currentTemp.value)
    }

    /// Range of all daily values with their spread (for the temperature bars).
    var daysRange: ClosedRange<Double> {
        let values = days.flatMap { [$0.spreadLow, $0.spreadHigh] }.compactMap { $0 }
        guard let lo = values.min(), let hi = values.max(), hi > lo else { return 0...1 }
        return lo...hi
    }
}
