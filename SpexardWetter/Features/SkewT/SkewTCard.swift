import SwiftUI

/// Skew-T log-p diagram of the radiosonde: temperature and dew point, the way of rising ground air with
/// its energy, inversions, background lines and wind barbs. A tap shows the values of the nearest layer.
struct SkewTCard: View {
    let data: SoundingResponse
    @State private var picked: Int?

    private static let height: CGFloat = 430
    private static let top: Double = 500

    var body: some View {
        let points = data.points
        VStack(alignment: .leading, spacing: 10) {
            CardTitle("Skew-T-Diagramm", systemImage: "point.topleft.down.to.point.bottomright.curvepath", info: "radiosonde")
            readout(points)
            GeometryReader { geo in
                diagram(points, size: geo.size)
            }
            .frame(height: Self.height)
            SkewTLegend(hasEnergy: SkewTDrawing.energyArea(data, points) != nil, hasInversion: !(data.inversionen ?? []).isEmpty)
            notes
        }
        .card()
        .onAppear {
            // screenshots: `-option 850` picks the layer at this pressure
            if let text = LaunchArgs.option, let pressure = Double(text) { pick(near: pressure, in: points) }
        }
    }

    // MARK: values of one layer

    private func readout(_ points: [SoundingPoint]) -> some View {
        let shown: SoundingPoint? = points.first { $0.id == picked }
        return Group {
            if let shown {
                VStack(alignment: .leading, spacing: 2) {
                    Text(Self.title(shown)).font(.subheadline.weight(.semibold))
                    Text(Self.values(shown)).font(.footnote.monospacedDigit())
                }
            } else {
                Label("Diagramm antippen: Messwerte der nächsten Schicht.", systemImage: "hand.tap").font(.footnote).opacity(0.9)
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        // fixed height: the diagram does not jump when values appear
        .frame(maxWidth: .infinity, minHeight: 56, alignment: .leading)
        .accessibilityHidden(true)
    }

    static func title(_ point: SoundingPoint) -> String {
        let pressure = Fmt.value(point.pressure, 0, "hPa")
        guard let height = point.heightMsl else { return pressure }
        return "\(pressure), \(Fmt.value(height, 0, "m")) über dem Meer"
    }

    static func values(_ point: SoundingPoint) -> String {
        var parts: [String] = [Fmt.value(point.temperature, 1, "°C")]
        if let dew = point.dewPoint { parts.append("Taupunkt \(Fmt.value(dew, 1, "°C"))") }
        if let humidity = point.humidity { parts.append("Feuchte \(Fmt.percent(humidity))") }
        if let wind = point.windKmh, let from = point.windFrom {
            parts.append("Wind aus \(Fmt.compass(from)) \(Fmt.wind(wind))")
        }
        return parts.joined(separator: ", ")
    }

    // MARK: diagram

    private func makeGeometry(_ points: [SoundingPoint], size: CGSize) -> SkewTGeometry {
        let ground = points.first?.pressure ?? 1000
        let bottom = max(1030, ((ground + 15) / 10).rounded(.up) * 10)
        var values: [(p: Double, t: Double)] = []
        for point in points where point.pressure >= Self.top {
            values.append((p: point.pressure, t: point.temperature))
            if let dew = point.dewPoint { values.append((p: point.pressure, t: dew)) }
        }
        return SkewTGeometry(size: size, values: values, pBottom: bottom, pTop: Self.top)
    }

    private func diagram(_ points: [SoundingPoint], size: CGSize) -> some View {
        let geometry: SkewTGeometry = makeGeometry(points, size: size)
        let visible = points.filter { $0.pressure >= Self.top }
        let selected: SoundingPoint? = visible.first { $0.id == picked }
        let sounding = data
        return Canvas { context, _ in
            let drawing = SkewTDrawing(geometry: geometry, data: sounding, points: visible)
            drawing.draw(in: context, selected: selected)
        }
        .contentShape(Rectangle())
        .gesture(
            SpatialTapGesture().onEnded { value in
                pick(near: geometry.pressure(value.location.y), in: visible)
            }
        )
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Skew-T-Diagramm der Radiosonde \(data.station?.name ?? "")")
        .accessibilityValue(selected.map { "\(Self.title($0)): \(Self.values($0))" } ?? "Keine Schicht gewählt")
        .accessibilityHint("Nach oben oder unten wischen: nächste Messschicht")
        .accessibilityAdjustableAction { direction in
            step(direction == .increment ? 1 : -1, in: visible)
        }
    }

    private func pick(near pressure: Double, in points: [SoundingPoint]) {
        let nearest = points.min { a, b in
            abs(log(a.pressure / pressure)) < abs(log(b.pressure / pressure))
        }
        picked = nearest?.id
        Haptics.selection()
    }

    private func step(_ by: Int, in points: [SoundingPoint]) {
        guard !points.isEmpty else { return }
        guard let now = points.firstIndex(where: { $0.id == picked }) else {
            picked = points.first?.id
            return
        }
        picked = points[min(max(now + by, 0), points.count - 1)].id
    }

    private var notes: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Liegen beide Kurven dicht zusammen, ist die Luft dort feucht, oft mit Wolken. Läuft die gestrichelte Linie rechts der Temperatur, steigt die Bodenluft von allein weiter: Je größer die Fläche dazwischen, desto kräftiger können Schauer und Gewitter werden.")
            Text("HKN: Hebungskondensationsniveau, dort bilden sich Wolken. NFK: Niveau der freien Konvektion. GGN: Gleichgewichtsniveau, dort endet der Auftrieb.")
            Text("Rechts der Wind: Der Strich zeigt, woher er kommt. Halbe Fieder 5, ganze 10, Dreieck 50 Knoten.")
        }
        .font(.caption)
        .opacity(0.85)
        .fixedSize(horizontal: false, vertical: true)
    }
}

