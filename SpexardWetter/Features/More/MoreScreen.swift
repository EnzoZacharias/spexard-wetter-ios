import SwiftUI

/// Detail screens of the "Mehr" tab (in list order).
enum MoreDestination: String, Hashable, CaseIterable, Identifiable {
    case regenmenge
    case satellit
    case messkarte
    case karten
    case wetterkarte
    case zugweg
    case bestezeit
    case warnungen
    case strasse
    case boden
    case umwelt
    case messwerte
    case historie
    case einordnung
    case meteogramm
    case modelle
    case laeufe
    case ensembles
    case trend
    case grosswetterlage
    case dwdberichte
    case profil
    /// Reached from the profile page, not listed.
    case skewt
    case modellguete
    case status
    case widgets
    case siri
    case lexikon

    var id: String { rawValue }

    private var info: (title: String, subtitle: String, icon: String, web: String?) {
        switch self {
        case .regenmenge: return ("Regenmenge", "Gefallen in 1 Stunde bis 30 Tagen, mit dem üblichen Wert", "drop.fill", "/regenmenge")
        case .satellit: return ("Satellit", "Wolken über Mitteleuropa, nachts das Nebelbild", "cloud.fill", "/satellit")
        case .messkarte: return ("Messwertkarte", "Rund 290 Stationen: Temperatur, Wind, Regen, Sicht …", "mappin.and.ellipse", "/messkarte")
        case .karten: return ("Modellkarten", "ICON-D2 für NRW: Regen, Schnee, Böen, CAPE …", "map.fill", "/karten")
        case .wetterkarte: return ("Wetterkarte Europa", "Hochs, Tiefs und Isobaren für fünf Tage", "hurricane", nil)
        case .zugweg: return ("Zugweg", "Wo die Luft jetzt ist, die in 48 Stunden hier ankommt", "wind", "/zugweg")
        case .bestezeit: return ("Beste Zeit", "Spaziergang, Rennrad, Laufen, Wäsche und Sterne", "clock.badge.checkmark", "/beste-zeit")
        case .strasse: return ("Straße & Winter", "Fahrbahntemperatur, Glätte und Schnee", "road.lanes", nil)
        case .warnungen: return ("Warnungen & Gefahren", "Amtliche Warnungen des DWD", "exclamationmark.triangle.fill", "/gefahren")
        case .boden: return ("Boden und Wasser", "Gießen, Frost im Boden, Pegel von Dalke, Ölbach, Ems und Lutter", "drop.halffull", "/boden")
        case .umwelt: return ("Umwelt & Himmel", "Pollen, UV, Luftqualität, Sonne und Mond", "aqi.medium", "/umwelt")
        case .messwerte: return ("Messwerte", "Stationen der Umgebung, 24 bis 72 Stunden", "chart.xyaxis.line", "/messwerte")
        case .historie: return ("Historie", "Gartensensor und DWD-Stationen: Tage, Wochen, Monate, Rekorde", "clock.arrow.circlepath", "/historie")
        case .einordnung: return ("Einordnung", "Ist das normal? Der Tag, der Monat und die Jahre seit 1881", "chart.bar.fill", nil)
        case .meteogramm: return ("Meteogramm", "Stunde für Stunde je Modell", "chart.bar.xaxis", "/meteogramm")
        case .modelle: return ("Modellvergleich", "ICON, ECMWF, GFS und UKMO nebeneinander", "square.stack.3d.up.fill", "/modelle")
        case .laeufe: return ("Lauf für Lauf", "Ändern die Modelle ihre Meinung? Dazu das KI-Modell", "clock.arrow.2.circlepath", nil)
        case .ensembles: return ("Ensembles", "Temperaturfahnen, Regenrisiko, Sicherheit je Tag", "point.3.filled.connected.trianglepath.dotted", "/ensembles")
        case .trend: return ("Trend", "Tag 8 bis 16 und die Wochen danach", "chart.line.uptrend.xyaxis", "/trend")
        case .grosswetterlage: return ("Großwetterlage", "Wetterlage, Regime, Polarwirbel, AO und NAO", "globe.europe.africa.fill", "/grosswetterlage")
        case .dwdberichte: return ("DWD-Berichte", "Was die Meteorologen schreiben: Deutschland und NRW", "doc.text.fill", nil)
        case .profil: return ("Profil", "Radiosonde: Temperatur über der Höhe", "arrow.up.and.down.text.horizontal", "/profil")
        case .skewt: return ("Skew-T & Hodograph", "Der Aufstieg der Radiosonde als Fachdiagramm", "point.topleft.down.to.point.bottomright.curvepath", nil)
        case .modellguete: return ("Modellgüte", "Welches Modell lag zuletzt richtig?", "checkmark.seal.fill", "/verifikation")
        case .status: return ("Status", "Zustand des Wetterservers und der Quellen", "server.rack", "/status")
        case .widgets: return ("Widgets", "Vorschau für Home- und Sperrbildschirm", "rectangle.3.group.fill", nil)
        case .siri: return ("Siri & Kurzbefehle", "„Wie warm ist es im Garten?“, Regen, Warnungen", "mic.fill", nil)
        case .lexikon: return ("Lexikon", "CAPE, Inversion, NAO, Taupunkt … einfach erklärt", "book.fill", "/glossar")
        }
    }

