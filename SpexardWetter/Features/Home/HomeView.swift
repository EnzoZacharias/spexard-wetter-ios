import SwiftUI

struct HomeView: View {
    let model: HomeModel
    var openTab: (AppTab) -> Void = { _ in }
    /// Short start page: only now, rain, hours, days and the report (Einstellungen → Startseite).
    @AppStorage(HomeStyle.key) private var short = ProcessInfo.processInfo.arguments.contains("-einfach")
    @State private var showSettings = false
    @State private var showWarnings = false
    @State private var showPlaces = false
    @State private var selectedDay: DaySelection?
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.openRoute) private var openRoute

    /// Everything beyond the everyday questions: first what is unusual, then the values of now, then
    /// what is nice to know.
    @ViewBuilder
    private var details: some View {
        AttentionCard().id("auffaellig")
        NowDetailsCard(now: model.now, sun: model.todaySun)
        RideCard(refreshed: model.lastUpdate).id("rennrad")
        ChristmasHomeCard().id("winter")
        if let environment = model.environment {
            EnvironmentHomeCard(data: environment) { openRoute(.more(.umwelt)) }
                .id("umwelt")
        }
    }

    private static let scrollToDays = ProcessInfo.processInfo.arguments.contains("-scrollDays")

    var body: some View {
        NavigationStack {
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(spacing: 16) {
                        if let block = model.bannerBlock {
                            WarningBanner(block: block, reference: model.reference) { showWarnings = true }
                                .padding(.top, 4)
                        }
                        Button {
                            openRoute(.more(.messwerte))
                        } label: {
                            CurrentHeader(model: model).contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityHint("Öffnet die Messwerte der Stationen")
                        if let since = model.offlineSince {
                            OfflineBanner(date: since, problem: model.offlineProblem)
                        }
                        if let error = model.errorText {
                            ErrorCard(text: error, retry: { await model.load() }) { showSettings = true }
                        }
                        RoadHomeRow(officialIce: model.warningBlock?.warnsOfIce == true)
                        RainNowcastCard(
                            nowcast: model.currentNowcast,
                            error: model.nowcastProblem,
                            surroundings: model.radarSummary?.umkreis?.text
                        ) { openTab(.radar) }
                        HourlyStrip(items: model.hourItems, sunEvents: model.sunEvents) { openRoute(.more(.meteogramm)) }
                            .id("stunden")
                        DailyList(
                            items: model.days,
                            range: model.daysRange,
                            onSelect: { selectedDay = DaySelection(id: $0) },
                            more: { openRoute(.more(.trend)) },
                            showAll: Self.scrollToDays
                        )
                            .id("days")
                        if let report = model.report {
                            ReportTeaser(report: report) { openTab(.bericht) }
                        }
                        if !short { details }
                        Footer(lastUpdate: model.lastUpdate).id("ende")
                    }
                    .padding(.horizontal, 16)
                    .padding(.bottom, 24)
                    .foregroundStyle(.white)
                }
                .scrollIndicators(.hidden)
                .refreshable {
                    Haptics.armRefresh()
                    await model.load()
                }
                .task {
                    if ServerSettings.current.isEmpty && !APIClient.isMock {
                        showSettings = true
                    }
                    if model.lastUpdate == nil { await model.load() }
                    // screenshots: `-placeSearch "Bad Salzuflen"` opens the place list with the hits
                    if LaunchArgs.value("-placeSearch") != nil { showPlaces = true }
                    if ProcessInfo.processInfo.arguments.contains("-einstellungen") { showSettings = true }
                    if ProcessInfo.processInfo.arguments.contains("-myLocation") { showPlaces = true }
                    if let day = LaunchArgs.value("-showDay") {
                        selectedDay = DaySelection(id: day)
                    }
                    if Self.scrollToDays {
                        try? await Task.sleep(nanoseconds: 300_000_000)
                        proxy.scrollTo("days", anchor: .top)
                    }
                    // screenshots: `-scrollTo stunden` or `-scrollTo ende` shows that card
                    if let target = LaunchArgs.value("-scrollTo") {
                        try? await Task.sleep(nanoseconds: 1_200_000_000)
                        proxy.scrollTo(target, anchor: .top)
                    }
                    // screenshots: `-scrollUmwelt` shows the Umwelt card
                    if ProcessInfo.processInfo.arguments.contains("-scrollUmwelt") {
                        try? await Task.sleep(nanoseconds: 300_000_000)
                        proxy.scrollTo("umwelt", anchor: .top)
                    }
                }
            }
            .screenBackground()
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    PlaceButton(title: model.locationLabel) { showPlaces = true }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        showSettings = true
                    } label: {
                        Image(systemName: "gearshape")
                            .foregroundStyle(.white)
                    }
                    .accessibilityLabel("Einstellungen")
                }
            }
            .sheet(isPresented: $showSettings, onDismiss: { Task { await model.load() } }) {
                SettingsView()
            }
            .sheet(item: $selectedDay) { selection in
                DayDetailSheet(dayId: selection.id, model: model)
            }
            .sheet(isPresented: $showWarnings) {
                WarningsSheet(block: model.warningBlock, reference: model.reference, storedFrom: model.stored[.alerts]?.date)
            }
            .sheet(isPresented: $showPlaces) {
                PlacePickerSheet(homeLabel: model.locationLabel)
            }
        }
        // coming back to the app, then every full minute: "jetzt", the hours and the day stay current
        .task(id: scenePhase) {
            guard scenePhase == .active else { return }
            if model.lastUpdate != nil { await model.loadIfOld() }
            while !Task.isCancelled {
                let second = Fmt.calendar.component(.second, from: Date())
                try? await Task.sleep(nanoseconds: UInt64(61 - second) * 1_000_000_000)
                guard !Task.isCancelled else { return }
                await model.tick()
            }
        }
    }
}

