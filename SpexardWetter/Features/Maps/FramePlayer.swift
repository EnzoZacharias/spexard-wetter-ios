import SwiftUI

/// Play button, time slider and day or hour marks for a series of map frames.
struct FramePlayer: View {
    struct Tick: Identifiable {
        /// Position 0...1 along the slider.
        let at: Double
        let label: String

        var id: Double { at }
    }

    let count: Int
    @Binding var index: Int
    @Binding var playing: Bool
    let sliderLabel: String
    let valueText: String
    var ticks: [Tick] = []
    var loading = false

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            Button {
                Haptics.selection()
                playing.toggle()
            } label: {
                Group {
                    if loading && playing {
                        ProgressView().tint(.white)
                    } else {
                        Image(systemName: playing ? "pause.fill" : "play.fill").font(.title3)
                    }
                }
                .frame(width: 48, height: 48)
                .background(Circle().fill(.white.opacity(0.22)))
            }
            .buttonStyle(.plain)
            .disabled(count < 2)
            .accessibilityLabel(playing ? "Film anhalten" : "Film abspielen")

            VStack(spacing: 2) {
                slider
                tickRow
                    .frame(height: 15)
                    .padding(.horizontal, 12)
            }
        }
    }

    private var slider: some View {
        Slider(
            value: Binding(
                get: { Double(index) },
                set: { value in
                    playing = false
                    let new = min(max(Int(value.rounded()), 0), max(count - 1, 0))
                    if new != index {
                        index = new
                        Haptics.selection()
                    }
                }
            ),
            in: 0...Double(max(count - 1, 1)),
            step: 1
        )
        .tint(.white)
        .disabled(count < 2)
        .accessibilityLabel(sliderLabel)
        .accessibilityValue(valueText)
    }

    private var tickRow: some View {
        GeometryReader { geo in
            ForEach(ticks) { tick in
                Text(tick.label)
                    .font(.system(size: 11, weight: .medium).monospacedDigit())
                    .opacity(0.85)
                    .fixedSize()
                    .position(x: min(max(geo.size.width * CGFloat(tick.at), 8), geo.size.width - 8), y: 8)
            }
        }
        .accessibilityHidden(true)
    }
}
