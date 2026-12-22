import SwiftUI

/// The lines of one time, read once from the path data of the server.
struct PressureDrawing {
    struct Shape {
        let value: Double
        let path: Path
    }

    struct Number {
        let point: CGPoint
        let angle: Double
        let text: String
    }

    struct Centre {
        let isHigh: Bool
        let point: CGPoint
        let text: String
    }

    let areas: [Shape]
    let isobars: [Shape]
    let numbers: [Number]
    let centres: [Centre]
    let nameLeft: Bool
    let way: SVGPath?

    init(_ lines: PressureChartLines) {
        areas = lines.flaechen.map { Shape(value: $0.ab, path: SVGPath($0.d).path) }
        isobars = lines.isobaren.map { Shape(value: $0.hpa, path: SVGPath($0.d).path) }
        numbers = lines.zahlen.compactMap { item -> Number? in
            guard item.count == 4 else { return nil }
            return Number(point: CGPoint(x: item[0], y: item[1]), angle: item[2], text: String(Int(item[3])))
        }
        centres = lines.zentren.map { centre -> Centre in
            Centre(
                isHigh: centre.art == "H",
                point: CGPoint(x: centre.x, y: centre.y),
                text: centre.hpa.map { String(Int($0)) } ?? ""
            )
        }
        nameLeft = lines.nameLinks ?? false
        way = lines.luftweg.map { SVGPath($0) }
    }
}

/// Coasts and borders, read once.
enum PressureBase {
    static let lines: (coast: Path, border: Path) = {
        guard let url = Bundle.main.url(forResource: "wetterkarte_linien", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let base = try? JSONDecoder().decode(PressureChartBase.self, from: data) else { return (Path(), Path()) }
        return (SVGPath(base.kueste).path, SVGPath(base.grenzen).path)
    }()
}

/// Colours of the 500 hPa height from cold to warm: the first below the first limit, then one per limit.
enum PressurePalette {
    private static let hex = [
        "#3d3068", "#403c79", "#3e4b88", "#3a5a91", "#366994", "#34758d", "#377b7d",
        "#467c69", "#5c7a56", "#74754a", "#836a44", "#885a41", "#844a41",
    ]
    static let colors: [Color] = hex.map { MapProbe.color($0) }

    static func color(limit: Double?, limits: [Double]) -> Color {
        guard let limit, let i = limits.firstIndex(of: limit) else { return colors[0] }
        return colors[min(i + 1, colors.count - 1)]
    }
}

/// The drawn chart; two fingers or the button enlarge it, one finger moves the enlarged chart.
struct PressureChartView: View {
    let data: PressureChartResponse
    let drawing: PressureDrawing?
    let spoken: String

    @State private var zoom: CGFloat = PressureChartView.launchZoom
    @State private var pan: CGSize = .zero
    @GestureState private var pinch: CGFloat = 1
    @GestureState private var drag: CGSize = .zero

    private static let maxZoom: CGFloat = 4
    /// Screenshots: `-mapZoom 2` opens the chart enlarged.
    private static var launchZoom: CGFloat {
        guard let text = LaunchArgs.value("-mapZoom"), let value = Double(text) else { return 1 }
        return CGFloat(value)
    }

    private var ratio: CGFloat { CGFloat(data.map.width / max(data.map.height, 1)) }
    private var shownZoom: CGFloat { min(max(zoom * pinch, 1), Self.maxZoom) }

    var body: some View {
        GeometryReader { geo in
            chart(geo.size)
                .contentShape(Rectangle())
                .gesture(dragGesture(geo.size), including: zoom > 1 ? .all : .subviews)
                .simultaneousGesture(pinchGesture(geo.size))
                .overlay(alignment: .topTrailing) { zoomButton(geo.size) }
                .onAppear {
                    if zoom > 1, pan == .zero { pan = homePan(zoom: zoom, size: geo.size) }
                }
        }
        .aspectRatio(ratio, contentMode: .fit)
        .overlay {
            if drawing == nil { ProgressView().tint(.white) }
        }
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
    }

    // MARK: gestures

    private func limited(_ value: CGSize, zoom: CGFloat, size: CGSize) -> CGSize {
        let x = size.width * (zoom - 1) / 2
        let y = size.height * (zoom - 1) / 2
        return CGSize(width: min(max(value.width, -x), x), height: min(max(value.height, -y), y))
    }

