import Foundation

/// The four suits. Following DESIGN.md, spades and clubs are drawn solid
/// and hearts and diamonds outlined, so they stay distinct in black and white.
public enum Suit: Int, CaseIterable, Codable, Sendable, Comparable {
    case clubs
    case diamonds
    case hearts
    case spades

    /// The glyph to draw: solid ♠ ♣, outlined ♡ ♢.
    public var glyph: String {
        switch self {
        case .clubs: "♣"
        case .diamonds: "♢"
        case .hearts: "♡"
        case .spades: "♠"
        }
    }

    /// True for hearts and diamonds, which are drawn as outlines.
    public var isOutlined: Bool { self == .hearts || self == .diamonds }

    /// Spoken name for VoiceOver.
    public var name: String {
        switch self {
        case .clubs: "clubs"
        case .diamonds: "diamonds"
        case .hearts: "hearts"
        case .spades: "spades"
        }
    }

    /// One-letter code used in `Card(_:)`, like the "h" in "Qh".
    public var letter: Character {
        switch self {
        case .clubs: "c"
        case .diamonds: "d"
        case .hearts: "h"
        case .spades: "s"
        }
    }

    public static func < (lhs: Suit, rhs: Suit) -> Bool { lhs.rawValue < rhs.rawValue }
}

/// Card ranks, with the ace high (14). Games that treat the ace as low or
/// as 1-or-11 (Blackjack, a 5-high straight in Poker) handle that themselves.
public enum Rank: Int, CaseIterable, Codable, Sendable, Comparable {
    case two = 2, three, four, five, six, seven, eight, nine, ten
    case jack, queen, king, ace

    /// What's printed on the card: "A", "K", "Q", "J", "10" … "2".
    public var label: String {
        switch self {
        case .ace: "A"
        case .king: "K"
        case .queen: "Q"
        case .jack: "J"
        default: String(rawValue)
        }
    }

    /// Jack, queen and king. In Parlor these are drawn as large letters,
    /// with no illustrations.
    public var isFace: Bool { self == .jack || self == .queen || self == .king }

    /// Spoken name for VoiceOver.
    public var name: String {
        switch self {
        case .ace: "ace"
        case .king: "king"
        case .queen: "queen"
        case .jack: "jack"
        default: String(rawValue)
        }
    }

    public static func < (lhs: Rank, rhs: Rank) -> Bool { lhs.rawValue < rhs.rawValue }
}

/// One physical card.
///
/// `id` tells apart identical cards in a multi-deck shoe, so SwiftUI can
/// animate each card individually (dealing, flipping, sliding to a pile).
/// Use `face` to compare cards by rank and suit only.
public struct Card: Hashable, Codable, Sendable, Identifiable, CustomStringConvertible {
    public let rank: Rank
    public let suit: Suit
    public let id: Int

    public init(_ rank: Rank, _ suit: Suit, id: Int = 0) {
        self.rank = rank
        self.suit = suit
        self.id = id
    }

    /// A card from a short code: rank ("A", "K", "Q", "J", "T" or "10",
    /// "9" … "2") then suit ("s", "h", "d", "c"), case-insensitive.
    /// Handy in tests: `Card("Qh")`, `Card("10s")`.
    public init?(_ code: String, id: Int = 0) {
        let text = code.trimmingCharacters(in: .whitespaces).lowercased()
        guard let suitLetter = text.last,
              let suit = Suit.allCases.first(where: { $0.letter == suitLetter })
        else { return nil }

        let rankText = text.dropLast()
        let rank: Rank?
        switch rankText {
        case "a": rank = .ace
        case "k": rank = .king
        case "q": rank = .queen
        case "j": rank = .jack
        case "t", "10": rank = .ten
        // Only 2–10 are written as numbers; 11–14 are J, Q, K, A.
        default: rank = Int(rankText).flatMap { (2...10).contains($0) ? Rank(rawValue: $0) : nil }
        }
        guard let rank else { return nil }
        self.init(rank, suit, id: id)
    }

    /// Rank and suit without the identity, for game rules.
    public var face: Face { Face(rank: rank, suit: suit) }

    /// "Queen of hearts", for VoiceOver.
    public var accessibilityName: String {
        let rankName = rank.name
        return rankName.prefix(1).uppercased() + rankName.dropFirst() + " of " + suit.name
    }

    /// Short code like "Qh" or "10s".
    public var description: String { rank.label + String(suit.letter) }

    /// A card's rank and suit, compared without its `id`.
    public struct Face: Hashable, Codable, Sendable {
        public let rank: Rank
        public let suit: Suit
    }
}

extension Card {
    /// The 52 cards of one standard deck, in order: clubs, diamonds, hearts,
    /// spades, each from 2 to ace. `firstID` numbers them from there.
    public static func standardDeck(firstID: Int = 0) -> [Card] {
        var cards: [Card] = []
        cards.reserveCapacity(52)
        for suit in Suit.allCases {
            for rank in Rank.allCases {
                cards.append(Card(rank, suit, id: firstID + cards.count))
            }
        }
        return cards
    }
}
