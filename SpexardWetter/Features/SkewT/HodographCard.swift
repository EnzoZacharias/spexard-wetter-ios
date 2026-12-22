import SwiftUI

/// Hodograph: the measured wind of every layer as the tip of an arrow from the middle, joined from the
/// ground upwards and coloured by height.
struct HodographCard: View {
    let data: SoundingResponse

    var body: some View {
        let points = HodographPoint.all(data)
        if points.count > 1, let bottom = points.first, let top = points.last {
            VStack(alignment: .leading, spacing: 10) {
                CardTitle("Hodograph", systemImage: "wind", info: "scherung")
                Text("Am Boden Wind aus \(Fmt.compass(bottom.from)) mit \(Fmt.wind(bottom.kmh)), in \(HodographPoint.km(top.height)) Höhe aus \(Fmt.compass(top.from)) mit \(Fmt.wind(top.kmh)).")
                    .font(.subheadline)
                    .fixedSize(horizontal: false, vertical: true)
                Canvas { context, size in
                    HodographDrawing(points: points, size: size).draw(in: context)
                }
                .aspectRatio(1, contentMode: .fit)
                .frame(maxWidth: 320)
                .frame(maxWidth: .infinity)
                .accessibilityHidden(true)
                HStack(spacing: 14) {
                    ForEach(HodographLayer.allCases) { layer in
                        HStack(spacing: 5) {
                            Capsule().fill(layer.color).frame(width: 20, height: 4)
                            Text(layer.label).font(.caption)
                        }
                        .accessibilityHidden(true)
                    }
                }
                Text("Jeder Punkt ist eine Messschicht: Die Richtung von der Mitte aus zeigt, wohin die Luft strömt, der Abstand die Stärke. Dreht der Wind mit der Höhe nach rechts, kommt meist wärmere Luft heran, nach links kältere. Eine lange, gestreckte Linie heißt: starke Windscherung.")
                    .font(.caption)
                    .opacity(0.85)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .card()
        }
    }
}

/// Heights above the station with their colour.
enum HodographLayer: Int, CaseIterable, Identifiable {
    case low, middle, high

    var id: Int { rawValue }

    var label: String {
        switch self {
        case .low: return "bis 1 km"
        case .middle: return "1 bis 3 km"
        case .high: return "über 3 km"
        }
    }

    var color: Color {
        switch self {
        case .low: return Palette.cold
        case .middle: return Palette.sun
        case .high: return Palette.warm
        }
    }

    static func at(_ height: Double) -> HodographLayer {
        if height < 1000 { return .low }
        return height < 3000 ? .middle : .high
    }
}

struct HodographPoint {
    let height: Double
    let kmh: Double
    let from: Double
    /// Movement of the air towards east and north in km/h.
    let east: Double
    let north: Double

    static func all(_ data: SoundingResponse) -> [HodographPoint] {
        var out: [HodographPoint] = []
        for point in data.points {
            guard let kmh = point.windKmh, let from = point.windFrom else { continue }
            let angle = from * .pi / 180
            out.append(HodographPoint(height: point.height, kmh: kmh, from: from, east: -kmh * sin(angle), north: -kmh * cos(angle)))
        }
        return out.sorted { $0.height < $1.height }
    }

    static func km(_ height: Double) -> String {
        Fmt.value(height / 1000, 1, "km")
    }
}

struct HodographDrawing {
    let points: [HodographPoint]
    let size: CGSize

    private static let margin: CGFloat = 20

    /// Two to four rings around the strongest wind.
    private var rings: [Double] {
        let strongest = max(points.map { $0.kmh }.max() ?? 10, 10)
        let steps: [Double] = [10, 20, 25, 50, 100]
        let step = steps.first { strongest / $0 <= 4 } ?? 100
        let count = max(2, Int((strongest / step).rounded(.up)))
        return (1...count).map { Double($0) * step }
    }

    func draw(in context: GraphicsContext) {
        let middle = CGPoint(x: size.width / 2, y: size.height / 2)
        let radius = min(size.width, size.height) / 2 - Self.margin
        let all = rings
        let scale = radius / CGFloat(all.last ?? 10)
        func place(_ point: HodographPoint) -> CGPoint {
            CGPoint(x: middle.x + CGFloat(point.east) * scale, y: middle.y - CGFloat(point.north) * scale)
        }
        drawRings(all, middle: middle, scale: scale, radius: radius, in: context)
        for (a, b) in zip(points, points.dropFirst()) {
            var line = Path()
            line.move(to: place(a))
            line.addLine(to: place(b))
            context.stroke(line, with: .color(HodographLayer.at(a.height).color), style: StrokeStyle(lineWidth: 3.2, lineCap: .round))
        }
        for point in points { dot(place(point), radius: 2.2, in: context) }

        var used: [CGPoint] = []
        for point in labelled {
            let at = place(point)
            // labels closer than this would lie on each other
            if used.contains(where: { hypot($0.x - at.x, $0.y - at.y) < 26 }) { continue }
            used.append(at)
            dot(at, radius: 4, in: context)
            let left = at.x > middle.x
            let text = point.height < 50 ? "Boden" : HodographPoint.km(point.height)
            context.draw(
                Text(text).font(.system(size: 12, weight: .semibold)).foregroundStyle(.white),
                at: CGPoint(x: at.x + (left ? 8 : -8), y: at.y),
                anchor: left ? .leading : .trailing
            )
        }
    }

    /// Ground, top and the first layer above 1 and 3 km.
    private var labelled: [HodographPoint] {
        let found: [HodographPoint?] = [
            points.first,
            points.last,
            points.first { $0.height >= 1000 },
            points.first { $0.height >= 3000 },
        ]
        return found.compactMap { $0 }
    }

    private func dot(_ center: CGPoint, radius: CGFloat, in context: GraphicsContext) {
        let circle = Path(ellipseIn: CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2))
        context.fill(circle, with: .color(.white))
    }

    private func drawRings(_ rings: [Double], middle: CGPoint, scale: CGFloat, radius: CGFloat, in context: GraphicsContext) {
        for ring in rings {
            let r = CGFloat(ring) * scale
            let circle = Path(ellipseIn: CGRect(x: middle.x - r, y: middle.y - r, width: r * 2, height: r * 2))
            context.stroke(circle, with: .color(.white.opacity(0.28)), lineWidth: 0.8)
            let isLast = ring == rings.last
            let text = Fmt.number(ring, decimals: 0) + (isLast ? " km/h" : "")
            // down to the right, away from the letters of the directions
            let at = CGPoint(x: middle.x + r * 0.71 + 3, y: middle.y + r * 0.71 + 5)
            context.draw(small(text), at: at, anchor: .leading)
        }
        var cross = Path()
        cross.move(to: CGPoint(x: middle.x - radius, y: middle.y))
        cross.addLine(to: CGPoint(x: middle.x + radius, y: middle.y))
        cross.move(to: CGPoint(x: middle.x, y: middle.y - radius))
        cross.addLine(to: CGPoint(x: middle.x, y: middle.y + radius))
        context.stroke(cross, with: .color(.white.opacity(0.35)), lineWidth: 0.8)
        let out = radius + 10
        context.draw(small("N"), at: CGPoint(x: middle.x, y: middle.y - out))
        context.draw(small("S"), at: CGPoint(x: middle.x, y: middle.y + out))
        context.draw(small("O"), at: CGPoint(x: middle.x + out, y: middle.y))
        context.draw(small("W"), at: CGPoint(x: middle.x - out, y: middle.y))
    }

    private func small(_ text: String) -> Text {
        Text(text).font(.system(size: 11)).foregroundStyle(.white)
    }
}
