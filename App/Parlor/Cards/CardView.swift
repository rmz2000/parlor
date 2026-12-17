import ParlorCore
import SwiftUI

/// Card sizes.
struct CardMetrics {
    let width: CGFloat
    var height: CGFloat { width * 1.4 }
    /// The space between cards in a hand when there's room to lay them out.
    static let gap: CGFloat = 6

    /// How far each card in a hand sits to the right of the one before:
    /// side by side if they fit in `available`, otherwise overlapped just
    /// enough to fit, but never so far that a rank is covered.
    func step(for count: Int, in available: CGFloat) -> CGFloat {
        let apart = width + Self.gap
        guard count > 1 else { return apart }
        return min(apart, max(width * 0.4, (available - width) / CGFloat(count - 1)))
    }

    func handWidth(for count: Int, in available: CGFloat) -> CGFloat {
        width + step(for: count, in: available) * CGFloat(max(count - 1, 0))
    }

    static let regular = CardMetrics(width: 64)
    static let compact = CardMetrics(width: 46)
}

/// A card's face as DESIGN.md describes it: white, black ink, the rank in
/// the corner, one large suit in the middle. Jacks, queens and kings are
/// just their letter. Spades and clubs are solid, hearts and diamonds
/// outlined, so no red is needed.
struct CardFace: View {
    let card: Card
    let metrics: CardMetrics
    /// Off for cards covered by the next card in a hand, so no sliver of
    /// the centre symbol peeks out between them.
    var showsCentre = true

    /// Forces the text form of the suit symbols, never emoji.
    private var glyph: String { card.suit.glyph + "\u{FE0E}" }

    var body: some View {
        RoundedRectangle(cornerRadius: 6, style: .continuous)
            .fill(Color.white)
            .overlay(alignment: .topLeading) {
                VStack(alignment: .leading, spacing: -metrics.width * 0.02) {
                    Text(card.rank.label)
                        .font(.custom("Geist-Medium", fixedSize: metrics.width * 0.24))
                    Text(glyph)
                        .font(.system(size: metrics.width * 0.17))
                }
                .padding(.leading, metrics.width * 0.08)
                .padding(.top, metrics.width * 0.05)
            }
            .overlay {
                if !showsCentre {
                    EmptyView()
                } else if card.rank.isFace {
                    Text(card.rank.label)
                        .font(.custom("Geist-Regular", fixedSize: metrics.width * 0.56))
                        .offset(x: metrics.width * 0.06, y: metrics.width * 0.08)
                } else {
                    Text(glyph)
                        .font(.system(size: metrics.width * 0.46))
                        .offset(x: metrics.width * 0.06, y: metrics.width * 0.08)
                }
            }
            .foregroundStyle(.black)
            .frame(width: metrics.width, height: metrics.height)
    }
}

/// The back: black, a hairline border and one dot in the middle.
struct CardBack: View {
    let metrics: CardMetrics

    var body: some View {
        RoundedRectangle(cornerRadius: 6, style: .continuous)
            .fill(Ink.ground)
            .overlay {
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .strokeBorder(Ink.tertiary, lineWidth: 1)
            }
            .overlay {
                Circle().fill(Ink.primary).frame(width: 5, height: 5)
            }
            .frame(width: metrics.width, height: metrics.height)
    }
}

/// A card that turns over in 3D. `angle` is 0 face up and 180 face down;
/// animating it shows the face for the first half of the turn and the back
/// for the second.
struct FlippingCard: View, Animatable {
    let card: Card
    var angle: Double
    let metrics: CardMetrics
    var showsCentre = true

    var animatableData: Double {
        get { angle }
        set { angle = newValue }
    }

    var body: some View {
        ZStack {
            if angle < 90 {
                CardFace(card: card, metrics: metrics, showsCentre: showsCentre)
            } else {
                CardBack(metrics: metrics)
                    .rotation3DEffect(.degrees(180), axis: (x: 0, y: 1, z: 0))
            }
        }
        .rotation3DEffect(.degrees(angle), axis: (x: 0, y: 1, z: 0), perspective: 0.4)
        .accessibilityElement()
        .accessibilityLabel(angle < 90 ? card.accessibilityName : "Face-down card")
    }
}

extension View {
    /// A thin band of the background around a card, so a card lying on
    /// another one keeps its own edge instead of merging into it.
    func cardEdge() -> some View {
        background {
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(Ink.ground)
                .padding(-2)
        }
    }
}

/// A hand: cards side by side, closing up only when they have to. New
/// cards slide in from the top right, where the shoe would be.
struct HandOfCards: View {
    let cards: [Card]
    /// A card shown face down, like the dealer's hole card.
    var faceDownID: Int?
    let metrics: CardMetrics
    /// The width the hand has to fit in.
    var available: CGFloat = .infinity

    var body: some View {
        let step = metrics.step(for: cards.count, in: available)
        let apart = step >= metrics.width
        ZStack(alignment: .topLeading) {
            ForEach(Array(cards.enumerated()), id: \.element.id) { index, card in
                FlippingCard(card: card, angle: card.id == faceDownID ? 180 : 0, metrics: metrics,
                             showsCentre: apart || index == cards.count - 1)
                    .cardEdge()
                    .offset(x: CGFloat(index) * step)
                    .transition(.asymmetric(
                        insertion: .offset(x: 180, y: -260).combined(with: .opacity),
                        removal: .opacity
                    ))
            }
        }
        .frame(width: metrics.handWidth(for: cards.count, in: available),
               height: metrics.height, alignment: .topLeading)
        .animation(Motion.card, value: cards.count)
    }
}
