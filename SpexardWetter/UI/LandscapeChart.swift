import SwiftUI

/// Opens a chart over the whole screen, lying on its side.
struct LandscapeButton: View {
    let title: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: "arrow.up.left.and.arrow.down.right")
                .font(.caption2.weight(.semibold))
                .opacity(0.75)
                .frame(minWidth: 20, minHeight: 18)
                // reacts around the small symbol too (44 points)
                .contentShape(Rectangle().inset(by: -11))
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(title) quer über den ganzen Bildschirm")
    }
}

/// A chart in landscape. The content is turned, not the app: that also works while the rotation of
/// the iPhone is locked, and every other page stays upright.
struct LandscapeChart<Content: View>: View {
    @ViewBuilder let content: Content
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        GeometryReader { geo in
            content
                .overlay(alignment: .topTrailing) {
                    Button { dismiss() } label: {
                        Image(systemName: "xmark")
                            .font(.subheadline.weight(.semibold))
                            .frame(width: 34, height: 34)
                            .background(Circle().fill(.white.opacity(0.18)))
                            .contentShape(Rectangle().inset(by: -6))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Schließen")
                }
                .padding(.vertical, 20)
                // the camera on one side, the home indicator on the other
                .padding(.leading, 64)
                .padding(.trailing, 40)
                .frame(width: geo.size.height, height: geo.size.width)
                .rotationEffect(.degrees(90))
                .position(x: geo.size.width / 2, y: geo.size.height / 2)
        }
        .ignoresSafeArea()
        .foregroundStyle(.white)
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
        .screenBackground()
        .statusBarHidden()
        .accessibilityAction(.escape) { dismiss() }
    }
}
