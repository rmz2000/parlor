import ParlorCore
import SwiftUI

/// The end of every game in Parlor: the result, then Back and Again.
///
/// Each game keeps its own title bar above this and fills in a
/// `RunSummary`. Games with modes (Mines' difficulties, Solitaire's draw)
/// pass them as `accessory`, in the same place they sit during play, so
/// the next game can be chosen right here. `primary` is usually
/// `AgainButton`; a daily Mines board, which can't be replayed, shares
/// instead.
struct ResultScreen<Accessory: View, Primary: View>: View {
    let summary: RunSummary
    let onBack: () -> Void
    @ViewBuilder var accessory: Accessory
    @ViewBuilder var primary: Primary

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            // The result starts at the same height in every game, however
            // many rows it has, so moving between games nothing shifts.
            GeometryReader { proxy in
                summary
                    .padding(.top, max(Space.section, proxy.size.height * 0.3))
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            }
            accessory
            HStack {
                Button("Back", action: onBack)
                    .buttonStyle(WordButtonStyle(color: Ink.secondary))
                Spacer()
                primary
            }
            .tapReach(.down)
            .padding(.top, Space.unit * 2)
        }
    }
}

extension ResultScreen where Accessory == EmptyView {
    init(summary: RunSummary, onBack: @escaping () -> Void, @ViewBuilder primary: () -> Primary) {
        self.init(summary: summary, onBack: onBack, accessory: { EmptyView() }, primary: primary)
    }
}

/// "Again": the one way to start the next game from a result.
struct AgainButton: View {
    let action: () -> Void

    var body: some View {
        Button("Again", action: action)
            .buttonStyle(WordButtonStyle(font: Typeface.title()))
    }
}

/// The words under a result for a personal best, the same in every game:
/// "New best", "Your best", or how far off it was.
extension PersonalBest {
    /// `format` turns a margin or best into words, like "0:07" or "1,200".
    func words(first: String, format: (Double) -> String) -> String {
        switch self {
        case .first: first
        case .improved(let margin): format(margin) == format(0) ? "New best" : "New best by \(format(margin))"
        case .matched: "Your best"
        case .behind(_, let best): "Best \(format(best))"
        }
    }

    /// Whether the line under the result is drawn bright.
    var isBright: Bool {
        switch self {
        case .improved: true
        case .first, .matched, .behind: false
        }
    }
}

/// One large number, one line saying what it means, then a short table of
/// facts. Every game's result is drawn with this.
struct RunSummary: View {
    struct Row: Identifiable {
        let label: String
        let value: String
        /// Drawn brighter: a record, say.
        var isEmphasized = false
        var id: String { label }
    }

    /// What happened, like "Shoe finished" or "Knocked out".
    let caption: String
    /// The result itself: "1,840" or "2nd".
    let headline: String
    /// The line under it: "+840" or "of 5".
    let subline: String
    var sublineIsBright = false
    let rows: [Row]

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var shown = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(caption)
                .font(Typeface.caption())
                .foregroundStyle(Ink.secondary)
                .appear(shown, step: 0, reduceMotion: reduceMotion)
            Text(headline)
                .font(Typeface.result())
                .foregroundStyle(Ink.primary)
                .lineLimit(1)
                .minimumScaleFactor(0.5)
                .padding(.top, Space.unit)
                .appear(shown, step: 1, reduceMotion: reduceMotion)
            Text(subline)
                .font(Typeface.title())
                .foregroundStyle(sublineIsBright ? Ink.primary : Ink.secondary)
                .appear(shown, step: 2, reduceMotion: reduceMotion)

            VStack(spacing: 0) {
                if !rows.isEmpty {
                ForEach(Array(rows.enumerated()), id: \.element.id) { index, row in
                    Hairline()
                    HStack(alignment: .firstTextBaseline) {
                        Text(row.label)
                            .font(Typeface.caption())
                            .foregroundStyle(Ink.secondary)
                        Spacer()
                        Text(row.value)
                            .font(Typeface.number(15, medium: row.isEmphasized))
                            .foregroundStyle(row.isEmphasized ? Ink.primary : Ink.secondary)
                    }
                    .padding(.vertical, Space.unit + 4)
                    .accessibilityElement(children: .combine)
                    .appear(shown, step: 3 + index, reduceMotion: reduceMotion)
                }
                Hairline()
                }
            }
            .padding(.top, Space.section)
        }
        .accessibilityElement(children: .contain)
        .onAppear {
            withAnimation(reduceMotion ? .easeOut(duration: 0.2) : Motion.interface) { shown = true }
        }
    }
}

extension AnyTransition {
    /// Between a card table and its result: the old screen fades out
    /// first, then the new one fades in, so the two never overlap.
    static var handOff: AnyTransition {
        .asymmetric(insertion: .opacity.animation(.easeOut(duration: 0.3).delay(0.18)),
                    removal: .opacity.animation(.easeOut(duration: 0.15)))
    }
}

private extension View {
    /// Fades in and rises a few points, each step a little after the last.
    func appear(_ shown: Bool, step: Int, reduceMotion: Bool) -> some View {
        opacity(shown ? 1 : 0)
            .offset(y: shown || reduceMotion ? 0 : 10)
            .animation((reduceMotion ? Animation.easeOut(duration: 0.2) : Motion.card)
                .delay(reduceMotion ? 0 : Double(step) * 0.06), value: shown)
    }
}