    /// The move that brings the home place as near to the middle as the edges allow.
    private func homePan(zoom: CGFloat, size: CGSize) -> CGSize {
        guard let home = data.map.standort, home.count == 2, data.map.width > 0, data.map.height > 0 else { return .zero }
        let x = size.width * (0.5 - CGFloat(home[0] / data.map.width)) * zoom
        let y = size.height * (0.5 - CGFloat(home[1] / data.map.height)) * zoom
        return limited(CGSize(width: x, height: y), zoom: zoom, size: size)
    }

    private func dragGesture(_ size: CGSize) -> some Gesture {
        DragGesture()
            .updating($drag) { value, state, _ in state = value.translation }
            .onEnded { value in
                let moved = CGSize(width: pan.width + value.translation.width, height: pan.height + value.translation.height)
                pan = limited(moved, zoom: zoom, size: size)
            }
    }

    private func pinchGesture(_ size: CGSize) -> some Gesture {
        MagnifyGesture()
            .updating($pinch) { value, state, _ in state = value.magnification }
            .onEnded { value in
                zoom = min(max(zoom * value.magnification, 1), Self.maxZoom)
                pan = limited(pan, zoom: zoom, size: size)
            }
    }

    private func zoomButton(_ size: CGSize) -> some View {
        Button {
            let next: CGFloat = zoom > 1 ? 1 : 2.2
            withAnimation(.snappy) {
                zoom = next
                pan = homePan(zoom: next, size: size)
            }
            Haptics.selection()
        } label: {
            Image(systemName: zoom > 1 ? "minus.magnifyingglass" : "plus.magnifyingglass")
                .font(.body.weight(.semibold))
                .frame(width: 44, height: 44)
                .background(Circle().fill(.black.opacity(0.45)))
        }
        .buttonStyle(.plain)
        .padding(8)
        .accessibilityLabel(zoom > 1 ? "Karte verkleinern" : "Karte vergrößern")
    }

    // MARK: drawing

    private func chart(_ size: CGSize) -> some View {
        let scale = size.width / CGFloat(max(data.map.width, 1)) * shownZoom
        let moved = limited(
            CGSize(width: pan.width + drag.width, height: pan.height + drag.height),
            zoom: shownZoom,
            size: size
        )
        // left upper corner of the chart in the view
        let origin = CGPoint(
            x: (size.width - size.width * shownZoom) / 2 + moved.width,
            y: (size.height - size.height * shownZoom) / 2 + moved.height
        )
        let chartDrawing = drawing
        let limits = data.stufen
        let home = data.map.standort
        return Canvas { context, _ in
            var map = context
            map.translateBy(x: origin.x, y: origin.y)
            map.scaleBy(x: scale, y: scale)
            PressureChartView.drawLines(chartDrawing, limits: limits, scale: scale, in: map, width: data.map.width, height: data.map.height)
            PressureChartView.drawTexts(chartDrawing, home: home, scale: scale, origin: origin, in: context)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spoken)
    }

    private static func drawLines(_ drawing: PressureDrawing?, limits: [Double], scale: CGFloat, in map: GraphicsContext, width: Double, height: Double) {
        let box = CGRect(x: 0, y: 0, width: width, height: height)
        map.fill(Path(box), with: .color(PressurePalette.color(limit: nil, limits: limits)))
        for area in drawing?.areas ?? [] {
            map.fill(area.path, with: .color(PressurePalette.color(limit: area.value, limits: limits)), style: FillStyle(eoFill: true))
        }
        let line = Color(red: 0.93, green: 0.96, blue: 0.97)
        map.stroke(PressureBase.lines.border, with: .color(line.opacity(0.28)), lineWidth: 0.7 / scale)
        map.stroke(PressureBase.lines.coast, with: .color(line.opacity(0.6)), lineWidth: 0.9 / scale)
        for isobar in drawing?.isobars ?? [] {
            // the line between high and low pressure on German charts is drawn heavier
            let points: CGFloat = isobar.value == 1015 ? 2.6 : 1.4
            map.stroke(isobar.path, with: .color(line), style: StrokeStyle(lineWidth: points / scale, lineJoin: .round))
        }
        if let way = drawing?.way {
            let color = GraphicsContext.Shading.color(wayColor)
            map.stroke(way.path, with: color, style: StrokeStyle(lineWidth: 3.5 / scale, lineCap: .round, lineJoin: .round))
            if let end = way.end { map.fill(arrowHead(from: end.from, to: end.to, length: 13 / scale), with: color) }
        }
    }

