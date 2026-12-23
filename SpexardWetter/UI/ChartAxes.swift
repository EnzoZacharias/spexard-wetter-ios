import Charts
import SwiftUI

/// Axes that several charts share.
@MainActor
enum ChartAxes {
    /// Hours or days below a chart over time, twice as many in landscape (`wide`). The label stands
    /// right of its line: a line at the very end has no room for one. `lines`: off on a coloured area.
    @AxisContentBuilder
    static func times(_ domain: ClosedRange<Date>, wide: Bool = false, lines: Bool = true) -> some AxisContent {
        let span = domain.upperBound.timeIntervalSince(domain.lowerBound)
        let daily = span >= 80 * 3600
        let end = domain.upperBound.addingTimeInterval(-span * (daily ? 0.08 : 0.04))
        AxisMarks(values: ChartTime.ticks(from: domain.lowerBound, to: domain.upperBound, wide: wide)) { value in
            AxisGridLine().foregroundStyle(.white.opacity(lines ? 0.12 : 0))
            AxisValueLabel {
                if let date = value.as(Date.self), date <= end {
                    Text(ChartTime.label(date, daily: daily)).foregroundStyle(.white.opacity(0.75))
                }
            }
        }
    }

    /// Months below a chart of many weeks: the first of every month while there is room, else of every
    /// other. In January a course since New Year has none yet, then about five days with their date.
    @AxisContentBuilder
    static func months(_ days: [Date]) -> some AxisContent {
        let months = firstOfMonths(days)
        AxisMarks(values: months.isEmpty ? someDays(days) : months) { value in
            AxisGridLine().foregroundStyle(.white.opacity(0.12))
            AxisValueLabel {
                if let date = value.as(Date.self) {
                    Text(months.isEmpty ? Fmt.dayMonth(date) : HistoryWords.axisLabel(date, unit: .monate)).foregroundStyle(.white.opacity(0.75))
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

    private static func someDays(_ days: [Date]) -> [Date] {
        let step = max(1, (days.count + 4) / 5)
        // the label needs room right of its line
        let last = days.count - max(1, (days.count + 9) / 10)
        return stride(from: 0, to: max(last, 1), by: step).compactMap { days.indices.contains($0) ? days[$0] : nil }
    }

    /// The label stands right of its line: a month that begins at the very end has no room for one.
    private static func firstOfMonths(_ days: [Date]) -> [Date] {
        guard let first = days.first, let last = days.last,
              var month = Fmt.calendar.dateInterval(of: .month, for: first)?.start else { return [] }
        let end = last.addingTimeInterval(-last.timeIntervalSince(first) * 0.08)
        var out: [Date] = []
        while month <= end {
            if month >= first { out.append(month) }
            guard let next = Fmt.calendar.date(byAdding: .month, value: 1, to: month) else { break }
            month = next
        }
        return out.count > 7 ? out.enumerated().filter { $0.offset % 2 == 0 }.map(\.element) : out
    }
}
