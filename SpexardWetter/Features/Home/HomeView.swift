import SwiftUI

struct HomeView: View {
    let model: HomeModel
    var openTab: (AppTab) -> Void = { _ in }
    @State private var showSettings = false
    @State private var showWarnings = false
    @State private var showPlaces = false
    @State private var selectedDay: DaySelection?
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.openRoute) private var openRoute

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
                        CurrentHeader(model: model)
                            .contentShape(Rectangle())
                            .onTapGesture { openRoute(.more(.messwerte)) }
                            .accessibilityAddTraits(.isButton)
                            .accessibilityHint("Öffnet die Messwerte der Stationen")
                        if let since = model.offlineSince {
                            OfflineBanner(date: since)
                        }
                        if let error = model.errorText {
                            ErrorCard(text: error) { showSettings = true }
                        }
                        RoadHomeRow()
                        RainNowcastCard(nowcast: model.nowcast, error: model.nowcastError, surroundings: model.radarSummary?.umkreis?.text) { openTab(.radar) }
                        HourlyStrip(items: model.hourItems, sunEvents: model.sunEvents) { openRoute(.more(.meteogramm)) }
                        if let report = model.report {
                            ReportTeaser(report: report) { openTab(.bericht) }
                        }
                        ChristmasHomeCard().id("winter")
                        AttentionCard()
                        RideCard(refreshed: model.lastUpdate).id("rennrad")
                        NowDetailsCard(now: model.now, sun: model.todaySun)
                        if let environment = model.environment {
                            EnvironmentHomeCard(data: environment) { openRoute(.more(.umwelt)) }
                                .id("umwelt")
                        }
                        DailyList(
                            items: model.days,
                            range: model.daysRange,
                            onSelect: { selectedDay = DaySelection(id: $0) },
                            more: { openRoute(.more(.trend)) }
                        )
                            .id("days")
                        Footer(lastUpdate: model.lastUpdate)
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
                    if ProcessInfo.processInfo.arguments.contains("-myLocation") { showPlaces = true }
                    if let day = LaunchArgs.value("-showDay") {
                        selectedDay = DaySelection(id: day)
                    }
                    if Self.scrollToDays {
                        try? await Task.sleep(nanoseconds: 300_000_000)
                        proxy.scrollTo("days", anchor: .top)
                    }
                    // screenshots: `-scrollTo winter` or `-scrollTo rennrad` shows that card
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
            .background(BackgroundGradient(night: model.isNight).ignoresSafeArea())
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    PlaceButton(title: "Orte") { showPlaces = true }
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
            .toolbarBackground(.hidden, for: .navigationBar)
            .sheet(isPresented: $showSettings, onDismiss: { Task { await model.load() } }) {
                SettingsView()
            }
            .sheet(item: $selectedDay) { selection in
                DayDetailSheet(dayId: selection.id, model: model)
            }
            .sheet(isPresented: $showWarnings) {
                WarningsSheet(block: model.alerts?.warnungen, reference: model.reference)
            }
            .sheet(isPresented: $showPlaces) {
                PlacePickerSheet(homeLabel: model.locationLabel)
            }
        }
        .onChange(of: scenePhase) { _, phase in
            guard phase == .active else { return }
            if let last = model.lastUpdate, Date().timeIntervalSince(last) < 300 { return }
            Task { await model.load() }
        }
    }
}

// MARK: - current

struct CurrentHeader: View {
    let model: HomeModel

    var body: some View {
        let temp = model.currentTemp
        let range = model.todayRange
        VStack(spacing: 4) {
            Text(model.locationLabel)
                .font(.title3.weight(.semibold))
                .padding(.top, 8)
            HStack(alignment: .center, spacing: 10) {
                Image(systemName: WeatherSymbol.name(text: model.skyText, night: model.isNight))
                    .symbolRenderingMode(.multicolor)
                    .font(.system(size: 54))
                    .accessibilityHidden(true)
                Text(Fmt.temp(temp.value, decimals: 1))
                    .font(.system(size: 84, weight: .thin))
                    .minimumScaleFactor(0.6)
                    .lineLimit(1)
                    .accessibilityLabel("Aktuell \(Fmt.temp(temp.value, decimals: 1))")
            }
            if let sky = model.skyText {
                Text(sky.prefix(1).uppercased() + sky.dropFirst())
                    .font(.title3)
            }
            if range.min != nil || range.max != nil {
                Text("Max \(Fmt.temp(range.max)) · Min \(Fmt.temp(range.min))")
                    .font(.headline)
                    .opacity(0.9)
            }
            Label(temp.sourceText, systemImage: temp.source == .local ? "sensor.fill" : "dot.radiowaves.left.and.right")
                .font(.footnote)
                .opacity(0.8)
                .padding(.top, 2)
        }
        .frame(maxWidth: .infinity)
        .padding(.bottom, 8)
    }
}

struct ErrorCard: View {
    let text: String
    let openSettings: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label("Daten nicht vollständig", systemImage: "exclamationmark.triangle.fill")
                .font(.headline)
            Text(text).font(.footnote)
            Button("Server-Adresse prüfen", action: openSettings)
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