// MARK: - current

/// How much the start page shows.
enum HomeStyle {
    static let key = "startseiteKurz"
}

/// The big temperature with the sky, today's range and where the value comes from.
struct CurrentHeader: View {
    let model: HomeModel

    var body: some View {
        let temp = model.currentTemp
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .center, spacing: 12) {
                Text(Fmt.temp(temp.value, decimals: 1))
                    .font(.system(size: 78, weight: .light))
                    .minimumScaleFactor(0.6)
                    .lineLimit(1)
                Spacer(minLength: 4)
                VStack(alignment: .trailing, spacing: 6) {
                    Image(systemName: WeatherSymbol.name(text: model.skyText, night: model.isNight))
                        .symbolRenderingMode(.multicolor)
                        .font(.system(size: 46))
                        .frame(height: 48)
                    if let sky = model.skyText {
                        Text(sky.prefix(1).uppercased() + sky.dropFirst())
                            .font(.headline)
                            .multilineTextAlignment(.trailing)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
            HStack(alignment: .firstTextBaseline, spacing: 14) {
                if let high = model.todayRange.max {
                    Label("Max \(Fmt.temp(high))", systemImage: "arrow.up")
                }
                if let low = model.todayRange.min {
                    Label("Min \(Fmt.temp(low))", systemImage: "arrow.down")
                }
            }
            .font(.headline)
            Label(temp.sourceText, systemImage: temp.source == .local ? "sensor.fill" : "dot.radiowaves.left.and.right")
                .font(.footnote)
                .opacity(0.85)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 4)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spoken(temp))
    }

    private func spoken(_ temp: CurrentTemp) -> String {
        var parts = ["\(model.locationLabel), aktuell \(Fmt.temp(temp.value, decimals: 1))"]
        if let sky = model.skyText { parts.append(sky) }
        if let high = model.todayRange.max { parts.append("heute höchstens \(Fmt.temp(high))") }
        if let low = model.todayRange.min { parts.append("mindestens \(Fmt.temp(low))") }
        parts.append(temp.sourceText)
        return parts.joined(separator: ", ")
    }
}

struct ErrorCard: View {
    let text: String
    var retry: (() async -> Void)?
    let openSettings: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label("Daten nicht vollständig", systemImage: "exclamationmark.triangle.fill")
                .font(.headline)
            Text(text).font(.footnote).fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 10) {
                if let retry {
                    Button("Erneut laden") { Task { await retry() } }
                }
                Button("Server-Adresse prüfen", action: openSettings)
            }
            .font(.footnote.weight(.semibold))
            .buttonStyle(.bordered)
            .tint(.white)
        }
        .card()
    }
}

struct Footer: View {
    let lastUpdate: Date?

    var body: some View {
        VStack(spacing: 4) {
            if let lastUpdate {
                Text("Aktualisiert \(Fmt.time(lastUpdate)) Uhr")
            }
            Text("Daten: DWD, Open-Meteo.com (CC BY 4.0), Bright Sky")
        }
        .font(.caption2)
        .opacity(0.7)
        .frame(maxWidth: .infinity)
        .padding(.top, 4)
    }
}