/// Colours and dashes of the diagram.
struct SkewTLegend: View {
    let hasEnergy: Bool
    let hasInversion: Bool

    private struct Item: Identifiable {
        let id: String
        let color: Color
        let dash: [CGFloat]
        var area = false
    }

    private var items: [Item] {
        var out: [Item] = [
            Item(id: "Temperatur", color: Palette.warm, dash: []),
            Item(id: "Taupunkt", color: Palette.cold, dash: []),
            Item(id: "steigende Bodenluft", color: .white, dash: [5, 3]),
            Item(id: "Trockenadiabaten", color: SkewTDrawing.dryColor, dash: []),
            Item(id: "Feuchtadiabaten", color: SkewTDrawing.moistColor, dash: [6, 3]),
            Item(id: "Wasserdampf g/kg", color: SkewTDrawing.mixingColor, dash: [2, 3]),
        ]
        if hasEnergy { out.append(Item(id: "Auftrieb (CAPE)", color: SkewTDrawing.energyColor, dash: [], area: true)) }
        if hasInversion { out.append(Item(id: "Inversion", color: SkewTDrawing.inversionColor, dash: [], area: true)) }
        return out
    }

    var body: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 140), spacing: 10, alignment: .leading)], alignment: .leading, spacing: 5) {
            ForEach(items) { item in
                HStack(spacing: 6) {
                    sample(item)
                    Text(item.id).font(.caption).lineLimit(1).minimumScaleFactor(0.8)
                }
                .accessibilityElement(children: .combine)
            }
        }
    }

    @ViewBuilder
    private func sample(_ item: Item) -> some View {
        if item.area {
            RoundedRectangle(cornerRadius: 3).fill(item.color).frame(width: 22, height: 11)
        } else {
            Path { path in
                path.move(to: CGPoint(x: 0, y: 5))
                path.addLine(to: CGPoint(x: 22, y: 5))
            }
            .stroke(item.color, style: StrokeStyle(lineWidth: 2.2, dash: item.dash))
            .frame(width: 22, height: 10)
        }
    }
}

/// Draws the diagram layer by layer: background, inversions, energy, curves, marks and wind.
struct SkewTDrawing {
    let geometry: SkewTGeometry
    let data: SoundingResponse
    let points: [SoundingPoint]

    static let dryColor = Palette.warm.opacity(0.42)
    static let moistColor = Palette.wind.opacity(0.45)
    static let mixingColor = Palette.cold.opacity(0.55)
    static let energyColor = Color(red: 1.0, green: 0.35, blue: 0.35).opacity(0.6)
    static let inversionColor = Palette.sun.opacity(0.28)
    private static let isobars: [Double] = [1000, 925, 850, 700, 600, 500]

    func draw(in context: GraphicsContext, selected: SoundingPoint?) {
        let plot = geometry.plot
        context.fill(Path(roundedRect: plot, cornerRadius: 4), with: .color(.black.opacity(0.22)))
        var inside = context
        inside.clip(to: Path(plot))
        drawGrid(in: inside)
        drawBackground(in: inside)
        drawBands(in: inside)
        drawCurves(in: inside)
        if let selected { drawSelection(selected, in: inside) }
        context.stroke(Path(plot), with: .color(.white.opacity(0.35)), lineWidth: 0.8)
        drawAxes(in: context)
        drawMarks(in: context)
        drawWind(in: context)
    }

    // MARK: background

    /// Every 10 kelvin across the visible part.
    private var isotherms: [Double] {
        let range = geometry.temperatures
        let first = (range.lowerBound / 10).rounded(.down) * 10
        return Array(stride(from: first, through: range.upperBound + 10, by: 10))
    }