    /// Further words the search of the iPhone finds the page with.
    var searchWords: [String] { Self.searchWords[rawValue] ?? [] }

    private static let searchWords: [String: [String]] = [
        "regenmenge": ["Regensumme", "Niederschlag", "gießen", "Garten"],
        "satellit": ["Wolken", "Nebel", "Satellitenbild"],
        "messkarte": ["Stationen", "Temperatur", "Wind", "Böen"],
        "karten": ["ICON-D2", "Regenkarte", "Schnee"],
        "wetterkarte": ["Isobaren", "Hoch", "Tief", "Luftdruck", "Druckkarte"],
        "zugweg": ["Trajektorie", "Luftmasse", "Wind", "Festlandsluft"],
        "bestezeit": ["Rennrad", "Fahrrad", "Radfahren", "Spaziergang", "Laufen", "Joggen", "Wäsche", "Sterne"],
        "strasse": ["Glätte", "Glatteis", "Schnee", "Frost", "Fahrbahn", "weiße Weihnacht"],
        "boden": ["gießen", "Bodenfeuchte", "Bodenfrost", "Pegel", "Hochwasser", "Fluss"],
        "warnungen": ["Unwetter", "Sturm", "Gewitter", "Gefahren"],
        "umwelt": ["Pollen", "UV-Index", "Luftqualität", "Biowetter", "Saharastaub", "Mond"],
        "messwerte": ["Station", "Taupunkt", "Luftdruck"],
        "historie": ["Garten", "Rekorde", "Monat", "Gradtage"],
        "einordnung": ["Klima", "Klimastreifen", "normal", "Rekord"],
        "meteogramm": ["Diagramm", "Stunden"],
        "modelle": ["ECMWF", "GFS", "ICON", "UKMO"],
        "laeufe": ["KI", "AIFS", "Modelllauf"],
        "ensembles": ["Regenrisiko", "Wahrscheinlichkeit"],
        "trend": ["Langfrist", "Wochen"],
        "grosswetterlage": ["Polarwirbel", "NAO", "Regime"],
        "dwdberichte": ["Synoptische Übersicht", "Wetterdienst", "Offenbach"],
        "profil": ["Radiosonde", "Inversion", "Höhe"],
        "skewt": ["CAPE", "Windscherung", "Radiosonde"],
        "modellguete": ["Verifikation", "Trefferquote"],
        "status": ["Server", "Quellen"],
        "widgets": ["Homescreen", "Sperrbildschirm"],
        "siri": ["Kurzbefehle", "Sprache"],
        "lexikon": ["Begriffe", "Erklärung", "Glossar"],
    ]

    var title: String { info.title }
    var subtitle: String { info.subtitle }
    var systemImage: String { info.icon }
    /// Page of the website with the same content (for the links in the report).
    var webPath: String? { info.web }

