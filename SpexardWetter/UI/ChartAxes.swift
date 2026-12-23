import Charts
import SwiftUI

/// Axes that several charts share.
@MainActor
enum ChartAxes {
    /// Months below a chart of many weeks: the first of every month while there is room, else of every other.
    @AxisContentBuilder
    static func months(_ days: [Date]) -> some AxisContent {
        AxisMarks(values: firstOfMonths(days)) { value in
            AxisGridLine().foregroundStyle(.white.opacity(0.12))
            AxisValueLabel {
                if let date = value.as(Date.self) {
                    Text(HistoryWords.axisLabel(date, unit: .monate)).foregroundStyle(.white.opacity(0.75))
                }
            }
        }
    }

    /// Numbers on the left with faint lines, at places the chart chooses.
    @AxisContentBuilder
    static func values(count: Int = 4, _ label: @escaping (Double) -> String) -> some AxisContent {
        AxisMarks(position: .leading, values: .automatic(desiredCount: count)) { value in
            AxisGridLine().foregroundStyle(.white.opacity(0.12))
            AxisValueLabel {
                if let v = value.as(Double.self) { Text(label(v)).foregroundStyle(.white.opacity(0.75)) }
            }
        }
    }

    /// Numbers on the left at given places.
    @AxisContentBuilder
    static func values(_ at: [Double], _ label: @escaping (Double) -> String) -> some AxisContent {
        AxisMarks(position: .leading, values: at) { value in
            AxisGridLine().foregroundStyle(.white.opacity(0.12))
            AxisValueLabel {
                if let v = value.as(Double.self) { Text(label(v)).foregroundStyle(.white.opacity(0.75)) }
            }
        }
    }

    private static func firstOfMonths(_ days: [Date]) -> [Date] {
        guard let first = days.first, let last = days.last,
              var month = Fmt.calendar.dateInterval(of: .month, for: first)?.start else { return [] }
        var out: [Date] = []
        while month <= last {
            if month >= first { out.append(month) }
            guard let next = Fmt.calendar.date(byAdding: .month, value: 1, to: month) else { break }
            month = next
        }
        return out.count > 7 ? out.enumerated().filter { $0.offset % 2 == 0 }.map(\.element) : out
    }
}
