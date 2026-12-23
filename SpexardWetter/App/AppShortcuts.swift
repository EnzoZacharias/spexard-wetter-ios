import AppIntents

// Siri and the Shortcuts app ("Hey Siri, Spexard Wetter Garten"). The intents ask the weather
// server without opening the app and answer with the sentences of `SiriAnswers`.

struct GardenTemperatureIntent: AppIntent {
    static var title: LocalizedStringResource = "Temperatur im Garten"
    static var description = IntentDescription("Sagt die Temperatur des Gartensensors und den Tiefst- und Höchstwert von heute.")

    func perform() async throws -> some IntentResult & ReturnsValue<String> & ProvidesDialog {
        let text = await SiriAnswers.loadGarden()
        return .result(value: text, dialog: "\(text)")
    }
}

struct RainSoonIntent: AppIntent {
    static var title: LocalizedStringResource = "Regen in 2 Stunden"
    static var description = IntentDescription("Sagt, ob in den nächsten zwei Stunden Regen kommt (Radar-Nowcast des DWD am Standort).")

    func perform() async throws -> some IntentResult & ReturnsValue<String> & ProvidesDialog {
        let text = await SiriAnswers.loadRain()
        return .result(value: text, dialog: "\(text)")
    }
}

struct WeatherWarningsIntent: AppIntent {
    static var title: LocalizedStringResource = "Amtliche Warnungen"
    static var description = IntentDescription("Sagt, ob der DWD für den Ort gerade warnt, und bis wann.")

    func perform() async throws -> some IntentResult & ReturnsValue<String> & ProvidesDialog {
        let text = await SiriAnswers.loadWarnings()
        return .result(value: text, dialog: "\(text)")
    }
}

struct WeatherNowIntent: AppIntent {
    static var title: LocalizedStringResource = "Wetter jetzt"
    static var description = IntentDescription("Temperatur, Himmel, Spanne von heute, Regen in den nächsten zwei Stunden und eine Warnung, falls es eine gibt.")

    func perform() async throws -> some IntentResult & ReturnsValue<String> & ProvidesDialog {
        let text = await SiriAnswers.loadWeather()
        return .result(value: text, dialog: "\(text)")
    }
}

struct EnvironmentIntent: AppIntent {
    static var title: LocalizedStringResource = "Umwelt heute"
    static var description = IntentDescription("Luftqualität, Pollenflug, UV-Index, Sonne und Mond von heute.")

    func perform() async throws -> some IntentResult & ReturnsValue<String> & ProvidesDialog {
        let text = await SiriAnswers.loadEnvironment()
        return .result(value: text, dialog: "\(text)")
    }
}

struct WeatherReportIntent: AppIntent {
    static var title: LocalizedStringResource = "Wetterbericht"
    static var description = IntentDescription("Liest die Kurzfassung des Wetterberichts für heute und morgen vor, zum Beispiel in einer Automation am Morgen.")

    func perform() async throws -> some IntentResult & ReturnsValue<String> & ProvidesDialog {
        let text = await SiriAnswers.loadReport()
        return .result(value: text, dialog: "\(text)")
    }
}

struct WeatherTomorrowIntent: AppIntent {
    static var title: LocalizedStringResource = "Wetter morgen"
    static var description = IntentDescription("Tiefst- und Höchstwert, Himmel, Regen und Böen von morgen.")

    func perform() async throws -> some IntentResult & ReturnsValue<String> & ProvidesDialog {
        let text = await SiriAnswers.loadTomorrow()
        return .result(value: text, dialog: "\(text)")
    }
}

struct RoadIceIntent: AppIntent {
    static var title: LocalizedStringResource = "Glätte auf der Straße"
    static var description = IntentDescription("Sagt, ob in den nächsten 48 Stunden Straßen oder Brücken der Umgebung glatt werden (Straßenwetter des DWD, Oktober bis April).")

    func perform() async throws -> some IntentResult & ReturnsValue<String> & ProvidesDialog {
        let text = await SiriAnswers.loadRoad()
        return .result(value: text, dialog: "\(text)")
    }
}

