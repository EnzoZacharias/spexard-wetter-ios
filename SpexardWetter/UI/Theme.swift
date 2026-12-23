import SwiftUI
import UIKit

// MARK: - day / night

private struct IsNightKey: EnvironmentKey {
    static let defaultValue = false
}

extension EnvironmentValues {
    /// Night at the location (sun times of the forecast), for the background gradient.
    var isNight: Bool {
        get { self[IsNightKey.self] }
        set { self[IsNightKey.self] = newValue }
    }
}

/// The sky behind every screen: a deep blue by day, almost black blue by night. Both are dark
/// enough for white text and the colours of the values (contrast at least 4.5 to 1).
struct BackgroundGradient: View {
    let night: Bool

    static func top(night: Bool) -> Color {
        night ? Color(red: 0.04, green: 0.08, blue: 0.20) : Color(red: 0.07, green: 0.28, blue: 0.58)
    }

    static func bottom(night: Bool) -> Color {
        night ? Color(red: 0.12, green: 0.19, blue: 0.36) : Color(red: 0.17, green: 0.42, blue: 0.70)
    }

    var body: some View {
        LinearGradient(colors: [Self.top(night: night), Self.bottom(night: night)], startPoint: .top, endPoint: .bottom)
    }
}

/// The day/night gradient behind a whole screen (reads `isNight` from the environment).
struct ScreenBackground: ViewModifier {
    @Environment(\.isNight) private var night

    func body(content: Content) -> some View {
        content
            .foregroundStyle(.white)
            .background(BackgroundGradient(night: night).ignoresSafeArea())
            // text that scrolls up disappears behind the bar instead of running into the clock
            .toolbarBackground(BackgroundGradient.top(night: night), for: .navigationBar)
    }
}

/// The plate of a card on the gradient: darker than the sky by day, lighter by night.
struct CardPlate: ViewModifier {
    @Environment(\.isNight) private var night

    static func fill(night: Bool) -> Color {
        night ? Color.white.opacity(0.14) : Color(red: 0.02, green: 0.10, blue: 0.25).opacity(0.40)
    }

    func body(content: Content) -> some View {
        content.background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(Self.fill(night: night)))
    }
}

/// Runs when the app comes back to the front (screens that stayed open show old values otherwise).
struct ReloadOnReturn: ViewModifier {
    @Environment(\.scenePhase) private var phase
    let action: () async -> Void

    func body(content: Content) -> some View {
        content.onChange(of: phase) { _, now in
            if now == .active { Task { await action() } }
        }
    }
}

extension View {
    func reloadOnReturn(_ action: @escaping () async -> Void) -> some View { modifier(ReloadOnReturn(action: action)) }
    func card() -> some View {
        padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .cardPlate()
    }

    /// Only the plate, for a card whose map or picture reaches its edges.
    func cardPlate() -> some View { modifier(CardPlate()) }
    func screenBackground() -> some View { modifier(ScreenBackground()) }
}

extension Color {
    /// Near-black or white, whichever reads better on this colour (contrast after WCAG).
    var ink: Color {
        var red: CGFloat = 0, green: CGFloat = 0, blue: CGFloat = 0, alpha: CGFloat = 0
        guard UIColor(self).getRed(&red, green: &green, blue: &blue, alpha: &alpha) else { return .white }
        // a translucent colour sits on a dark card
        func linear(_ value: CGFloat) -> Double {
            let v = Double(value * alpha + 0.12 * (1 - alpha))
            return v <= 0.04045 ? v / 12.92 : pow((v + 0.055) / 1.055, 2.4)
        }
        let light = 0.2126 * linear(red) + 0.7152 * linear(green) + 0.0722 * linear(blue)
        return light > 0.18 ? Color(red: 0.08, green: 0.08, blue: 0.10) : .white
    }
}

enum Palette {
    static let rain = Color(red: 0.62, green: 0.86, blue: 1.0)
    static let rainStrong = Color(red: 0.25, green: 0.55, blue: 1.0)
    static let warm = Color(red: 1.0, green: 0.62, blue: 0.35)
    static let cold = Color(red: 0.55, green: 0.80, blue: 1.0)
    static let wind = Color(red: 0.70, green: 0.95, blue: 0.80)
    static let sun = Color(red: 1.0, green: 0.85, blue: 0.35)
    static let muted = Color.white.opacity(0.7)

    /// Identity colours of the weather models (same model = same colour on every screen).
    static func model(_ id: String) -> Color {
        let key = id.lowercased()
        if key.contains("aifs") { return Color(red: 1.0, green: 0.62, blue: 0.95) }
        if key.hasPrefix("icon") { return Color(red: 0.36, green: 0.78, blue: 1.0) }
        if key.hasPrefix("ecmwf") || key.hasPrefix("ec46") || key == "ifs" { return Color(red: 1.0, green: 0.72, blue: 0.30) }
        if key.hasPrefix("gfs") || key.hasPrefix("gefs") { return Color(red: 0.62, green: 0.90, blue: 0.45) }
        if key.hasPrefix("arome") { return Color(red: 1.0, green: 0.50, blue: 0.62) }
        if key.hasPrefix("ukmo") { return Color(red: 0.78, green: 0.62, blue: 1.0) }
        if key.hasPrefix("mosmix") || key == "dwd" { return Color(red: 0.95, green: 0.95, blue: 0.95) }
        if key == "obs" || key.hasPrefix("mess") { return .white }
        return Color.white.opacity(0.6)
    }
}

