/// One or more shuffled decks that cards are dealt from.
///
/// Shuffling uses `SeededGenerator`, and the generator's state is saved with
/// the shoe, so a resumed game deals exactly the cards it would have dealt.
/// Games choose the size: Blackjack uses a multi-deck shoe with a cut card,
/// Poker and Solitaire use one deck shuffled every hand.
public struct Shoe: Codable, Sendable {
    public let deckCount: Int
    /// The "cut card": once this few cards remain, `needsShuffle` is true.
    /// Games check it between rounds, never mid-hand.
    public let reshuffleAt: Int

    /// Cards still in the shoe. The next card dealt is the last element.
    private var cards: [Card]
    private var generator: SeededGenerator
    /// How many times the shoe has been shuffled, starting at 1.
    public private(set) var shuffleCount = 0

    public init(
        decks: Int = 1,
        seed: UInt64 = .random(in: .min ... .max),
        reshuffleAt: Int = 0
    ) {
        precondition(decks >= 1, "A shoe needs at least one deck")
        precondition((0..<decks * 52).contains(reshuffleAt), "The cut card must be inside the shoe")
        deckCount = decks
        self.reshuffleAt = reshuffleAt
        generator = SeededGenerator(seed: seed)
        cards = []
        shuffle()
    }

    /// A shoe that deals `cards` in the given order, first element first.
    /// For tests: lets a test set up an exact hand. Once these run out, the
    /// shoe refills with full shuffled decks as normal.
    init(arranged order: [Card], decks: Int = 1, seed: UInt64 = 0) {
        self.init(decks: decks, seed: seed)
        cards = order.reversed()
    }

    // MARK: Reading

    /// Cards left to deal.
    public var count: Int { cards.count }
    /// Cards in a full shoe.
    public var capacity: Int { deckCount * 52 }
    /// True once the cut card is reached. Shuffle before the next round.
    public var needsShuffle: Bool { cards.count <= reshuffleAt }

    // MARK: Dealing

    /// Puts every card back and shuffles. Only call this when no cards are
    /// out on the table, or those cards would exist twice.
    public mutating func shuffle() {
        var fresh: [Card] = []
        fresh.reserveCapacity(capacity)
        for deck in 0..<deckCount {
            fresh += Card.standardDeck(firstID: deck * 52)
        }
        generator.shuffle(&fresh)
        cards = fresh
        shuffleCount += 1
    }

    /// Deals the next card. An empty shoe shuffles itself first, so this
    /// never fails, but games should shuffle between rounds instead of
    /// relying on that.
    public mutating func draw() -> Card {
        if cards.isEmpty {
            shuffle()
        }
        return cards.removeLast()
    }

    /// Deals `count` cards in order.
    public mutating func draw(_ count: Int) -> [Card] {
        (0..<count).map { _ in draw() }
    }
}
