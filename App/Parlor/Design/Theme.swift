import CoreText
import SwiftUI

/// Design tokens from DESIGN.md. Every colour, size and spring in the app
/// comes from here, so the whole look can be tuned in one place.

/// Black and white only. Levels are steps of white's opacity.
enum Ink {
    static let primary = Color.white
    static let secondary = Color.white.opacity(0.56)
    static let tertiary = Color.white.opacity(0.28)
    static let line = Color.white.opacity(0.14)
    static let fill = Color.white.opacity(0.06)
    static let ground = Color.black
    /// Loss only: under 1% of the screen, for under a second.
    static let signal = Color(red: 1, green: 0.231, blue: 0.188)
}

/// One type family, two weights: Geist for words, Geist Mono for numbers,
/// bundled in Fonts/ under the SIL Open Font License (Fonts/Geist-OFL.txt).
///
/// Sizes follow the iPhone's text-size setting, except `cellNumber`, which
/// is sized to fit a board cell.
enum Typeface {
    static func display() -> Font { .custom("Geist-Regular", size: 44, relativeTo: .largeTitle) }
    static func title() -> Font { .custom("Geist-Medium", size: 22, relativeTo: .title2) }
    static func body() -> Font { .custom("Geist-Regular", size: 17, relativeTo: .body) }
    static func caption() -> Font { .custom("Geist-Regular", size: 13, relativeTo: .caption) }
    /// Scores and timers. Every digit is the same width, so they never jitter.
    static func score() -> Font { .custom("GeistMono-Regular", size: 22, relativeTo: .title2) }
    /// The one big number at the end of a run: final chips, or a place.
    static func result() -> Font { .custom("GeistMono-Regular", size: 88, relativeTo: .largeTitle) }
    /// Small numbers in captions and status lines.
    static func number(_ size: CGFloat = 15, medium: Bool = false) -> Font {
        .custom(medium ? "GeistMono-Medium" : "GeistMono-Regular", size: size, relativeTo: .caption)
    }
    /// Numbers inside a board cell: sized to the cell, not the text setting.
    static func cellNumber(_ size: CGFloat, medium: Bool = false) -> Font {
        .custom(medium ? "GeistMono-Medium" : "GeistMono-Regular", fixedSize: size)
    }

    /// Makes the bundled fonts available. Called once at launch.
    static func registerFonts() {
        for name in ["Geist-Regular", "Geist-Medium", "GeistMono-Regular", "GeistMono-Medium"] {
            guard let url = Bundle.main.url(forResource: name, withExtension: "ttf") else { continue }
            CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil)
        }
    }
}

enum Space {
    static let margin: CGFloat = 24
    static let section: CGFloat = 48
    static let unit: CGFloat = 8
}

enum Motion {
    /// Interface: quick, no bounce.
    static let interface = Animation.spring(duration: 0.22, bounce: 0)
    /// Cards: a small settle.
    static let card = Animation.spring(duration: 0.32, bounce: 0.12)
    /// Rolling numbers.
    static let number = Animation.spring(duration: 0.16, bounce: 0)
    /// Pressed state.
    static let press = Animation.spring(duration: 0.08, bounce: 0)
    /// Delay between items in a cascade.
    static let stagger: Double = 0.024

    /// How long a game's last moment stays on screen before its result
    /// appears: long enough to see the final card, mine or score land.
    static func resultPause(reduceMotion: Bool) -> Duration {
        reduceMotion ? .milliseconds(800) : .milliseconds(1600)
    }

    /// The hand-off from a game to its result, and back again.
    static func handOff(reduceMotion: Bool) -> Animation {
        reduceMotion ? .easeOut(duration: 0.2) : .easeInOut(duration: 0.4)
    }
}

extension View {
    /// The win: the whole screen inverts black and white for an instant.
    /// Parlor's only celebration.
    func inversionFlash(_ isOn: Bool) -> some View {
        overlay {
            Rectangle()
                .fill(.white)
                .blendMode(.difference)
                .opacity(isOn ? 1 : 0)
                .ignoresSafeArea()
                .allowsHitTesting(false)
        }
    }
}

/// A hairline: one physical pixel.
struct Hairline: View {
    @Environment(\.displayScale) private var scale
    var body: some View {
        Rectangle().fill(Ink.line).frame(height: 1 / scale)
    }
}

/// Which way a word's touch area grows to reach a fingertip's size.
nonisolated enum TapReach {
    /// Evenly above and below.
    case even
    /// Mostly upward: for a row with more buttons just below it.
    case up
    /// Mostly downward: for a row with more buttons just above it.
    case down
}

extension EnvironmentValues {
    @Entry var tapReach = TapReach.even
}

/// A touch area of at least 44 × 44 points around a word. It changes only
/// what responds to a tap, not how big the word is or where it sits.
nonisolated struct TapArea: Shape {
    var reach = TapReach.even

    static let minimum: CGFloat = 44
    /// The most an area grows toward a neighbouring row. Rows of buttons
    /// are 16 points apart, so each takes half and they never overlap.
    static let towardNeighbour: CGFloat = 8

    func path(in rect: CGRect) -> Path {
        let width = max(rect.width, Self.minimum)
        let height = max(rect.height, Self.minimum)
        let extra = height - rect.height
        let short = min(extra / 2, Self.towardNeighbour)
        let above: CGFloat = switch reach {
        case .even: extra / 2
        case .up: extra - short
        case .down: short
        }
        return Path(CGRect(x: rect.midX - width / 2, y: rect.minY - above, width: width, height: height))
    }
}

private struct TapTarget: ViewModifier {
    @Environment(\.tapReach) private var reach

    func body(content: Content) -> some View {
        content.contentShape(TapArea(reach: reach))
    }
}

extension View {
    /// Gives a word a fingertip-sized touch area.
    func tapTarget() -> some View {
        modifier(TapTarget())
    }

    /// Sets which way the touch areas of the words inside grow.
    func tapReach(_ reach: TapReach) -> some View {
        environment(\.tapReach, reach)
    }
}

/// Text buttons, the only kind of button in Parlor: a word that dips
/// slightly when pressed.
struct WordButtonStyle: ButtonStyle {
    var color: Color = Ink.primary
    var font: Font = Typeface.body()
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(font)
            .foregroundStyle(color)
            .tapTarget()
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .opacity(configuration.isPressed ? 0.6 : 1)
            .animation(Motion.press, value: configuration.isPressed)
    }
}
