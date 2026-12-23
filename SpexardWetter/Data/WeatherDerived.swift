import Foundation

/// What the home screen and the widgets show, picked from the server's answers (no new values:
/// only choosing the best source and aligning hours and days).

struct CurrentTemp {
    enum Source { case local, station, model }
    let value: Double?
    let source: Source?
    let time: Date?
    /// Sensor name (local) or station name (station).
    let name: String?

    var sourceText: String {
        switch source {
        case .local: return "\(name ?? "Eigener Sensor") · \(Fmt.time(time))"
        case .station: return "DWD-Station \(name ?? "") · \(Fmt.time(time))"
        case .model: return "Modell ICON-D2 · \(Fmt.time(time))"
        case nil: return "Keine aktuellen Werte"
        }
    }

    var shortSource: String {
        switch source {
        case .local: return "Sensor"
        case .station: return "DWD"
        case .model: return "Modell"
        case nil: return ""
        }
    }
}

struct HourItem: Identifiable {
    let id: Date
    let label: String
    let symbol: String
    let temp: Double?
    let rainProb: Double?
    let precip: Double?
    var wind: Double? = nil
    var windDir: Double? = nil
    var gust: Double? = nil
    var dewPoint: Double? = nil
    var cloud: Double? = nil
}

/// Sunrise or sunset inside the hourly strip.
struct SunEvent: Identifiable {
    let id: Date
    let rise: Bool
}

struct DayItem: Identifiable {
    let id: String
    let date: Date
    let label: String
    let dateLabel: String
    let symbol: String
    let tmin: Double?
    let tmax: Double?
    let rainProb: Double?
    let confidence: String?
    /// The server's record of the day (nil = values taken from `weather_forecast`, older server).
    var lead: HoursResponse.LeadDay? = nil
    /// Amount of a day without the server's record (other places).
    var modelMm: Double? = nil

    var rainMm: Double? { lead?.regenMm ?? modelMm }
    var gust: Double? { lead?.boeenKmh }
    /// "ab hier nur Tendenz"
    var tendency: Bool { lead?.tendenz == true }
    /// Lowest and highest value of models and ensemble runs, at least the day's own range.
    var spreadLow: Double? {
        guard let low = lead?.spanneC?.first ?? nil else { return tmin }
        return Swift.min(low, tmin ?? low)
    }

    var spreadHigh: Double? {
        guard let high = lead?.spanneC?.last ?? nil else { return tmax }
        return Swift.max(high, tmax ?? high)
    }

    /// "94 %" from 10 % on, else nothing (keeps the list calm).
    var rainText: String? {
        guard let p = rainProb, p >= 10 else { return nil }
        return Fmt.percent(p)
    }

    /// "6,6 mm" from 0,1 mm on, also where the chance is missing or small: the last days have only
    /// one model, and a chance counts from 1 mm on.
    var amountText: String? {
        guard let mm = rainMm, mm >= 0.1 else { return nil }
        return Fmt.precip(mm)
    }

    /// "Regen 94 %, etwa 6,6 mm", "Regen etwa 0,6 mm" or "Kein Regen zu erwarten"; nil while the
    /// server gives neither chance nor amount.
    var rainWords: String? {
        if let chance = rainText {
            return "Regen \(chance)" + (amountText.map { ", etwa \($0)" } ?? "")
        }
        if let amount = amountText { return "Regen etwa \(amount)" }
        return rainProb == nil && rainMm == nil ? nil : "Kein Regen zu erwarten"
    }

    /// Gusts worth a word: 45 km/h is where the DWD's level "stark" begins (Beaufort 6 to 7).
    var gustText: String? {
        guard let gust, gust >= 45 else { return nil }
        return "Böen bis \(Fmt.wind(gust))"
    }
}

