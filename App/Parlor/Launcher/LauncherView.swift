import SwiftUI

/// The first screen: game names, large and left-aligned, sitting low where
/// the thumb reaches. Under each, one quiet line. Nothing else.
struct LauncherView: View {
    @Environment(AppModel.self) private var model
    let names: Namespace.ID
    let onOpen: (GameKind) -> Void
    let onOpenToday: () -> Void

    @AppStorage("hapticsOn") private var hapticsOn = true
    @AppStorage("soundOn") private var soundOn = true

    var body: some View {
        // Refreshes the lines every minute, for the daily board changing
        // at midnight.
        TimelineView(.everyMinute) { context in
            // Sits low on the screen when it fits, and scrolls when it
            // doesn't: a small phone, or large text.
            GeometryReader { area in
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        Spacer(minLength: Space.unit * 2)
                        today(now: context.date)
                            .padding(.bottom, Space.unit * 2)
                        ForEach(model.launcherOrder) { game in
                            row(for: game)
                        }
                        footer
                            .padding(.top, Space.section / 2)
                    }
                    .padding(.horizontal, Space.margin)
                    .padding(.bottom, Space.unit)
                    .frame(minHeight: area.size.height, alignment: .bottom)
                }
                .scrollBounceBehavior(.basedOnSize)
                .scrollIndicators(.hidden)
            }
        }
    }

    /// Today's challenge, above the games. The dot is hollow until it's
    /// done and solid afterwards.
    private func today(now: Date) -> some View {
        let state = model.today(now: now)
        return HStack(alignment: .center, spacing: 0) {
            Button {
                Haptics.shared.light()
                Sounds.shared.play(.tap)
                onOpenToday()
            } label: {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Today")
                        .font(Typeface.caption())
                        .foregroundStyle(Ink.secondary)
                    HStack(alignment: .firstTextBaseline, spacing: 10) {
                        Circle()
                            .fill(state.isDone ? Ink.primary : .clear)
                            .overlay { Circle().strokeBorder(Ink.primary, lineWidth: 1) }
                            .frame(width: 11, height: 11)
                        Text("Mines challenge")
                            .font(Typeface.title())
                            .foregroundStyle(Ink.primary)
                            .multilineTextAlignment(.leading)
                    }
                    Text(state.line)
                        .font(Typeface.number(13))
                        .foregroundStyle(Ink.secondary)
                        .contentTransition(.numericText())
                        .multilineTextAlignment(.leading)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(Space.unit * 2)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityElement(children: .combine)
            if state.isDone, let text = model.todayShareText(now: now) {
                ShareLink(item: text) {
                    Text("Share")
                        .font(Typeface.body())
                        .foregroundStyle(Ink.primary)
                        .frame(minWidth: 60, minHeight: 44)
                        .contentShape(Rectangle())
                }
                .padding(.trailing, Space.unit)
            }
        }
        .background {
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .strokeBorder(Ink.line, lineWidth: 1)
        }
    }

    private func row(for game: GameKind) -> some View {
        let line = model.launcherLine(for: game)
        return Button {
            Haptics.shared.light()
            Sounds.shared.play(.tap)
            onOpen(game)
        } label: {
            VStack(alignment: .leading, spacing: 4) {
                Text(game.name)
                    .font(Typeface.display())
                    .tracking(-0.9)
                    .foregroundStyle(game.isPlayable ? Ink.primary : Ink.tertiary)
                    // On the way back from a game it starts in the title's
                    // smaller frame: shrink to fit that rather than truncate.
                    .lineLimit(1)
                    .minimumScaleFactor(0.4)
                    .matchedGeometryEffect(id: game.id, in: names, isSource: true)
                Text(line.text)
                    .font(Typeface.number(13))
                    .foregroundStyle(Ink.secondary)
                    .contentTransition(.numericText())
                    .multilineTextAlignment(.leading)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.vertical, 10)
            .contentShape(Rectangle())
        }
        .buttonStyle(RowPressStyle())
        .disabled(!game.isPlayable)
        .accessibilityLabel(game.name)
        .accessibilityValue(line.text)
    }

    private var footer: some View {
        HStack(spacing: Space.unit * 3) {
            Button(soundOn ? "Sound on" : "Sound off") {
                soundOn.toggle()
                Haptics.shared.tick()
                Sounds.shared.play(.tap)
            }
            .buttonStyle(WordButtonStyle(color: Ink.secondary, font: Typeface.caption()))
            Button(hapticsOn ? "Haptics on" : "Haptics off") {
                hapticsOn.toggle()
                Haptics.shared.tick()
                Sounds.shared.play(.tap)
            }
            .buttonStyle(WordButtonStyle(color: Ink.secondary, font: Typeface.caption()))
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
