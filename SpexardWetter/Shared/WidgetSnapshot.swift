import Foundation

extension Endpoint {
    static let forecast7 = Endpoint(path: "/api/v1/tools/weather_forecast?days=7", mock: "mock_forecast")
}

/// Everything a widget shows, taken from the server's answers (shared by the widget extension and
/// the widget preview in the app).
struct WidgetSnapshot {
    let place: String
    let temp: Double?
    let source: CurrentTemp.Source?
    let time: Date?
    let symbol: String
    let sky: String?
    let min: Double?
    let max: Double?
    let hours: [HourItem]
    /// The next days (large widget).
    let days: [DayItem]
    /// Current station values ("Verlauf & Live").
    let live: LiveValues
    /// 3-hour columns from now on ("Verlauf & Live").
    let strip: [StripColumn]
    let rainHeadline: String?
    /// Radar nowcast at the location in 5-minute steps (measured, then forecast).
    let rainSteps: [NowcastResponse.Step]
    let rainText: String?
    let warningTitle: String?
    let warningLevel: Int?
    let warningIsPre: Bool
    /// The server's notes on conspicuous values ("Was heißt das jetzt"), stronger ones first.
    let notes: [GlossaryNote]
    let night: Bool
    /// When the answers were fetched; `offline` = stored answers.
    let stand: Date
    let offline: Bool
    /// The value is the forecast for this hour (the last measurement is too old by then).
    var forecasted = false
    /// Rain (not only drops) within the two hours.
    var rainComing = false

    /// "17:30" (measured), "Stand 17:30" (stored), "Vorhersage 19:00".
    var timeText: String {
        let clock = Fmt.time(time ?? stand)
        if forecasted { return "Vorhersage \(clock)" }
        return offline ? "Stand \(clock)" : clock
    }

    var shortPlace: String {
        place.split(separator: "-").last.map { String($0).trimmingCharacters(in: .whitespaces) } ?? place
    }

    /// The snapshot of now. Nil when not even the current values are available.
    static func load() async -> WidgetSnapshot? {
        guard let answers = await WidgetAnswers.load() else { return nil }
        return answers.snapshot(at: answers.reference)
    }
}

/// The answers of the server behind the widgets. One set serves several timeline entries: when the
/// system lets the widget wait, the hours, the night and the rain sentence still move on.
struct WidgetAnswers {
    let now: Fetched<WeatherNow>
    let hours: Fetched<HoursResponse>?
    /// Only for servers without the leading values per day.
    let forecast: ForecastResponse?
    let nowcast: NowcastResponse?
    let alerts: AlertsResponse?
    let notes: [GlossaryNote]

    /// "Now" (in the screenshots the time of the example answers).
    var reference: Date {
        guard APIClient.isMock else { return Date() }
        return Fmt.parse(APIClient.mockTime) ?? Fmt.parse(now.value.measuredTime) ?? Date()
    }

    static func load() async -> WidgetAnswers? {
        let api = APIClient()
        async let nowCall: Fetched<WeatherNow> = api.fetch(.now, timeout: 15)
        async let hoursCall: Fetched<HoursResponse> = api.fetch(.hours, timeout: 15)
        async let nowcastCall: Fetched<NowcastResponse> = api.fetch(.nowcast, timeout: 15)
        async let alertsCall: Fetched<AlertsResponse> = api.fetch(.alerts, timeout: 15)
        async let notesCall: Fetched<GlossaryNotesResponse> = api.fetch(.glossaryNotes, timeout: 15)
        guard let now = try? await nowCall else { return nil }
        let hours = try? await hoursCall
        let nowcast = try? await nowcastCall
        let alerts = try? await alertsCall
        // a stored answer older than three hours is not shown (an old frost note is not current)
        let notesAnswer = try? await notesCall
        let notes = notesAnswer.flatMap { $0.age > 3 * 3600 ? nil : $0.value.hinweise } ?? []
        var forecast: ForecastResponse?
        if hours?.value.tage == nil {
            let answer: Fetched<ForecastResponse>? = try? await api.fetch(.forecast7, timeout: 15)
            forecast = answer?.value
        }
        return WidgetAnswers(now: now, hours: hours, forecast: forecast, nowcast: nowcast?.value, alerts: alerts?.value, notes: notes)
    }

    /// Now and the next full hours.
    func timeline(hours count: Int = 4) -> [(date: Date, snapshot: WidgetSnapshot)] {
        let start = reference
        var out = [(date: start, snapshot: snapshot(at: start))]
        guard var next = Fmt.calendar.dateInterval(of: .hour, for: start)?.end else { return out }
        for _ in 0..<count {
            out.append((date: next, snapshot: snapshot(at: next)))
            next = next.addingTimeInterval(3600)
        }
        return out
    }

    func snapshot(at date: Date) -> WidgetSnapshot {
        let measured = WeatherDerived.currentTemp(now.value)
        let hourItems = WeatherDerived.hourItems(hours?.value, reference: date, limit: 6)
        // more than 75 minutes after the measurement the forecast of the hour is closer to the truth
        let old = measured.time.map { date.timeIntervalSince($0) > 75 * 60 } ?? true
        let hour = hourItems.first
        let forecasted = old && hour?.temp != nil
        let night = WeatherDerived.isNight(at: date, sun: hours?.value.sun)
        let sky = forecasted ? nil : WeatherDerived.skyText(now.value)
        let days = WeatherDerived.days(hours?.value, forecast: forecast, reference: date, current: measured.value)
        let range = WeatherDerived.todayRange(days, reference: date)
        let block = alerts?.warnungen?.running(at: date)
        let top = (block?.known ?? false) ? block?.top : nil
        let rain = rainNow(at: date)
        var out = WidgetSnapshot(
            place: now.value.location?.label ?? "Spexard",
            temp: forecasted ? hour?.temp : measured.value,
            source: forecasted ? .model : measured.source,
            time: forecasted ? hour?.id : measured.time,
            symbol: forecasted ? (hour?.symbol ?? "cloud.fill") : WeatherSymbol.name(text: sky, night: night),
            sky: sky.map { $0.prefix(1).uppercased() + $0.dropFirst() },
            min: range.min,
            max: range.max,
            hours: hourItems,
            days: Array(days.prefix(6)),
            live: LiveValues.from(now.value),
            strip: WeatherDerived.strip(hours?.value, reference: date, step: 3, count: 14),
            rainHeadline: rain?.headline,
            rainSteps: (rain?.steps ?? []).filter { $0.end > date.addingTimeInterval(-3600) },
            rainText: rain?.summary?.text,
            warningTitle: top?.title,
            warningLevel: top?.stufe,
            warningIsPre: block?.topIsPre ?? false,
            notes: notes.filter(\.isAlert) + notes.filter { !$0.isAlert },
            night: night,
            stand: now.date,
            offline: now.fromCache || (hours?.fromCache ?? false)
        )
        out.forecasted = forecasted
        out.rainComing = rain?.bringsRain ?? false
        return out
    }

    /// The radar sentence while it holds: rain sentences name times and age within half an hour,
    /// a dry one holds until the end of the nowcast.
    private func rainNow(at date: Date) -> NowcastResponse? {
        guard let nowcast, !nowcast.isOver(at: date) else { return nil }
        guard let made = Fmt.parse(nowcast.summary?.radarAnalysis) else { return nowcast }
        return nowcast.isDry || date.timeIntervalSince(made) < 45 * 60 ? nowcast : nil
    }
}
