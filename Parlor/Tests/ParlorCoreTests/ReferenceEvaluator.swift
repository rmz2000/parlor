@testable import ParlorCore

/// The original, straightforward evaluator, kept as a reference to check
/// the optimised `PokerEvaluator` against. Slow but easy to read.
enum ReferenceEvaluator {

    /// The value of the best five-card hand within `cards` (5 to 7 cards).
    static func evaluate(_ cards: [Card]) -> PokerHandValue {
        precondition((5...7).contains(cards.count), "Poker hands have 5 to 7 cards")

        var counts = [Int](repeating: 0, count: 15)
        var suitMasks = [Int](repeating: 0, count: 4)
        var allRanks = 0
        for card in cards {
            let rank = card.rank.rawValue
            counts[rank] += 1
            suitMasks[card.suit.rawValue] |= 1 << rank
            allRanks |= 1 << rank
        }

        // With seven cards or fewer, a flush can't coexist with four of a
        // kind or a full house, so checking it first is safe.
        for mask in suitMasks where mask.nonzeroBitCount >= 5 {
            if let high = straightHigh(mask) {
                return PokerHandValue(.straightFlush, [high])
            }
            return PokerHandValue(.flush, topRanks(mask, count: 5))
        }

        var quads: [Int] = [], trips: [Int] = [], pairs: [Int] = []
        for rank in stride(from: 14, through: 2, by: -1) {
            switch counts[rank] {
            case 4: quads.append(rank)
            case 3: trips.append(rank)
            case 2: pairs.append(rank)
            default: break
            }
        }

        if let quad = quads.first {
            return PokerHandValue(.fourOfAKind, [quad] + topRanks(allRanks & ~(1 << quad), count: 1))
        }
        if let three = trips.first {
            // A second set of trips counts as the pair.
            let pair = [trips.dropFirst().first, pairs.first].compactMap { $0 }.max()
            if let pair {
                return PokerHandValue(.fullHouse, [three, pair])
            }
        }
        if let high = straightHigh(allRanks) {
            return PokerHandValue(.straight, [high])
        }
        if let three = trips.first {
            return PokerHandValue(.threeOfAKind, [three] + topRanks(allRanks & ~(1 << three), count: 2))
        }
        if pairs.count >= 2 {
            let high = pairs[0], low = pairs[1]
            let kicker = topRanks(allRanks & ~(1 << high) & ~(1 << low), count: 1)
            return PokerHandValue(.twoPair, [high, low] + kicker)
        }
        if let pair = pairs.first {
            return PokerHandValue(.pair, [pair] + topRanks(allRanks & ~(1 << pair), count: 3))
        }
        return PokerHandValue(.highCard, topRanks(allRanks, count: 5))
    }

    // MARK: Helpers

    /// The top card of the highest straight in a rank mask, counting
    /// A-2-3-4-5 (the "wheel") as 5-high.
    private static func straightHigh(_ mask: Int) -> Int? {
        var mask = mask
        if mask & (1 << 14) != 0 {
            mask |= 1 << 1  // The ace also plays low.
        }
        for high in stride(from: 14, through: 5, by: -1) {
            let window = 0b11111 << (high - 4)
            if mask & window == window {
                return high
            }
        }
        return nil
    }

    private static func topRanks(_ mask: Int, count: Int) -> [Int] {
        var result: [Int] = []
        for rank in stride(from: 14, through: 2, by: -1) where mask & (1 << rank) != 0 {
            result.append(rank)
            if result.count == count { break }
        }
        return result
    }
}