    private func drawGrid(in context: GraphicsContext) {
        for p in Self.isobars {
            var line = Path()
            line.move(to: CGPoint(x: geometry.plot.minX, y: geometry.y(p)))
            line.addLine(to: CGPoint(x: geometry.plot.maxX, y: geometry.y(p)))
            context.stroke(line, with: .color(.white.opacity(0.22)), lineWidth: 0.7)
        }
        for t in isotherms {
            var line = Path()
            line.move(to: geometry.point(t, geometry.pBottom))
            line.addLine(to: geometry.point(t, geometry.pTop))
            // the freezing line stands out
            context.stroke(line, with: .color(.white.opacity(t == 0 ? 0.65 : 0.2)), lineWidth: t == 0 ? 1.3 : 0.7)
        }
    }

    private func drawBackground(in context: GraphicsContext) {
        guard let base = data.hintergrund else { return }
        for line in base.trockenadiabaten {
            context.stroke(geometry.path(base.pHpa, line.tC), with: .color(Self.dryColor), lineWidth: 0.7)
        }
        for line in base.feuchtadiabaten {
            context.stroke(geometry.path(base.pHpa, line.tC), with: .color(Self.moistColor), style: StrokeStyle(lineWidth: 0.8, dash: [6, 3]))
        }
        for line in base.mischungsverhaeltnis.linien {
            context.stroke(
                geometry.path(base.mischungsverhaeltnis.pHpa, line.tC),
                with: .color(Self.mixingColor),
                style: StrokeStyle(lineWidth: 0.8, dash: [2, 3])
            )
        }
    }

    // MARK: areas

    private func pressure(atHeight height: Double) -> Double? {
        points.first { $0.height >= height }?.pressure
    }

    private func drawBands(in context: GraphicsContext) {
        for inversion in data.inversionen ?? [] {
            guard let base = inversion.baseM, let top = inversion.topM,
                  let low = pressure(atHeight: base), let high = pressure(atHeight: top) else { continue }
            let upper = geometry.y(high)
            let band = CGRect(
                x: geometry.plot.minX,
                y: upper,
                width: geometry.plot.width,
                height: max(geometry.y(low) - upper, 3)
            )
            context.fill(Path(band), with: .color(Self.inversionColor))
        }
        if let area = Self.energyArea(data, points) {
            var path = Path()
            path.addLines(area.map { geometry.point($0.t, $0.p) })
            path.closeSubpath()
            context.fill(path, with: .color(Self.energyColor))
        }
    }

    /// Where the lifted ground air is warmer than its surroundings, between NFK and GGN.
    static func energyArea(_ data: SoundingResponse, _ points: [SoundingPoint]) -> [(p: Double, t: Double)]? {
        guard let parcel = data.pakete?.first, let way = parcel.pfad,
              let cape = parcel.capeJKg, cape > 0, let from = parcel.lfcPHpa else { return nil }
        guard let to = parcel.elPHpa ?? way.pHpa.compactMap({ $0 }).last else { return nil }
        var up: [(p: Double, t: Double)] = []
        for (i, pressure) in way.pHpa.enumerated() {
            guard let p = pressure, p <= from + 0.01, p >= to - 0.01, i < way.tC.count, let t = way.tC[i] else { continue }
            up.append((p: p, t: t))
        }
        guard up.count > 1 else { return nil }
        let around = points.filter { $0.pressure <= from + 0.01 && $0.pressure >= to - 0.01 }
        let down: [(p: Double, t: Double)] = around.reversed().map { (p: $0.pressure, t: $0.temperature) }
        return up + down
    }

    // MARK: curves

    private func drawCurves(in context: GraphicsContext) {
        let pressures: [Double?] = points.map { $0.pressure }
        let dew: [Double?] = points.map { $0.dewPoint }
        let temperature: [Double?] = points.map { $0.temperature }
        if let way = data.pakete?.first?.pfad {
            context.stroke(geometry.path(way.pHpa, way.tC), with: .color(.white), style: StrokeStyle(lineWidth: 1.6, dash: [5, 3]))
        }
        context.stroke(geometry.path(pressures, dew), with: .color(Palette.cold), style: StrokeStyle(lineWidth: 2.6, lineJoin: .round))
        context.stroke(geometry.path(pressures, temperature), with: .color(Palette.warm), style: StrokeStyle(lineWidth: 2.8, lineJoin: .round))
    }

    private func drawSelection(_ point: SoundingPoint, in context: GraphicsContext) {
        let y = geometry.y(point.pressure)
        var line = Path()
        line.move(to: CGPoint(x: geometry.plot.minX, y: y))
        line.addLine(to: CGPoint(x: geometry.plot.maxX, y: y))
        context.stroke(line, with: .color(.white), lineWidth: 1.2)
        dot(geometry.point(point.temperature, point.pressure), color: Palette.warm, in: context)
        if let dew = point.dewPoint { dot(geometry.point(dew, point.pressure), color: Palette.cold, in: context) }
    }

