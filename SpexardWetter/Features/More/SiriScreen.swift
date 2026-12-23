import AppIntents
import SwiftUI

/// Mehr → Siri & Kurzbefehle: what Siri understands without setup and what it answers right now
/// (the same sentences as `SiriAnswers`, from the same server answers).
struct SiriScreen: View {
    private struct Item: Identifiable {
        let id: String
        let title: String
        let icon: String
        let phrases: [String]
    }

    /// Mirrors `SpexardShortcuts` ("Spexard Wetter" is the app's name on the home screen).
    private static let items: [Item] = [
        Item(id: "garten", title: "Temperatur im Garten", icon: "thermometer.medium",
             phrases: ["Spexard Wetter Garten", "wie warm ist es im Garten bei Spexard Wetter?"]),
        Item(id: "regen", title: "Regen in 2 Stunden", icon: "cloud.rain",
             phrases: ["Spexard Wetter Regen", "regnet es gleich bei Spexard Wetter?"]),
        Item(id: "warnungen", title: "Amtliche Warnungen", icon: "exclamationmark.triangle",
             phrases: ["Spexard Wetter Warnungen", "gibt es eine Wetterwarnung bei Spexard Wetter?"]),
        Item(id: "wetter", title: "Wetter jetzt", icon: "cloud.sun",
             phrases: ["wie ist das Wetter bei Spexard Wetter?", "Wetter jetzt bei Spexard Wetter"]),
        Item(id: "morgen", title: "Wetter morgen", icon: "calendar",
             phrases: ["Spexard Wetter morgen", "wie wird das Wetter morgen bei Spexard Wetter?"]),
        Item(id: "bericht", title: "Wetterbericht", icon: "newspaper",
             phrases: ["Spexard Wetter Bericht", "lies den Wetterbericht von Spexard Wetter vor"]),
        Item(id: "umwelt", title: "Umwelt heute", icon: "aqi.medium",
             phrases: ["Spexard Wetter Pollen", "wie ist die Luft bei Spexard Wetter?"]),
        Item(id: "strasse", title: "Glätte auf der Straße", icon: "road.lanes",
             phrases: ["Spexard Wetter Glätte", "wird es glatt laut Spexard Wetter?"]),
        Item(id: "regenmenge", title: "Regenmenge", icon: "drop.fill",
             phrases: ["Spexard Wetter Regenmenge", "wie viel hat es geregnet laut Spexard Wetter?"]),
        Item(id: "rennrad", title: "Rennrad-Fenster", icon: "bicycle",
             phrases: ["Spexard Wetter Rennrad", "wann kann ich Rad fahren laut Spexard Wetter?"]),
    ]

    @State private var answers: [String: String] = [:]
    @State private var date: Date?

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                content
            }
            .refreshable {
                Haptics.armRefresh()
                await load()
            }
            .task {
                if answers.isEmpty { await load() }
                // screenshots: `-scrollBottom` shows the last answers
                if ProcessInfo.processInfo.arguments.contains("-scrollBottom") {
                    try? await Task.sleep(nanoseconds: 400_000_000)
                    proxy.scrollTo("umwelt", anchor: .top)
                }
            }
        }
        .screenBackground()
        .navigationTitle("Siri & Kurzbefehle")
        .navigationBarTitleDisplayMode(.inline)
    }

    private var content: some View {
            VStack(alignment: .leading, spacing: 12) {
                Text("Diese Sätze kennt Siri ohne Einrichtung (Siri auf Deutsch). Siri fragt den Wetterserver, ohne die App zu öffnen; die Antworten stehen auch in der Kurzbefehle-App bereit, z. B. für eine Automation am Morgen.")
                    .font(.footnote)
                    .fixedSize(horizontal: false, vertical: true)
                    .card()
                ForEach(Self.items) { item in
                    VStack(alignment: .leading, spacing: 8) {
                        CardTitle(item.title, systemImage: item.icon)
                        ForEach(item.phrases, id: \.self) { phrase in
                            Label("„Hey Siri, \(phrase)“", systemImage: "mic.fill")
                                .font(.subheadline.weight(.semibold))
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        answerView(answers[item.id])
                    }
                    .card()
                    .id(item.id)
                }
                VStack(alignment: .leading, spacing: 8) {
                    Text("Eigene Sätze und Automationen: in der Kurzbefehle-App einen Kurzbefehl mit einer dieser Aktionen anlegen und ihm einen Namen geben, z. B. „Garten“.")
                        .font(.footnote)
                        .fixedSize(horizontal: false, vertical: true)
                    ShortcutsLink()
                }
                .card()
                StandFooter(date: date, sources: "Antworten aus denselben Daten wie die App: Gartensensor, Radar, Warnungen und Straßenwetter des DWD, Umwelt")
            }
            .padding(16)
    }

    @ViewBuilder
    private func answerView(_ answer: String?) -> some View {
        if let answer {
            HStack(alignment: .top, spacing: 8) {
                Image(systemName: "waveform")
                    .font(.footnote)
                    .opacity(0.8)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Siri antwortet jetzt").font(.caption.weight(.bold)).opacity(0.8)
                    Text(answer).font(.footnote).fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
            }
            .padding(10)
            .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(.white.opacity(0.10)))
            .accessibilityElement(children: .combine)
        } else {
            ProgressView().tint(.white).frame(maxWidth: .infinity)
        }
    }

    private func load() async {
        async let garden = SiriAnswers.loadGarden()
        async let rain = SiriAnswers.loadRain()
        async let warnings = SiriAnswers.loadWarnings()
        async let weather = SiriAnswers.loadWeather()
        async let environment = SiriAnswers.loadEnvironment()
        async let tomorrow = SiriAnswers.loadTomorrow()
        async let report = SiriAnswers.loadReport()
        async let road = SiriAnswers.loadRoad()
        async let sums = SiriAnswers.loadRainSums()
        async let ride = SiriAnswers.loadRide()
        let g = await garden
        let r = await rain
        let w = await warnings
        let n = await weather
        let u = await environment
        let t = await tomorrow
        let b = await report
        let s = await road
        let m = await sums
        let d = await ride
        answers = [
            "garten": g, "regen": r, "warnungen": w, "wetter": n, "umwelt": u, "morgen": t, "bericht": b,
            "strasse": s, "regenmenge": m, "rennrad": d,
        ]
        date = Date()
    }
}