// MARK: - building blocks

/// Small uppercase title of a card, optionally with a value on the right.
struct CardTitle: View {
    let text: String
    let systemImage: String
    var trailing: String?
    /// Glossary entry of the card's main value (info button next to the title).
    var info: String?

    init(_ text: String, systemImage: String, trailing: String? = nil, info: String? = nil) {
        self.text = text
        self.systemImage = systemImage
        self.trailing = trailing
        self.info = info
    }

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 4) {
            HStack(alignment: .firstTextBaseline) {
                Label(text, systemImage: systemImage)
                    .font(.footnote.weight(.semibold))
                    .textCase(.uppercase)
                Spacer(minLength: 8)
                if let trailing {
                    Text(trailing).font(.footnote)
                }
            }
            .opacity(0.8)
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isHeader)
            if let info { InfoButton(info) }
        }
    }
}

/// Loading, error and empty states inside a card or a screen.
struct StateMessage: View {
    enum Kind { case loading, error, empty }

    let kind: Kind
    var text: String = ""
    var retry: (() async -> Void)?

    var body: some View {
        VStack(spacing: 10) {
            switch kind {
            case .loading:
                ProgressView().tint(.white)
                Text(text.isEmpty ? "Lädt …" : text).font(.footnote).opacity(0.8)
            case .error:
                Image(systemName: "wifi.exclamationmark").font(.title2)
                Text(text).font(.footnote).multilineTextAlignment(.center)
                if let retry {
                    Button("Erneut laden") { Task { await retry() } }
                        .font(.footnote.weight(.semibold))
                        .buttonStyle(.bordered)
                        .tint(.white)
                }
            case .empty:
                Image(systemName: "tray").font(.title2).opacity(0.8)
                Text(text.isEmpty ? "Keine Daten" : text).font(.footnote).multilineTextAlignment(.center).opacity(0.85)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 18)
        .accessibilityElement(children: .combine)
    }
}

/// "Stand 17:43 Uhr" under a screen; offline it says that the stored answer is shown.
struct StandFooter: View {
    let date: Date?
    var fromCache = false
    var sources: String?

    var body: some View {
        VStack(spacing: 4) {
            if let date {
                if fromCache {
                    Label("Gespeicherter Stand \(Fmt.relativeDateTime(date, reference: Date()))", systemImage: "clock.arrow.circlepath")
                        .font(.caption.weight(.semibold))
                } else {
                    Text("Stand \(Fmt.time(date)) Uhr")
                }
            }
            if let sources {
                Text(sources)
            }
        }
        .font(.caption2)
        .opacity(0.75)
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity)
        .padding(.top, 4)
    }
}

/// Banner when a screen shows a stored answer: why, and from when it is.
struct OfflineBanner: View {
    let date: Date?
    /// Why no fresh answer came (nil = not known).
    var problem: FetchProblem?

    private var text: String {
        let stand = date.map { Fmt.relativeDateTime($0, reference: Date()) } ?? "unbekannt"
        let saved = "Gespeicherter Stand \(stand)."
        return problem.map { "\($0.sentence) \(saved)" } ?? saved
    }

    var body: some View {
        Label {
            Text(text).fixedSize(horizontal: false, vertical: true)
        } icon: {
            Image(systemName: problem?.symbol ?? "clock.arrow.circlepath")
        }
        .font(.footnote.weight(.semibold))
        .foregroundStyle(.white)
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color(red: 0.45, green: 0.24, blue: 0.04).opacity(0.9)))
        .accessibilityElement(children: .combine)
    }
}

/// Key fact: small label above a value; `info` adds the glossary button next to the label.
struct Fact: View {
    let label: String
    let value: String
    /// When and where, in small letters below the value.
    var note: String?
    var info: String?

    var body: some View {
        HStack(alignment: .top, spacing: 0) {
            VStack(alignment: .leading, spacing: 2) {
                Text(label).font(.caption2).opacity(0.75)
                Text(value).font(.footnote.weight(.semibold))
                if let note { Text(note).font(.caption2).opacity(0.85) }
            }
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityElement(children: .combine)
            if let info {
                InfoButton(info, compact: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

// MARK: - warning levels

/// DWD warning levels: 1 yellow, 2 orange, 3 red, 4 violet; Vorabinformation without level.
enum WarnLevel {
    static func color(_ level: Int?, pre: Bool = false) -> Color {
        if pre { return Color(red: 0.55, green: 0.60, blue: 0.70) }
        switch level ?? 1 {
        case ...1: return Color(red: 1.0, green: 0.86, blue: 0.20)
        case 2: return Color(red: 1.0, green: 0.58, blue: 0.10)
        case 3: return Color(red: 0.90, green: 0.18, blue: 0.16)
        default: return Color(red: 0.62, green: 0.20, blue: 0.70)
        }
    }

    /// Dark text on yellow and orange, white on red, violet and grey.
    static func ink(_ level: Int?, pre: Bool = false) -> Color {
        if pre { return .white }
        return (level ?? 1) <= 2 ? Color(red: 0.12, green: 0.10, blue: 0.05) : .white
    }

    static func title(_ warning: DwdWarning, pre: Bool) -> String {
        if pre { return "Vorabinformation" }
        let level = warning.stufe.map { "Stufe \($0)" } ?? "Warnung"
        if let text = warning.stufeText, !text.isEmpty { return "\(level) · \(text)" }
        return level
    }
}