    private func dot(_ center: CGPoint, color: Color, in context: GraphicsContext) {
        let circle = Path(ellipseIn: CGRect(x: center.x - 4.5, y: center.y - 4.5, width: 9, height: 9))
        context.fill(circle, with: .color(color))
        context.stroke(circle, with: .color(.white), lineWidth: 1.5)
    }

    // MARK: texts and wind

    private func label(_ text: String, size: CGFloat = 11, weight: Font.Weight = .regular, color: Color = .white) -> Text {
        Text(text).font(.system(size: size, weight: weight)).foregroundStyle(color)
    }

    private func drawAxes(in context: GraphicsContext) {
        let plot = geometry.plot
        for p in Self.isobars {
            context.draw(label(Fmt.number(p, decimals: 0)), at: CGPoint(x: plot.minX - 4, y: geometry.y(p)), anchor: .trailing)
        }
        let below = plot.maxY + 11
        context.draw(label("hPa"), at: CGPoint(x: plot.minX - 4, y: below), anchor: .trailing)
        context.draw(label("°C"), at: CGPoint(x: plot.maxX, y: below), anchor: .trailing)
        for t in isotherms {
            let x = geometry.x(t, geometry.pBottom)
            guard x > plot.minX + 6, x < plot.maxX - 26 else { continue }
            context.draw(label(Fmt.number(t, decimals: 0)), at: CGPoint(x: x, y: below))
        }
        guard let mixing = data.hintergrund?.mischungsverhaeltnis else { return }
        for line in mixing.linien {
            // the number at the upper end of the line
            guard let grams = line.wGKg, let last = line.tC.last, let t = last,
                  line.tC.count <= mixing.pHpa.count, let p = mixing.pHpa[line.tC.count - 1] else { continue }
            let at = geometry.point(t, p)
            guard at.x > plot.minX + 8, at.x < plot.maxX - 8 else { continue }
            let text = Fmt.number(grams, decimals: grams < 1 ? 1 : 0)
            context.draw(label(text, size: 10, color: Palette.cold), at: CGPoint(x: at.x, y: at.y - 6))
        }
    }

    private struct Mark {
        var text: String
        let y: CGFloat
    }

    /// Levels of the lifted ground air; close ones share a label ("HKN/NFK").
    private var marks: [Mark] {
        guard let parcel = data.pakete?.first else { return [] }
        let raw: [(String, Double?)] = [("HKN", parcel.lclPHpa), ("NFK", parcel.lfcPHpa), ("GGN", parcel.elPHpa)]
        var out: [Mark] = []
        for (text, pressure) in raw {
            guard let p = pressure, p >= geometry.pTop, p <= geometry.pBottom else { continue }
            let y = geometry.y(p)
            if let previous = out.last, abs(previous.y - y) < 13 {
                out[out.count - 1].text = "\(previous.text)/\(text)"
            } else {
                out.append(Mark(text: text, y: y))
            }
        }
        return out
    }

    private func drawMarks(in context: GraphicsContext) {
        let right = geometry.plot.maxX
        for mark in marks {
            var line = Path()
            line.move(to: CGPoint(x: right - 16, y: mark.y))
            line.addLine(to: CGPoint(x: right, y: mark.y))
            context.stroke(line, with: .color(.white), lineWidth: 1.5)
            context.draw(label(mark.text, size: 11, weight: .semibold), at: CGPoint(x: right - 19, y: mark.y), anchor: .trailing)
        }
    }

    private func drawWind(in context: GraphicsContext) {
        let x = geometry.plot.maxX + SkewTGeometry.right / 2
        var lastY: CGFloat?
        for point in points {
            guard let kmh = point.windKmh, let from = point.windFrom else { continue }
            let y = geometry.y(point.pressure)
            // significant layers can lie a few hPa apart
            if let lastY, abs(lastY - y) < 15 { continue }
            lastY = y
            // the middle of the staff stands in the middle of the column, so no feather is cut off
            let length: CGFloat = 19
            let start = x - CGFloat(sin(from * .pi / 180)) * length / 2
            let barb = WindBarb(at: CGPoint(x: start, y: y), from: from, kmh: kmh, length: length)
            if barb.calm {
                context.stroke(Path(ellipseIn: CGRect(x: x - 3, y: y - 3, width: 6, height: 6)), with: .color(.white), lineWidth: 1.2)
            } else {
                context.stroke(barb.lines, with: .color(.white), style: StrokeStyle(lineWidth: 1.4, lineCap: .round))
                context.fill(barb.triangles, with: .color(.white))
            }
        }
    }
}
