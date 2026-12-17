/// The nine kinds of poker hand, weakest first.
public enum PokerHandCategory: Int, Codable, Sendable, CaseIterable, Comparable {
    case highCard
    case pair
    case twoPair
    case threeOfAKind
    case straight
    case flush
    case fullHouse
    case fourOfAKind
    case straightFlush

    public var name: String {
        switch self {
        case .highCard: "High card"
        case .pair: "Pair"
        case .twoPair: "Two pair"
        case .threeOfAKind: "Three of a kind"
        case .straight: "Straight"
        case .flush: "Flush"
        case .fullHouse: "Full house"
        case .fourOfAKind: "Four of a kind"
        case .straightFlush: "Straight flush"
        }
    }

    public static func < (lhs: Self, rhs: Self) -> Bool { lhs.rawValue < rhs.rawValue }
}

/// The strength of a poker hand as one comparable number.
///
/// Layout: the category in bits 20 and up, then up to five ranks (2–14) of
/// four bits each, most important first. Comparing scores compares hands,
/// kickers included.
public struct PokerHandValue: Codable, Sendable, Hashable, Comparable {
    public let score: UInt32

    init(_ category: PokerHandCategory, _ ranks: [Int]) {
        var score = UInt32(category.rawValue) << 20
        for (position, rank) in ranks.prefix(5).enumerated() {
            score |= UInt32(rank) << UInt32(16 - position * 4)
        }
        self.score = score
    }

    init(score: UInt32) {
        self.score = score
    }

    public var category: PokerHandCategory {
        PokerHandCategory(rawValue: Int(score >> 20))!
    }

    /// The deciding ranks in order, like [13, 13, 13, 7, 7] read as [13, 7].
    var ranks: [Int] {
        (0..<5).map { Int((score >> UInt32(16 - $0 * 4)) & 0xF) }.filter { $0 != 0 }
    }

    /// "Royal flush", "Full house", "Pair". Shown after a showdown.
    public var name: String {
        if category == .straightFlush && ranks.first == Rank.ace.rawValue {
            return "Royal flush"
        }
        return category.name
    }

    public static func < (lhs: Self, rhs: Self) -> Bool { lhs.score < rhs.score }
}

/// Ranks poker hands of five to seven cards.
///
/// Built for speed, since computer opponents rank thousands of hands per
/// decision: cards go into a `HandAccumulator` (a few integers, no arrays),
/// and the ranking works on bit masks.
public enum PokerEvaluator {

    /// The value of the best five-card hand within `cards` (5 to 7 cards).
    public static func evaluate(_ cards: [Card]) -> PokerHandValue {
        precondition((5...7).contains(cards.count), "Poker hands have 5 to 7 cards")
        var hand = HandAccumulator()
        for card in cards {
            hand.add(card)
        }
        return hand.value
    }

    /// The best five cards and their value, for lighting up the winning
    /// hand at a showdown.
    public static func bestFive(_ cards: [Card]) -> (value: PokerHandValue, cards: [Card]) {
        precondition((5...7).contains(cards.count), "Poker hands have 5 to 7 cards")
        var best: (value: PokerHandValue, cards: [Card])?
        for combo in combinations(of: cards, choose: 5) {
            let value = evaluate(combo)
            if best == nil || value > best!.value {
                best = (value, combo)
            }
        }
        return best!
    }

    // MARK: Helpers

    private static func combinations(of cards: [Card], choose k: Int) -> [[Card]] {
        guard k > 0 else { return [[]] }
        guard cards.count >= k else { return [] }
        if cards.count == k { return [cards] }
        let first = cards[0]
        let rest = Array(cards.dropFirst())
        return combinations(of: rest, choose: k - 1).map { [first] + $0 }
            + combinations(of: rest, choose: k)
    }
}

/// The cards of a hand, packed into integers so adding cards and ranking
/// them never allocates memory.
///
/// It's a small value type: build one for the known cards, then copy it
/// and add the rest, which is how opponents test thousands of possible
/// boards cheaply.
struct HandAccumulator: Sendable {
    /// Four bits per rank: how many cards of each rank (2–14).
    private var rankCounts: UInt64 = 0
    /// Sixteen bits per suit: bit `r` set if that suit has rank `r`.
    private var suitRanks: UInt64 = 0
    private(set) var count = 0

