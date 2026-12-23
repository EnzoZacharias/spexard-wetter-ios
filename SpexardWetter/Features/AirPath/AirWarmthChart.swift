import Charts
import SwiftUI

/// The curve of the air temperature in 1.5 km height.
struct AirWarmthChart: View {
    let dates: [Date]
    let values: [Double]

    var body: some View {
        let low = (values.min() ?? 0) - 1
        let high = max((values.max() ?? 1) + 1, low + 6)
        Chart {
            ForEach(dates.indices, id: \.self) { i in
                LineMark(x: .value("Zeit", dates[i]), y: .value("Temperatur", values[i]))
                    .foregroundStyle(Palette.warm)
                    .lineStyle(StrokeStyle(lineWidth: 2.5))
                    .interpolationMethod(.monotone)
            }
            if low < 0, high > 0 {
                RuleMark(y: .value("Null", 0.0))
                    .foregroundStyle(.white.opacity(0.5))
                    .lineStyle(StrokeStyle(lineWidth: 1, dash: [3, 3]))
            }
        }
        .chartYScale(domain: low...high)
        .chartXAxis {
            AxisMarks(values: ChartTime.ticks(from: dates[0], to: dates[dates.count - 1])) { value in
                AxisGridLine().foregroundStyle(.white.opacity(0.12))
                AxisValueLabel {
                    if let date = value.as(Date.self) {
                        Text(ChartTime.label(date, daily: false)).foregroundStyle(.white.opacity(0.75))
                    }
                }
            }
        }
        .chartYAxis { ChartAxes.values { Fmt.temp($0) } }
        .chartFinger(dates) { date in
            let value = dates.firstIndex(of: date).map { values[$0] }
            return "\(Fmt.weekdayShort(date)) \(Fmt.time(date)) Uhr: \(Fmt.temp(value, decimals: 1))"
        }
        .frame(height: 130)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Temperatur in 1,5 Kilometern Höhe, nächste 48 Stunden")
        .accessibilityValue("Von \(Fmt.temp(values.first)) auf \(Fmt.temp(values.last)), dazwischen \(Fmt.temp(values.min())) bis \(Fmt.temp(values.max()))")
    }
}