    private static let wayColor = Color(red: 0.62, green: 0.93, blue: 0.95)

    private static func arrowHead(from: CGPoint, to: CGPoint, length: CGFloat) -> Path {
        let angle = atan2(to.y - from.y, to.x - from.x)
        func corner(_ turn: CGFloat, _ distance: CGFloat) -> CGPoint {
            CGPoint(x: to.x + cos(angle + turn) * distance, y: to.y + sin(angle + turn) * distance)
        }
        var path = Path()
        path.move(to: corner(0, length * 0.5))
        path.addLine(to: corner(2.5, length * 0.8))
        path.addLine(to: corner(-2.5, length * 0.8))
        path.closeSubpath()
        return path
    }

    private static func drawTexts(_ drawing: PressureDrawing?, home: [Double]?, scale: CGFloat, origin: CGPoint, in context: GraphicsContext) {
        func place(_ p: CGPoint) -> CGPoint {
            CGPoint(x: origin.x + p.x * scale, y: origin.y + p.y * scale)
        }
        var halo = context
        halo.addFilter(.shadow(color: Color(red: 0.02, green: 0.06, blue: 0.12), radius: 2))
        for number in drawing?.numbers ?? [] {
            var turned = halo
            let point = place(number.point)
            turned.translateBy(x: point.x, y: point.y)
            turned.rotate(by: .degrees(number.angle))
            turned.draw(Text(number.text).font(.system(size: 10, weight: .semibold)).foregroundStyle(.white), at: .zero)
        }
        if let home, home.count == 2 {
            let point = place(CGPoint(x: home[0], y: home[1]))
            let dot = Path(ellipseIn: CGRect(x: point.x - 4.5, y: point.y - 4.5, width: 9, height: 9))
            halo.fill(dot, with: .color(.white))
            let left = drawing?.nameLeft ?? false
            halo.draw(
                Text("Gütersloh").font(.system(size: 13, weight: .bold)).foregroundStyle(.white),
                at: CGPoint(x: point.x + (left ? -9 : 9), y: point.y),
                anchor: left ? .trailing : .leading
            )
        }
        for centre in drawing?.centres ?? [] {
            let point = place(centre.point)
            let color = centre.isHigh ? Color(red: 0.70, green: 0.88, blue: 1.0) : Color(red: 1.0, green: 0.72, blue: 0.60)
            halo.draw(Text(centre.isHigh ? "H" : "T").font(.system(size: 25, weight: .heavy)).foregroundStyle(color), at: point)
            halo.draw(
                Text(centre.text).font(.system(size: 12, weight: .bold)).foregroundStyle(.white),
                at: CGPoint(x: point.x, y: point.y + 19)
            )
        }
    }
}

/// Scale of the coloured areas: height of the 500 hPa surface, from cold to mild air.
struct PressureScale: View {
    let limits: [Double]

    var body: some View {
        let count = min(limits.count + 1, PressurePalette.colors.count)
        VStack(alignment: .leading, spacing: 3) {
            HStack {
                Text("kalte Luft")
                Spacer()
                Text("Höhe der 500-hPa-Fläche in Dekametern").opacity(0.85)
                Spacer()
                Text("milde Luft")
            }
            .font(.system(size: 11))
            .lineLimit(1)
            .minimumScaleFactor(0.8)
            HStack(spacing: 0) {
                ForEach(0..<count, id: \.self) { i in
                    Rectangle().fill(PressurePalette.colors[i])
                }
            }
            .frame(height: 10)
            .clipShape(RoundedRectangle(cornerRadius: 3))
            .overlay(RoundedRectangle(cornerRadius: 3).stroke(.white.opacity(0.3), lineWidth: 0.5))
            GeometryReader { geo in
                ForEach(Array(limits.enumerated()), id: \.offset) { i, limit in
                    // every third limit, at the edge where its colour begins
                    if i % 3 == 1 {
                        Text(Fmt.number(limit, decimals: 0))
                            .font(.system(size: 11).monospacedDigit())
                            .opacity(0.9)
                            .fixedSize()
                            .position(x: geo.size.width * CGFloat(i + 1) / CGFloat(max(count, 1)), y: 7)
                    }
                }
            }
            .frame(height: 14)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Farben von Violett für kalte Luft bis Orange für milde Luft, Höhe der 500-Hektopascal-Fläche.")
    }
}
