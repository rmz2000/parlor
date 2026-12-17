import Foundation
import Testing
@testable import ParlorCore

private func hand(_ codes: String) -> [Card] {
    codes.split(separator: " ").enumerated().map { Card(String($1), id: $0)! }
}

private func value(_ codes: String) -> PokerHandValue {
    PokerEvaluator.evaluate(hand(codes))
}

@Suite("Poker: hand ranking")
struct PokerHandTests {

    @Test("Every category is recognised", arguments: [
        ("As Ks Qs Js 10s", PokerHandCategory.straightFlush),
        ("As 2s 3s 4s 5s", .straightFlush),
        ("9s 9h 9d 9c 2s", .fourOfAKind),
        ("Ks Kh Kd 2c 2s", .fullHouse),
        ("As 9s 7s 4s 2s", .flush),
        ("9s 8h 7d 6c 5s", .straight),
        ("As 2h 3d 4c 5s", .straight),
        ("7s 7h 7d Kc 2s", .threeOfAKind),
        ("Ks Kh 7d 7c 2s", .twoPair),
        ("Qs Qh 9d 7c 2s", .pair),
        ("As Jh 9d 7c 2s", .highCard),
    ])
    func categories(codes: String, category: PokerHandCategory) {
        #expect(value(codes).category == category)
    }

    @Test("Names, including the royal flush")
    func names() {
        #expect(value("As Ks Qs Js 10s").name == "Royal flush")
        #expect(value("Ks Qs Js 10s 9s").name == "Straight flush")
        #expect(value("Ks Kh Kd 2c 2s").name == "Full house")
    }

    @Test("Higher hands beat lower ones, kickers included", arguments: [
        ("6s 5h 4d 3c 2s", "As 2h 3d 4c 5s"),       // 6-high straight beats the wheel.
        ("As Ks Qs Js 10s", "Ks Qs Js 10s 9s"),     // Royal beats king-high straight flush.
        ("As Kd 9s 4h 2c", "As Qd Js 10h 8c"),      // King kicker beats queen.
        ("Ks Kh 8d 8c 2s", "Ks Kh 7d 7c As"),       // Second pair decides before kicker.
        ("As Ah Kd 7c 2s", "As Ah Qd Jc 10s"),      // Pair of aces, king kicker.
        ("2s 2h 2d 3c 3s", "As Ah Ad Kc Qs"),       // Any full house beats trips.
        ("As 9s 7s 4s 3s", "As 9s 7s 4s 2s"),       // Flush decided by the last card.
        ("8s 8h 8d 8c 3s", "8s 8h 8d 8c 2s"),       // Quads kicker.
    ])
    func ordering(stronger: String, weaker: String) {
        #expect(value(stronger) > value(weaker))
    }

    @Test("Identical strength ties, whatever the suits")
    func ties() {
        #expect(value("As Kd 9s 4h 2c") == value("Ad Kc 9h 4s 2d"))
    }

    @Test("Seven cards: the best five count", arguments: [
        ("Ks Kh Kd 7s 7h 7d 2c", PokerHandCategory.fullHouse, [13, 7]),  // Two sets of trips.
        ("Ks Kh 7s 7h 5d 5c Ac", .twoPair, [13, 7, 14]),                  // Three pairs.
        ("9s 8s 7s 6h 5s 2s Kd", .flush, [9, 8, 7, 5, 2]),               // Flush over straight.
        ("4s 5s 6s 7s 8s 9h 2c", .straightFlush, [8]),                    // Not the 9-high straight.
        ("As 2d 3c 4h 5s Kd Qd", .straight, [5]),                         // Wheel with extra cards.
        ("9s 9h 9d 9c Ks Kh 2c", .fourOfAKind, [9, 13]),
    ])
    func sevenCards(codes: String, category: PokerHandCategory, ranks: [Int]) {
        let result = value(codes)
        #expect(result.category == category)
        #expect(result.ranks == ranks)
    }

    @Test("Best five picks the cards that make the hand")
    func bestFive() {
        let cards = hand("Ks Kh Kd 7s 7h 7d 2c")
        let best = PokerEvaluator.bestFive(cards)
        #expect(best.cards.count == 5)
        #expect(best.value == PokerEvaluator.evaluate(cards))
        #expect(best.cards.filter { $0.rank == .king }.count == 3)
        #expect(best.cards.filter { $0.rank == .seven }.count == 2)
    }

