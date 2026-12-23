import SwiftUI

extension View {
    /// Screenshots: with the launch argument `-scrollBottom` a scroll view starts at its end.
    func screenshotAtBottom() -> some View {
        let atBottom = ProcessInfo.processInfo.arguments.contains("-scrollBottom")
        return defaultScrollAnchor(atBottom ? UnitPoint.bottom : nil)
    }
}