    mutating func add(_ card: Card) {
        let rank = card.rank.rawValue
        rankCounts += 1 << UInt64(rank * 4)
        suitRanks |= 1 << UInt64(card.suit.rawValue * 16 + rank)
        count += 1
    }

    /// The best five-card hand among the cards added (5 to 7 of them).
    var value: PokerHandValue {
        var allRanks = 0
        for suit in 0..<4 {
            let mask = Int((suitRanks >> UInt64(suit * 16)) & 0xFFFF)
            allRanks |= mask
            // With seven cards or fewer, a flush can't coexist with four of
            // a kind or a full house, so checking it first is safe.
            if mask.nonzeroBitCount >= 5 {
                if let high = Self.straightHigh(mask) {
                    return Self.pack(.straightFlush, high)
                }
                return Self.packTop(.flush, from: mask, count: 5)
            }
        }

        var quads = 0, trips = 0, pairs = 0
        for rank in 2...14 {
            switch (rankCounts >> UInt64(rank * 4)) & 0xF {
            case 4: quads |= 1 << rank
            case 3: trips |= 1 << rank
            case 2: pairs |= 1 << rank
            default: break
            }
        }

        if quads != 0 {
            let quad = Self.highest(quads)
            return Self.packTop(.fourOfAKind, lead: quad, from: allRanks & ~(1 << quad), count: 1)
        }
        if trips != 0 {
            let three = Self.highest(trips)
            // A second set of trips counts as the pair.
            let pairCandidates = (trips & ~(1 << three)) | pairs
            if pairCandidates != 0 {
                return Self.pack(.fullHouse, three, Self.highest(pairCandidates))
            }
        }
        if let high = Self.straightHigh(allRanks) {
            return Self.pack(.straight, high)
        }
        if trips != 0 {
            let three = Self.highest(trips)
            return Self.packTop(.threeOfAKind, lead: three, from: allRanks & ~(1 << three), count: 2)
        }
        if pairs.nonzeroBitCount >= 2 {
            let high = Self.highest(pairs)
            let low = Self.highest(pairs & ~(1 << high))
            return Self.packTop(.twoPair, lead: high, secondLead: low,
                                from: allRanks & ~(1 << high) & ~(1 << low), count: 1)
        }
        if pairs != 0 {
            let pair = Self.highest(pairs)
            return Self.packTop(.pair, lead: pair, from: allRanks & ~(1 << pair), count: 3)
        }
        return Self.packTop(.highCard, from: allRanks, count: 5)
    }

    // MARK: Bit helpers

    private static func highest(_ mask: Int) -> Int {
        Int.bitWidth - 1 - mask.leadingZeroBitCount
    }

    /// The top card of the highest straight in a rank mask, counting
    /// A-2-3-4-5 (the "wheel") as 5-high.
    private static func straightHigh(_ mask: Int) -> Int? {
        var mask = mask
        if mask & (1 << 14) != 0 {
            mask |= 1 << 1  // The ace also plays low.
        }
        // Bits where five ranks in a row are all set, marked at the low end.
        let runs = mask & (mask >> 1) & (mask >> 2) & (mask >> 3) & (mask >> 4)
        return runs == 0 ? nil : highest(runs) + 4
    }

    /// Category plus one or two ranks, laid out as `PokerHandValue` expects.
    /// An unused rank is 0, as in the original layout.
    private static func pack(_ category: PokerHandCategory, _ first: Int, _ second: Int = 0) -> PokerHandValue {
        PokerHandValue(score: UInt32(category.rawValue) << 20 | UInt32(first) << 16 | UInt32(second) << 12)
    }

    /// Category, up to two leading ranks, then the top `count` ranks of `mask`.
    /// Plain arguments rather than arrays, so nothing is allocated.
    private static func packTop(
        _ category: PokerHandCategory, lead: Int = 0, secondLead: Int = 0, from mask: Int, count: Int
    ) -> PokerHandValue {
        var score = UInt32(category.rawValue) << 20
        var shift: UInt32 = 16
        if lead != 0 {
            score |= UInt32(lead) << shift
            shift &-= 4
        }
        if secondLead != 0 {
            score |= UInt32(secondLead) << shift
            shift &-= 4
        }
        var remaining = mask
        for _ in 0..<count where remaining != 0 {
            let rank = highest(remaining)
            score |= UInt32(rank) << shift
            shift &-= 4
            remaining &= ~(1 << rank)
        }
        return PokerHandValue(score: score)
    }
}
