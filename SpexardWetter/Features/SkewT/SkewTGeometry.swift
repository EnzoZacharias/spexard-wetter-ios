import SwiftUI

/// Coordinates of the Skew-T log-p diagram: pressure logarithmic upwards, lines of equal temperature
/// leaning to the right. On the narrow phone they lean less than 45 degrees when the data needs it.
struct SkewTGeometry {
    static let left: CGFloat = 32
    static let right: CGFloat = 40
    static let top: CGFloat = 8
    static let bottom: CGFloat = 22

    let size: CGSize
    let pBottom: Double
    let pTop: Double
    private let plotWidth: Double
    private let plotHeight: Double
    private let logRange: Double
    /// Temperature at the left lower corner.
    private let tLeft: Double
    private let kelvinPerPoint: Double
    /// Shift of an isotherm in kelvin per unit of ln(pBottom / p).
    private let skew: Double

    /// `values`: pressure and temperature of everything that must be visible.
    init(size: CGSize, values: [(p: Double, t: Double)], pBottom: Double, pTop: Double) {
        self.size = size
        self.pBottom = pBottom
        self.pTop = pTop
        let width = Double(max(size.width - Self.left - Self.right, 80))
        let height = Double(max(size.height - Self.top - Self.bottom, 80))
        let range = log(pBottom / pTop)
        plotWidth = width
        plotHeight = height
        logRange = range

        let points: [(t: Double, up: Double)] = values.map { (t: $0.t, up: log(pBottom / $0.p) / range) }
        func extent(_ lean: Double) -> (low: Double, high: Double) {
            var low = Double.infinity
            var high = -Double.infinity
            for point in points {
                let x = point.t + lean * point.up
                low = min(low, x)
                high = max(high, x)
            }
            if low > high { return (low: -20, high: 20) }
            return (low: low, high: high)
        }

        let margin = 8.0
        let start = extent(0)
        var bestSpan = max(52, start.high - start.low + margin)
        var bestLean = 0.0
        var middle = (start.low + start.high) / 2
        var found = false
        // first a compact axis, a wider one only when the data does not fit
        for limit in [60.0, 90.0] {
            if found { break }
            var share = height / width
            for _ in 0..<40 {
                if found { break }
                for span in stride(from: 52.0, through: limit, by: 2.0) {
                    let now = extent(share * span)
                    if now.high - now.low + margin <= span {
                        bestSpan = span
                        bestLean = share * span
                        middle = (now.low + now.high) / 2
                        found = true
                        break
                    }
                }
                share *= 0.92
            }
        }
        tLeft = middle - bestSpan / 2
        kelvinPerPoint = bestSpan / width
        skew = bestLean / range
    }

    var plot: CGRect {
        CGRect(x: Self.left, y: Self.top, width: CGFloat(plotWidth), height: CGFloat(plotHeight))
    }

    /// Range of temperatures that occurs somewhere in the diagram.
    var temperatures: ClosedRange<Double> {
        let low = tLeft - skew * logRange
        let high = tLeft + plotWidth * kelvinPerPoint
        return low...max(low, high)
    }

    func y(_ p: Double) -> CGFloat {
        Self.top + CGFloat(plotHeight * (1 - log(pBottom / p) / logRange))
    }

    func x(_ t: Double, _ p: Double) -> CGFloat {
        Self.left + CGFloat((t + skew * log(pBottom / p) - tLeft) / kelvinPerPoint)
    }

    func point(_ t: Double, _ p: Double) -> CGPoint {
        CGPoint(x: x(t, p), y: y(p))
    }

    /// Pressure at a height of the view.
    func pressure(_ y: CGFloat) -> Double {
        let share = 1 - Double(y - Self.top) / plotHeight
        return pBottom / exp(share * logRange)
    }

    /// Line through pressures and temperatures; a missing value interrupts it.
    func path(_ pressures: [Double?], _ values: [Double?]) -> Path {
        var path = Path()
        var drawing = false
        for (i, pressure) in pressures.enumerated() {
            guard let p = pressure, p > 0, i < values.count, let t = values[i] else {
                drawing = false
                continue
            }
            if drawing {
                path.addLine(to: point(t, p))
            } else {
                path.move(to: point(t, p))
                drawing = true
            }
        }
        return path
    }
}

/// Wind barb: the staff points to where the wind comes from, half feather 5, feather 10, triangle 50 knots.
struct WindBarb {
    let lines: Path
    let triangles: Path
    let calm: Bool

    init(at center: CGPoint, from degrees: Double, kmh: Double, length: CGFloat) {
        var staff = Path()
        var filled = Path()
        var knots = Int((kmh / 1.852 / 5).rounded()) * 5
        guard knots >= 5 else {
            lines = staff
            triangles = filled
            calm = true
            return
        }
        let angle = CGFloat(degrees * .pi / 180)
        let along = CGPoint(x: sin(angle), y: -cos(angle))
        // feathers stand on the clockwise side, as on charts of the northern hemisphere
        let side = CGPoint(x: -along.y, y: along.x)
        func at(_ distance: CGFloat, _ out: CGFloat = 0) -> CGPoint {
            CGPoint(
                x: center.x + along.x * distance + side.x * out,
                y: center.y + along.y * distance + side.y * out
            )
        }
        let feather = length * 0.5
        let step = length * 0.18
        staff.move(to: at(0))
        staff.addLine(to: at(length))
        var position = length
        while knots >= 50 {
            filled.move(to: at(position))
            filled.addLine(to: at(position, feather))
            filled.addLine(to: at(position - step * 1.4))
            filled.closeSubpath()
            position -= step * 1.8
            knots -= 50
        }
        while knots >= 10 {
            staff.move(to: at(position))
            staff.addLine(to: at(position + feather * 0.35, feather))
            position -= step
            knots -= 10
        }
        if knots >= 5 {
            // a single half feather stands away from the end, so it is not read as a full one
            if position == length { position -= step }
            staff.move(to: at(position))
            staff.addLine(to: at(position + feather * 0.18, feather * 0.5))
        }
        lines = staff
        triangles = filled
        calm = false
    }
}