    @Test("The fast evaluator scores every hand exactly as the reference does", arguments: [5, 6, 7])
    func matchesReference(size: Int) {
        var generator = SeededGenerator(seed: UInt64(size))
        var deck = Card.standardDeck()
        var mismatches = 0
        for _ in 0..<100_000 {
            for i in 0..<size {
                deck.swapAt(i, i + generator.nextInt(upperBound: deck.count - i))
            }
            let hand = Array(deck.prefix(size))
            if PokerEvaluator.evaluate(hand) != ReferenceEvaluator.evaluate(hand) {
                mismatches += 1
                if mismatches <= 3 {
                    Issue.record("Mismatch for \(hand): \(PokerEvaluator.evaluate(hand).score) vs \(ReferenceEvaluator.evaluate(hand).score)")
                }
            }
        }
        #expect(mismatches == 0)
    }

    @Test("All 2,598,960 five-card hands fall into the known category counts")
    func exhaustiveDistribution() {
        let deck = Card.standardDeck()
        var counts = [PokerHandCategory: Int]()
        var five = [Card](repeating: deck[0], count: 5)
        for a in 0..<48 {
            five[0] = deck[a]
            for b in (a + 1)..<49 {
                five[1] = deck[b]
                for c in (b + 1)..<50 {
                    five[2] = deck[c]
                    for d in (c + 1)..<51 {
                        five[3] = deck[d]
                        for e in (d + 1)..<52 {
                            five[4] = deck[e]
                            counts[PokerEvaluator.evaluate(five).category, default: 0] += 1
                        }
                    }
                }
            }
        }
        #expect(counts == [
            .straightFlush: 40,
            .fourOfAKind: 624,
            .fullHouse: 3_744,
            .flush: 5_108,
            .straight: 10_200,
            .threeOfAKind: 54_912,
            .twoPair: 123_552,
            .pair: 1_098_240,
            .highCard: 1_302_540,
        ])
    }
}

@Suite("Poker: side pots")
struct PokerPotTests {

    @Test("Equal bets make one pot")
    func onePot() {
        let pots = PokerPots.make(contributions: [0: 100, 1: 100, 2: 100], folded: [])
        #expect(pots == [PokerPot(amount: 300, eligibleSeats: [0, 1, 2])])
    }

    @Test("A short all-in creates a side pot the all-in player can't win")
    func shortAllIn() {
        let pots = PokerPots.make(contributions: [0: 50, 1: 100, 2: 100], folded: [])
        #expect(pots == [
            PokerPot(amount: 150, eligibleSeats: [0, 1, 2]),
            PokerPot(amount: 100, eligibleSeats: [1, 2]),
        ])
    }

    @Test("Folded chips stay in the pot but folded players can't win")
    func foldedChips() {
        let pots = PokerPots.make(contributions: [0: 100, 1: 30, 2: 100], folded: [1])
        #expect(pots == [PokerPot(amount: 230, eligibleSeats: [0, 2])])
    }

    @Test("Three all-in levels make three pots")
    func threeLevels() {
        let pots = PokerPots.make(contributions: [0: 20, 1: 60, 2: 100, 3: 100], folded: [])
        #expect(pots == [
            PokerPot(amount: 80, eligibleSeats: [0, 1, 2, 3]),
            PokerPot(amount: 120, eligibleSeats: [1, 2, 3]),
            PokerPot(amount: 80, eligibleSeats: [2, 3]),
        ])
    }

    @Test("An uncalled bet comes back as a pot for one")
    func uncalled() {
        let pots = PokerPots.make(contributions: [0: 200, 1: 100], folded: [])
        #expect(pots == [
            PokerPot(amount: 200, eligibleSeats: [0, 1]),
            PokerPot(amount: 100, eligibleSeats: [0]),
        ])
    }

    @Test("Pots always add up to everything that was bet")
    func conservation() {
        var generator = SeededGenerator(seed: 8)
        for _ in 0..<500 {
            var contributions: [Int: Int] = [:]
            var folded = Set<Int>()
            for seat in 0..<6 {
                contributions[seat] = generator.nextInt(upperBound: 20) * 10
                if generator.nextInt(upperBound: 3) == 0 { folded.insert(seat) }
            }
            // At least one live player with chips in.
            folded.remove(0)
            contributions[0] = max(contributions[0]!, 10)
            let pots = PokerPots.make(contributions: contributions, folded: folded)
            #expect(pots.reduce(0) { $0 + $1.amount } == contributions.values.reduce(0, +))
            #expect(pots.allSatisfy { $0.eligibleSeats.allSatisfy { !folded.contains($0) } })
        }
    }
}