struct RainSumIntent: AppIntent {
    static var title: LocalizedStringResource = "Regenmenge"
    static var description = IntentDescription("Sagt, wie viel Regen in 24 Stunden und in 7 Tagen gefallen ist und was üblich wäre.")

    func perform() async throws -> some IntentResult & ReturnsValue<String> & ProvidesDialog {
        let text = await SiriAnswers.loadRainSums()
        return .result(value: text, dialog: "\(text)")
    }
}

struct RideIntent: AppIntent {
    static var title: LocalizedStringResource = "Rennrad-Fenster"
    static var description = IntentDescription("Sagt die besten Stunden zum Rennradfahren heute und morgen, mit Wind und Richtung.")

    func perform() async throws -> some IntentResult & ReturnsValue<String> & ProvidesDialog {
        let text = await SiriAnswers.loadRide()
        return .result(value: text, dialog: "\(text)")
    }
}

/// The phrases Siri knows without any setup. Every phrase names the app (Apple's rule); the app
/// shows them under Mehr → Siri & Kurzbefehle (`SiriScreen`, keep both lists the same). Ten shortcuts
/// are the most that iOS allows: a new one has to replace another.
struct SpexardShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: GardenTemperatureIntent(),
            phrases: [
                "Wie warm ist es im Garten bei \(.applicationName)",
                "\(.applicationName) Garten",
                "Temperatur im Garten mit \(.applicationName)",
            ],
            shortTitle: "Garten",
            systemImageName: "thermometer.medium"
        )
        AppShortcut(
            intent: RainSoonIntent(),
            phrases: [
                "Regnet es gleich bei \(.applicationName)",
                "\(.applicationName) Regen",
                "Kommt Regen laut \(.applicationName)",
            ],
            shortTitle: "Regen gleich?",
            systemImageName: "cloud.rain"
        )
        AppShortcut(
            intent: WeatherWarningsIntent(),
            phrases: [
                "Gibt es eine Wetterwarnung bei \(.applicationName)",
                "\(.applicationName) Warnungen",
            ],
            shortTitle: "Warnungen",
            systemImageName: "exclamationmark.triangle"
        )
        AppShortcut(
            intent: WeatherNowIntent(),
            phrases: [
                "Wie ist das Wetter bei \(.applicationName)",
                "Wetter jetzt bei \(.applicationName)",
            ],
            shortTitle: "Wetter jetzt",
            systemImageName: "cloud.sun"
        )
        AppShortcut(
            intent: WeatherTomorrowIntent(),
            phrases: [
                "\(.applicationName) morgen",
                "Wie wird das Wetter morgen bei \(.applicationName)",
            ],
            shortTitle: "Wetter morgen",
            systemImageName: "calendar"
        )
        AppShortcut(
            intent: WeatherReportIntent(),
            phrases: [
                "\(.applicationName) Bericht",
                "Lies den Wetterbericht von \(.applicationName) vor",
            ],
            shortTitle: "Wetterbericht",
            systemImageName: "newspaper"
        )
        AppShortcut(
            intent: EnvironmentIntent(),
            phrases: [
                "\(.applicationName) Pollen",
                "\(.applicationName) Umwelt",
                "Wie ist die Luft bei \(.applicationName)",
            ],
            shortTitle: "Umwelt heute",
            systemImageName: "aqi.medium"
        )
        AppShortcut(
            intent: RoadIceIntent(),
            phrases: [
                "\(.applicationName) Glätte",
                "\(.applicationName) Straße",
                "Wird es glatt laut \(.applicationName)",
            ],
            shortTitle: "Glätte?",
            systemImageName: "road.lanes"
        )
        AppShortcut(
            intent: RainSumIntent(),
            phrases: [
                "\(.applicationName) Regenmenge",
                "Wie viel hat es geregnet laut \(.applicationName)",
            ],
            shortTitle: "Regenmenge",
            systemImageName: "drop.fill"
        )
        AppShortcut(
            intent: RideIntent(),
            phrases: [
                "\(.applicationName) Rennrad",
                "Wann kann ich Rad fahren laut \(.applicationName)",
            ],
            shortTitle: "Rennrad",
            systemImageName: "bicycle"
        )
    }
}