    /// The list of the "Mehr" tab in topics.
    static let groups: [MoreGroup] = [
        MoreGroup(title: "Karten", items: [.regenmenge, .satellit, .messkarte, .karten, .wetterkarte, .zugweg]),
        MoreGroup(title: "Jetzt und heute", items: [.warnungen, .bestezeit, .strasse, .boden, .umwelt, .messwerte]),
        MoreGroup(title: "Rückblick", items: [.historie, .einordnung]),
        MoreGroup(title: "Vorhersage", items: [.meteogramm, .modelle, .laeufe, .ensembles, .trend]),
        MoreGroup(title: "Hintergrund", items: [.grosswetterlage, .dwdberichte, .profil, .modellguete]),
        MoreGroup(title: "Wissen", items: [.lexikon]),
        MoreGroup(title: "App und Server", items: [.widgets, .siri, .status]),
    ]

    @MainActor @ViewBuilder
    func screen(home: HomeModel) -> some View {
        switch self {
        case .regenmenge: RainSumsScreen()
        case .satellit: SatelliteScreen()
        case .messkarte: StationMapScreen()
        case .karten: MapsScreen()
        case .wetterkarte: PressureChartScreen()
        case .zugweg: AirPathScreen()
        case .bestezeit: BestTimeScreen()
        case .strasse: RoadScreen()
        case .boden: SoilScreen()
        case .warnungen: WarningsScreen(home: home)
        case .umwelt: EnvironmentScreen()
        case .messwerte: MeasurementsScreen()
        case .historie: HistoryScreen()
        case .einordnung: ClimateScreen()
        case .meteogramm: MeteogramScreen()
        case .modelle: ModelsScreen()
        case .laeufe: RunsScreen()
        case .ensembles: EnsemblesScreen()
        case .trend: TrendScreen()
        case .grosswetterlage: LargeScaleScreen()
        case .dwdberichte: OfficeReportsScreen()
        case .profil: ProfileScreen()
        case .skewt: SkewTScreen()
        case .modellguete: VerificationScreen()
        case .status: StatusScreen()
        case .widgets: WidgetPreviewScreen()
        case .siri: SiriScreen()
        case .lexikon: LexikonScreen()
        }
    }
}

struct MoreGroup: Identifiable {
    let title: String
    let items: [MoreDestination]

    var id: String { title }
}

struct MoreScreen: View {
    let home: HomeModel
    @Binding var path: [MoreDestination]
    @State private var showSettings = false

    var body: some View {
        NavigationStack(path: $path) {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    ForEach(MoreDestination.groups) { group in
                        VStack(alignment: .leading, spacing: 6) {
                            Text(group.title)
                                .font(.footnote.weight(.semibold))
                                .textCase(.uppercase)
                                .opacity(0.75)
                                .padding(.leading, 4)
                                .accessibilityAddTraits(.isHeader)
                            VStack(spacing: 0) {
                                ForEach(group.items) { destination in
                                    NavigationLink(value: destination) {
                                        MoreRow(title: destination.title, subtitle: destination.subtitle, systemImage: destination.systemImage)
                                    }
                                    .buttonStyle(.plain)
                                    if destination != group.items.last {
                                        Divider().overlay(.white.opacity(0.2)).padding(.leading, 52)
                                    }
                                }
                            }
                            .card()
                        }
                    }

                    Button {
                        showSettings = true
                    } label: {
                        MoreRow(title: "Einstellungen", subtitle: "Server-Adresse, Version", systemImage: "gearshape.fill")
                    }
                    .buttonStyle(.plain)
                    .card()

                    StandFooter(date: nil, sources: "Daten: DWD, Open-Meteo.com (CC BY 4.0), Bright Sky")
                }
                .padding(16)
            }
            .screenshotAtBottom()
            .screenBackground()
            .navigationTitle("Mehr")
            .navigationDestination(for: MoreDestination.self) { destination in
                destination.screen(home: home)
            }
            .sheet(isPresented: $showSettings) {
                SettingsView()
            }
        }
    }
}

struct MoreRow: View {
    let title: String
    let subtitle: String
    let systemImage: String

    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: systemImage)
                .font(.title3)
                .frame(width: 38, height: 38)
                .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(.white.opacity(0.18)))
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.body.weight(.semibold))
                Text(subtitle).font(.caption).opacity(0.75)
            }
            Spacer(minLength: 0)
            Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).opacity(0.5)
        }
        .padding(.vertical, 8)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}
