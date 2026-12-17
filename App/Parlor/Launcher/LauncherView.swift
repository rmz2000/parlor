import SwiftUI

/// The first screen: game names, large and left-aligned, sitting low where
/// the thumb reaches. Under each, one quiet line. Nothing else.
struct LauncherView: View {
    @Environment(AppModel.self) private var model
    let names: Namespace.ID
    let onOpen: (GameKind) -> Void

    @AppStorage("hapticsOn") private var hapticsOn = true
    @AppStorage("soundOn") private var soundOn = true

    var body: some View {
        // Refreshes the lines every minute, for the daily board changing
        // at midnight.
        TimelineView(.everyMinute) { context in
            VStack(alignment: .leading, spacing: 0) {
                Spacer(minLength: Space.section)
                ForEach(GameKind.allCases) { game in
                    row(for: game, now: context.date)
                }
                footer
                    .padding(.top, Space.section / 2)
            }
            .padding(.horizontal, Space.margin)
            .padding(.bottom, Space.unit)
        }
    }

    private func row(for game: GameKind, now: Date) -> some View {
        Button {
            Haptics.shared.light()
            Sounds.shared.play(.tap)
            onOpen(game)
        } label: {
            VStack(alignment: .leading, spacing: 4) {
                Text(game.name)
                    .font(Typeface.display())
                    .tracking(-0.9)
                    .foregroundStyle(game.isPlayable ? Ink.primary : Ink.tertiary)
                    .matchedGeometryEffect(id: game.id, in: names, isSource: true)
                Text(game.isPlayable ? (model.launcherLine(for: game, now: now) ?? " ") : "Soon")
                    .font(Typeface.number(13))
                    .foregroundStyle(game.isPlayable ? Ink.secondary : Ink.tertiary)
                    .contentTransition(.numericText())
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.vertical, 10)
            .contentShape(Rectangle())
        }
        .buttonStyle(RowPressStyle())
        .disabled(!game.isPlayable)
        .accessibilityLabel(game.name)
        .accessibilityValue(game.isPlayable ? (model.launcherLine(for: game, now: now) ?? "") : "Coming soon")
    }

    private var footer: some View {
        HStack(spacing: Space.unit * 3) {
            Button(soundOn ? "Sound on" : "Sound off") {
                soundOn.toggle()
                Haptics.shared.tick()
                Sounds.shared.play(.tap)
            }
            .buttonStyle(WordButtonStyle(color: Ink.tertiary, font: Typeface.caption()))
            Button(hapticsOn ? "Haptics on" : "Haptics off") {
                hapticsOn.toggle()
                Haptics.shared.tick()
                Sounds.shared.play(.tap)
            }
            .buttonStyle(WordButtonStyle(color: Ink.tertiary, font: Typeface.caption()))
            Spacer()
        }
    }
}

/// A list row that eases in a touch when pressed and slides right, as the
/// design asks for the highlighted name.
struct RowPressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .offset(x: configuration.isPressed ? 6 : 0)
            .opacity(configuration.isPressed ? 0.7 : 1)
            .animation(Motion.interface, value: configuration.isPressed)
    }
}
