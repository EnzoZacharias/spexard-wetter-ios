import ActivityKit
import SwiftUI
import WidgetKit

/// The live activity on the lock screen and in the Dynamic Island.
struct RainLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: RainActivityAttributes.self) { context in
            RainActivityView(state: context.state, place: context.attributes.place, stale: context.isStale)
                .activityBackgroundTint(Color(red: 0.05, green: 0.12, blue: 0.26))
                .activitySystemActionForegroundColor(Color.white)
                .widgetURL(URL(string: "spexardwetter://radar"))
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    Image(systemName: context.state.icon)
                        .font(.title2)
                        .foregroundStyle(Palette.rain)
                        .padding(.leading, 4)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    RainCountdown(state: context.state, width: 72)
                        .font(.title3.weight(.semibold))
                }
                DynamicIslandExpandedRegion(.center) {
                    Text(context.state.headline)
                        .font(.headline)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    VStack(spacing: 6) {
                        RainActivityChart(state: context.state)
                        RainActivityFooter(state: context.state, stale: context.isStale)
                    }
                }
            } compactLeading: {
                Image(systemName: context.state.icon).foregroundStyle(Palette.rain)
            } compactTrailing: {
                RainCountdown(state: context.state, width: 46)
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(context.isStale ? Color.orange : Color.white)
            } minimal: {
                Image(systemName: context.state.icon).foregroundStyle(Palette.rain)
            }
            .widgetURL(URL(string: "spexardwetter://radar"))
        }
    }
}
