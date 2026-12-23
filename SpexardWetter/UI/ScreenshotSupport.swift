import SwiftUI

extension View {
    /// Screenshots: with the launch argument `-scrollBottom` a scroll view starts at its end, with
    /// `-scrollAt 0.5` in its middle.
    func screenshotAtBottom() -> some View {
        let atBottom = ProcessInfo.processInfo.arguments.contains("-scrollBottom")
        let share = LaunchArgs.value("-scrollAt").flatMap(Double.init) ?? (atBottom ? 1 : nil)
        return defaultScrollAnchor(share.map { UnitPoint(x: 0.5, y: $0) })
    }
}
