import SwiftUI

/// The words that teach Pinball, drawn over the table at the moment
/// they're needed: how to flip before a first game, what to aim at until
/// the first points, and a line when a ball is saved. Never takes touches.
struct PinballCoach: View {
    let state: PinballState
    /// The island (or notch, or drawn pill), in screen points.
    let cutout: CGRect

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var pulsing = false
    @State private var note: String?

    var body: some View {
        GeometryReader { area in
            let size = area.size
            let k = size.width / 402
            let centre = size.width / 2
            ZStack {
                if state.teachesIsland {
                    island(centre: centre)
                }
                if state.showsFlipHint {
                    flipHint(size: size, k: k)
                        .transition(.opacity)
                }
                if let note {
                    Text(note)
                        .font(Typeface.caption())
                        .foregroundStyle(Ink.primary)
                        .position(x: centre, y: cutout.maxY + 30)
                        .transition(.opacity)
                }
            }
            .animation(.easeOut(duration: 0.3), value: state.showsFlipHint)
            .animation(.easeOut(duration: 0.3), value: note)
        }
        .allowsHitTesting(false)
        .onChange(of: state.savedBalls) { say("Ball saved") }
        .onChange(of: state.firstHits) { say("That\u{2019}s it.") }
    }

    private func island(centre: CGFloat) -> some View {
        ZStack {
            Capsule()
                .stroke(Ink.primary, lineWidth: 1.5)
                .frame(width: cutout.width + 14, height: cutout.height + 14)
                .scaleEffect(pulsing && !reduceMotion ? 1.22 : 1)
                .opacity(pulsing && !reduceMotion ? 0 : 0.9)
                .position(x: cutout.midX, y: cutout.midY)
            if note == nil {
                Text("Hit this")
                    .font(Typeface.caption())
                    .foregroundStyle(Ink.primary)
                    .position(x: centre, y: cutout.maxY + 30)
            }
        }
        .onAppear {
            guard !reduceMotion else { return }
            withAnimation(.easeOut(duration: 1.4).repeatForever(autoreverses: false)) { pulsing = true }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Hit the island to score")
    }

    private func flipHint(size: CGSize, k: CGFloat) -> some View {
        ZStack {
            Text("Tap left or right to flip")
                .font(Typeface.body())
                .foregroundStyle(Ink.primary)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .frame(width: size.width - 48)
                .position(x: size.width / 2, y: size.height - 238 * k)
            Rectangle()
                .fill(Ink.tertiary)
                .frame(width: 1, height: 54 * k)
                .position(x: size.width / 2, y: size.height - 40 * k)
            Text("Left")
                .font(Typeface.caption())
                .foregroundStyle(Ink.secondary)
                .position(x: size.width * 0.25, y: size.height - 40 * k)
            Text("Right")
                .font(Typeface.caption())
                .foregroundStyle(Ink.secondary)
                .position(x: size.width * 0.75, y: size.height - 40 * k)
        }
    }

    private func say(_ words: String) {
        note = words
        AccessibilityNotification.Announcement(words).post()
        Task {
            try? await Task.sleep(for: .seconds(1.6))
            if note == words { note = nil }
        }
    }
}