enum WeatherDerived {
    /// The own sensor while it is current, else the DWD station, else the model (only chosen).
    static func currentTemp(_ now: WeatherNow?) -> CurrentTemp {
        if let s = now?.localSensor, s.current == true, let v = s.temperatureC {
            return CurrentTemp(value: v, source: .local, time: Fmt.parse(s.time), name: s.name)
        }
        let t = now?.now?.temperatureC
        if let v = t?.measured {
            return CurrentTemp(value: v, source: .station, time: Fmt.parse(now?.measuredTime), name: t?.station)
        }
        if let v = t?.model {
            return CurrentTemp(value: v, source: .model, time: Fmt.parse(now?.modelTime), name: nil)
        }
        return CurrentTemp(value: nil, source: nil, time: nil, name: nil)
    }

    /// Station text when it says something about the sky, else the model text.
    static func skyText(_ now: WeatherNow?) -> String? {
        let w = now?.now?.weather
        if let m = w?.measured, m.split(separator: ",").contains(where: { $0.trimmingCharacters(in: .whitespaces) != "trocken" }) {
            return m
        }
        return w?.model ?? w?.measured
    }

    static func isNight(at date: Date, sun: [HoursResponse.Sun]?) -> Bool {
        let dayKey = Self.dayKey(date)
        if let sun = sun?.first(where: { $0.date == dayKey }),
           let rise = Self.clock(sun.sunrise, on: date), let set = Self.clock(sun.sunset, on: date) {
            return date < rise || date >= set
        }
        // no sun times at hand (widgets with their own data): usual times of the month in Germany
        let month = Fmt.calendar.component(.month, from: date) - 1
        let hour = Double(Fmt.calendar.component(.hour, from: date)) + Double(Fmt.calendar.component(.minute, from: date)) / 60
        return hour < usualSunrise[month] || hour >= usualSunset[month]
    }

    private static let usualSunrise: [Double] = [8.4, 7.7, 6.7, 6.5, 5.5, 5.1, 5.4, 6.1, 6.9, 7.7, 7.6, 8.4]
    private static let usualSunset: [Double] = [16.7, 17.6, 18.5, 20.3, 21.1, 21.7, 21.6, 20.8, 19.7, 18.5, 16.7, 16.3]

    /// The next `limit` hours from the current hour on.
    static func hourItems(_ hours: HoursResponse?, reference: Date, limit: Int = 24) -> [HourItem] {
        guard let h = hours?.hours else { return [] }
        let start = Fmt.calendar.dateInterval(of: .hour, for: reference)?.start ?? reference
        var items: [HourItem] = []
        for i in 0..<h.time.count {
            guard let date = Fmt.parse(h.time[i]), date >= start else { continue }
            let night = isNight(at: date, sun: hours?.sun)
            items.append(HourItem(
                id: date,
                // the current hour by its clock time: its values are the forecast for this hour,
                // the measured "now" is the big number above
                label: Fmt.hour(date) + " Uhr",
                symbol: WeatherSymbol.name(code: h.symbol[i], night: night),
                temp: h.tC[i],
                rainProb: h.rainProbPct[i],
                precip: h.precipMm[i],
                wind: h.windKmh[i],
                windDir: h.windDirDeg[i],
                gust: h.gustMaxKmh[i],
                dewPoint: h.dewPointC?[i],
                cloud: h.cloudPct?[i]
            ))
            if items.count == limit { break }
        }
        return items
    }

    /// Sunrises and sunsets between `start` and `end` (sun times of the hourly answer).
    static func sunEvents(_ hours: HoursResponse?, from start: Date, to end: Date) -> [SunEvent] {
        var out: [SunEvent] = []
        for day in hours?.sun ?? [] {
            guard let d = Fmt.parse(day.date) else { continue }
            if let rise = clock(day.sunrise, on: d), rise > start, rise < end { out.append(SunEvent(id: rise, rise: true)) }
            if let set = clock(day.sunset, on: d), set > start, set < end { out.append(SunEvent(id: set, rise: false)) }
        }
        return out.sorted { $0.id < $1.id }
    }

