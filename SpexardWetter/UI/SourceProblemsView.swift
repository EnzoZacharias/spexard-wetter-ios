import SwiftUI

/// Under the cards of a page: which source of the server does not answer right now, and why. The
/// page then shows older values of this source or none.
struct SourceProblemsView: View {
    let problems: [SourceProblem]

    init(_ problems: [SourceProblem]?) {
        // two answers of one page can name the same source
        var out: [SourceProblem] = []
        for problem in problems ?? [] where !out.contains(problem) { out.append(problem) }
        self.problems = out
    }

    var body: some View {
        if !problems.isEmpty {
            VStack(alignment: .leading, spacing: 4) {
                Text("Gerade nicht erreichbar, Werte daraus fehlen oder sind älter:")
                    .font(.caption.weight(.semibold))
                ForEach(problems, id: \.self) { problem in
                    Label(Self.text(problem), systemImage: "exclamationmark.circle")
                        .font(.caption)
                }
            }
            .opacity(0.9)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, 4)
            .accessibilityElement(children: .combine)
        }
    }

    /// "Straßenwetter des DWD: Timeout nach 10 s"
    static func text(_ problem: SourceProblem) -> String {
        let source = name(problem.source)
        guard let message = problem.message, !message.isEmpty else { return source }
        return "\(source): \(message)"
    }

    /// The short names of the server in words.
    static func name(_ source: String?) -> String {
        guard let source else { return "Quelle" }
        switch source {
        case "dwd-strasse": return "Straßenwetter des DWD"
        case "dwd-radolan": return "Regensummen des DWD"
        case "dwd-boden": return "Bodenwerte des DWD"
        case "pegel-nrw": return "Wasserstände des Landes NRW"
        case "lhp": return "Hochwasserzentralen der Länder"
        case "dwd-klima": return "Klimastationen des DWD"
        case "dwd-mosmix": return "Punktvorhersage des DWD"
        case "dwd-kurzfrist": return "Kurzfristbericht des DWD"
        case "dwd-mittelfrist": return "Mittelfristbericht des DWD"
        case "dwd-warnungen": return "Warnungen des DWD"
        case "dwd-nrw": return "Bericht des DWD für NRW"
        case "dwd-synop": return "Stationsmeldungen des DWD"
        case "noaa-gfs": return "Wettermodell GFS"
        case "eumetsat": return "Satellitenbilder von EUMETSAT"
        case "brightsky": return "Bright Sky (DWD)"
        default:
            if source.hasPrefix("open-meteo") { return "Open-Meteo" }
            return source
        }
    }
}