    /// The days as the website shows them: the leading values of the server (`tage`), today widened to
    /// what was measured so far (station) and to the temperature of now. Older servers without
    /// `tage`: the days of `weather_forecast`.
    static func days(_ hours: HoursResponse?, forecast: ForecastResponse?, reference: Date, current: Double? = nil) -> [DayItem] {
        guard let list = hours?.tage, !list.isEmpty else { return days(forecast, reference: reference) }
        let today = dayKey(reference)
        return list.compactMap { day -> DayItem? in
            // a stored answer may start with days that are over
            guard day.datum >= today, let date = Fmt.parse(day.datum) else { return nil }
            var low = day.tminC
            var high = day.tmaxC
            if low == nil && high == nil { return nil }
            if day.datum == today {
                let measured = [day.gemessen?.minC, day.gemessen?.maxC, current].compactMap { $0 }
                if let lo = low, let seen = measured.min() { low = Swift.min(lo, seen) }
                if let hi = high, let seen = measured.max() { high = Swift.max(hi, seen) }
            }
            let symbol = day.symbol.map { WeatherSymbol.name(code: $0, night: false) }
            return DayItem(
                id: day.datum,
                date: date,
                label: Fmt.weekday(date, reference: reference),
                dateLabel: Fmt.dayMonth(date),
                symbol: symbol ?? WeatherSymbol.name(text: day.wetter, night: false),
                tmin: low,
                tmax: high,
                rainProb: day.regenPct,
                confidence: day.konfidenz,
                lead: day
            )
        }
    }

    /// Days of `weather_forecast`: ECMWF-ENS median where available, else the median of the models.
    static func days(_ forecast: ForecastResponse?, reference: Date) -> [DayItem] {
        guard let list = forecast?.days else { return [] }
        let order = ["ecmwf", "icon", "gfs", "ukmo"]
        return list.compactMap { day in
            guard let date = Fmt.parse(day.date) else { return nil }
            let models = order.compactMap { day.models?[$0] ?? nil }
            let ens = day.ecmwfEns
            let tmax = ens?.tmaxC?[1] ?? median(models.compactMap(\.tmaxC))
            let tmin = ens?.tminC?[1] ?? median(models.compactMap(\.tminC))
            if tmax == nil && tmin == nil { return nil }  // no model reaches this day
            let text = models.compactMap(\.weather).first
            return DayItem(
                id: day.date,
                date: date,
                label: Fmt.weekday(date, reference: reference),
                dateLabel: Fmt.dayMonth(date),
                symbol: WeatherSymbol.name(text: text, night: false),
                tmin: tmin,
                tmax: tmax,
                rainProb: ens?.rainAnyProbPct ?? ens?.rainProbPct,
                confidence: day.confidence?.level
            )
        }
    }

    /// Min and max of today (first day of the forecast when it is today).
    static func todayRange(_ days: [DayItem], reference: Date) -> (min: Double?, max: Double?) {
        guard let today = days.first, Fmt.calendar.isDate(today.date, inSameDayAs: reference) else { return (nil, nil) }
        return (today.tmin, today.tmax)
    }

    // MARK: helpers

    static func median(_ values: [Double]) -> Double? {
        guard !values.isEmpty else { return nil }
        let s = values.sorted()
        return s.count % 2 == 1 ? s[s.count / 2] : (s[s.count / 2 - 1] + s[s.count / 2]) / 2
    }

    static func dayKey(_ date: Date) -> String {
        let c = Fmt.calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
    }

    /// "07:25" on the day of `date`.
    static func clock(_ text: String?, on date: Date) -> Date? {
        guard let text else { return nil }
        let parts = text.split(separator: ":").compactMap { Int($0) }
        guard parts.count == 2 else { return nil }
        return Fmt.calendar.date(bySettingHour: parts[0], minute: parts[1], second: 0, of: date)
    }
}
