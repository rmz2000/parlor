import Foundation
import Testing
@testable import ParlorCore

/// A table whose shoe deals these cards in order. The opening deal goes
/// player, dealer up card, player, dealer hole card.
private func table(_ codes: String..., rules: BlackjackGame.Rules = .standard) -> BlackjackGame {
    let cards = codes.enumerated().map { Card($1, id: 10_000 + $0)! }
    return BlackjackGame(rules: rules, shoe: Shoe(arranged: cards))
}

private func cards(_ codes: String...) -> [Card] { codes.map { Card($0)! } }

private let t0 = Date(timeIntervalSince1970: 1_000)

@Suite("Blackjack: totals")
struct BlackjackTotalTests {

    @Test("Hard, soft and bust totals", arguments: [
        (["As", "6h"], 17, true),
        (["As", "6h", "10c"], 17, false),
        (["As", "Ah"], 12, true),
        (["As", "Ah", "9c"], 21, true),
        (["Ks", "Qh", "5c"], 25, false),
        (["Ks", "Ah"], 21, true),
        (["5s", "As", "Ah", "Ad"], 18, true),
    ])
    func totals(codes: [String], value: Int, soft: Bool) {
        let total = BlackjackTotal(codes.map { Card($0)! })
        #expect(total.value == value)
        #expect(total.isSoft == soft)
        #expect(total.isBust == (value > 21))
    }
}

@Suite("Blackjack: naturals")
struct BlackjackNaturalTests {

    @Test("Player blackjack pays 3 to 2 and ends the round")
    func playerBlackjack() throws {
        var game = table("As", "9d", "Kh", "7c")
        let events = try game.deal(bet: 100)
        #expect(game.phase == .settled)
        #expect(game.hands[0].result == .blackjack)
        #expect(game.chips == 1_150)
        #expect(events.last == .settled(handID: game.hands[0].id, result: .blackjack, payout: 250))
        #expect(game.dealerCards.count == 2)  // The dealer doesn't draw.
    }

    @Test("Both blackjack is a push")
    func bothBlackjack() throws {
        var game = table("As", "Ah", "Kh", "Kd")
        try game.deal(bet: 100)
        #expect(game.hands[0].result == .push)
        #expect(game.chips == 1_000)
    }

    @Test("Dealer blackjack wins at once, before the player acts")
    func dealerBlackjack() throws {
        var game = table("10s", "Ad", "Qh", "Kc")
        try game.deal(bet: 100)
        #expect(game.phase == .settled)
        #expect(game.isHoleCardRevealed)
        #expect(game.hands[0].result == .lose)
        #expect(game.chips == 900)
    }

    @Test("The hole card stays hidden while the player decides")
    func holeCardHidden() throws {
        var game = table("10s", "6d", "7h", "Kc")
        let events = try game.deal(bet: 10)
        #expect(game.phase == .playerTurn)
        #expect(!game.isHoleCardRevealed)
        #expect(game.visibleDealerTotal.value == 6)
        #expect(events.last == .dealt(game.dealerCards[1], to: .dealer, faceUp: false))
    }
}

@Suite("Blackjack: dealer play")
struct BlackjackDealerTests {

    @Test("Dealer stands on soft 17")
    func standsSoft17() throws {
        var game = table("10s", "Ad", "8h", "6c")
        try game.deal(bet: 100)
        try game.stand()
        #expect(game.dealerCards.count == 2)
        #expect(game.hands[0].result == .win)
        #expect(game.chips == 1_100)
    }

    @Test("With the hit-soft-17 option, the dealer draws")
    func hitsSoft17WhenSet() throws {
        var rules = BlackjackGame.Rules.standard
        rules.dealerHitsSoft17 = true
        var game = table("10s", "Ad", "8h", "6c", "4s", rules: rules)
        try game.deal(bet: 100)
        try game.stand()
        #expect(BlackjackTotal(game.dealerCards).value == 21)
        #expect(game.hands[0].result == .lose)
    }

    @Test("Dealer hits 16 and can bust")
    func dealerBusts() throws {
        var game = table("10s", "10d", "9h", "6c", "Kh")
        try game.deal(bet: 100)
        let events = try game.stand()
        #expect(game.dealerCards.count == 3)
        #expect(game.hands[0].result == .win)
        #expect(game.chips == 1_100)
        #expect(events.first == .revealedHoleCard(game.dealerCards[1]))
    }

    @Test("Equal totals push")
    func push() throws {
        var game = table("10s", "10d", "9h", "9c")
        try game.deal(bet: 100)
        try game.stand()
        #expect(game.hands[0].result == .push)
        #expect(game.chips == 1_000)
    }
}

@Suite("Blackjack: player actions")
struct BlackjackActionTests {

    @Test("Busting loses, and the dealer doesn't draw against a bust")
    func playerBusts() throws {
        var game = table("10s", "10d", "6h", "6c", "9h")
        try game.deal(bet: 100)
        try game.hit()
        #expect(game.hands[0].result == .bust)
        #expect(game.dealerCards.count == 2)
        #expect(game.isHoleCardRevealed)
        #expect(game.chips == 900)
    }

    @Test("Reaching 21 stands automatically")
    func autoStand21() throws {
        var game = table("10s", "10d", "5h", "7c", "6h")
        try game.deal(bet: 100)
        try game.hit()
        #expect(game.phase == .settled)
        #expect(game.hands[0].result == .win)
    }

    @Test("Doubling takes one card, doubles the bet, and stands")
    func double() throws {
        var game = table("5s", "10d", "6h", "7c", "Kh")
        try game.deal(bet: 100)
        #expect(game.availableActions == [.hit, .stand, .double])
        let events = try game.double()
        #expect(events.first == .doubled(handID: game.hands[0].id))
        #expect(game.hands[0].bet == 200)
        #expect(game.hands[0].cards.count == 3)
        #expect(game.hands[0].result == .win)
        #expect(game.chips == 1_200)
    }

    @Test("Splitting a pair plays two hands, each with its own bet")
    func splitEights() throws {
        // 8 8 vs dealer 10-7. Hand 1 draws 3 then K (21, stands);
        // hand 2 draws 9 (17) and stands.
        var game = table("8s", "10d", "8h", "7c", "3d", "Kh", "9c")
        try game.deal(bet: 100)
        #expect(game.availableActions.contains(.split))

        try game.split()
        #expect(game.hands.count == 2)
        #expect(game.chips == 800)
        #expect(game.hands[1].cards.count == 1)  // Gets its card when play reaches it.

        try game.hit()
        #expect(game.activeHandIndex == 1)
        #expect(game.hands[1].cards.count == 2)

        try game.stand()
        #expect(game.hands.map(\.result) == [.win, .push])
        #expect(game.chips == 1_100)
    }

    @Test("Split aces get one card each, and 21 pays 1 to 1, not 3 to 2")
    func splitAces() throws {
        var game = table("As", "9d", "Ah", "7c", "Kd", "Qd", "2s")
        try game.deal(bet: 100)
        try game.split()
        #expect(game.phase == .settled)
        #expect(game.hands.map(\.cards.count) == [2, 2])
        #expect(game.hands.map(\.result) == [.win, .win])
        #expect(game.chips == 1_200)
    }

    @Test("Doubling after a split is allowed")
    func doubleAfterSplit() throws {
        var game = table("5s", "10d", "5h", "7c", "6d", "Kh", "4c", "Qs")
        try game.deal(bet: 100)
        try game.split()   // Hand 1: 5 6 = 11.
        try game.double()  // Hand 1: 21 on 200.
        try game.double()  // Hand 2: 5 4 Q = 19 on 200.
        #expect(game.hands.map(\.bet) == [200, 200])
        #expect(game.hands.map(\.result) == [.win, .win])
        #expect(game.chips == 1_400)
    }

    @Test("At most four hands")
    func maxFourHands() throws {
        var game = table("8s", "10d", "8h", "7c", "8d", "8c", "8s")
        try game.deal(bet: 10)
        try game.split()  // 2 hands, hand 1 draws 8.
        try game.split()  // 3 hands, hand 1 draws 8.
        try game.split()  // 4 hands, hand 1 draws 8.
        #expect(game.hands.count == 4)
        #expect(!game.canSplit)
        #expect(throws: BlackjackGame.Failure.notAllowed) {
            try game.split()
        }
    }


    @Test("Doubling and splitting need enough chips")
    func needsChips() throws {
        var rules = BlackjackGame.Rules.standard
        rules.startingChips = 100
        var game = table("8s", "10d", "8h", "7c", rules: rules)
        try game.deal(bet: 100)
        #expect(game.availableActions == [.hit, .stand])
        #expect(throws: BlackjackGame.Failure.notAllowed) {
            try game.double()
        }
    }
}

@Suite("Blackjack: bets and phases")
struct BlackjackBettingTests {

    @Test("Bets must be in range, in steps of 10, and affordable")
    func betValidation() {
        var rules = BlackjackGame.Rules.standard
        rules.startingChips = 50
        var game = BlackjackGame(rules: rules, seed: 1)
        for bet in [0, 5, 15, 510] {
            #expect(throws: BlackjackGame.Failure.betOutOfRange) {
                try game.deal(bet: bet)
            }
        }
        #expect(throws: BlackjackGame.Failure.notEnoughChips) {
            try game.deal(bet: 100)
        }
        #expect(game.chips == 50)
    }

    @Test("Can't deal mid-hand or act outside the player's turn")
    func phases() throws {
        var game = table("10s", "6d", "7h", "Kc")
        #expect(throws: BlackjackGame.Failure.wrongPhase) {
            try game.hit()
        }
        try game.deal(bet: 10)
        #expect(throws: BlackjackGame.Failure.wrongPhase) {
            try game.deal(bet: 10)
        }
    }

    @Test("A saved hand resumes exactly")
    func savingResumes() throws {
        var game = BlackjackGame(seed: 2026)
        // Find a deal that leaves the player to act.
        repeat {
            try game.deal(bet: 50)
        } while game.phase != .playerTurn

        let data = try JSONEncoder().encode(game)
        var restored = try JSONDecoder().decode(BlackjackGame.self, from: data)

        let original = try game.hit()
        let resumed = try restored.hit()
        #expect(original == resumed)
        #expect(game.chips == restored.chips)
        #expect(game.net == restored.net)
    }
}

/// Plays one round with a simple strategy: split 8s and aces, double 10
/// and 11, otherwise hit below 17.
private func playSimpleStrategy(_ game: inout BlackjackGame, bet: Int) throws {
    try game.deal(bet: min(bet, game.chips / 10 * 10))
    while game.phase == .playerTurn {
        let hand = try #require(game.activeHand)
        let actions = game.availableActions
        if actions.contains(.split), [.eight, .ace].contains(hand.cards[0].rank) {
            try game.split()
        } else if actions.contains(.double), [10, 11].contains(hand.total.value) {
            try game.double()
        } else if hand.total.value < 17 {
            try game.hit()
        } else {
            try game.stand()
        }
    }
}

@Suite("Blackjack: runs")
struct BlackjackRunTests {

    @Test("A run starts with 1,000 chips and nothing played")
    func freshRun() {
        let game = BlackjackGame(seed: 1)
        #expect(game.chips == 1_000)
        #expect(game.net == 0)
        #expect(game.handsPlayed == 0)
        #expect(game.ending == nil)
        #expect(game.shoeRemaining == 1)
    }

    @Test("Bets count as yours until the round settles")
    func netDuringRound() throws {
        var game = table("10s", "6d", "7h", "Kc", "5h")
        try game.deal(bet: 100)
        #expect(game.chips == 900)
        #expect(game.chipsIncludingBets == 1_000)
        #expect(game.net == 0)
        try game.stand()  // 17 against the dealer's 16 + 5 = 21: a loss.
        #expect(game.chips == 900)
        #expect(game.net == -100)
    }

    @Test("Running out of chips ends the run")
    func outOfChips() throws {
        var rules = BlackjackGame.Rules.standard
        rules.startingChips = 10
        var game = table("10s", "10d", "6h", "6c", "9h", rules: rules)
        try game.deal(bet: 10)
        try game.hit()  // Bust.
        #expect(game.chips == 0)
        #expect(game.ending == .outOfChips)
        #expect(throws: BlackjackGame.Failure.runOver) { try game.deal(bet: 10) }
    }

    @Test("The run ends at the cut card, after the round in play settles")
    func shoeEnds() throws {
        var game = BlackjackGame(seed: 3)
        var rounds = 0
        while game.ending == nil {
            #expect(game.shoeRemaining > 0)
            try game.deal(bet: 10)
            if game.phase == .playerTurn {
                try game.stand()
            }
            rounds += 1
        }
        #expect(game.ending == .shoeFinished)
        #expect(game.handsPlayed == rounds)
        #expect(game.shoeRemaining == 0)
        #expect(game.shoe.count <= game.rules.cutCard)
        #expect(throws: BlackjackGame.Failure.runOver) { try game.deal(bet: 10) }
    }

    @Test("A run lasts about 15 to 20 hands")
    func runLength() throws {
        var lengths: [Int] = []
        for seed in 0..<300 {
            var game = BlackjackGame(seed: UInt64(seed))
            while game.ending == nil {
                try playSimpleStrategy(&game, bet: 10)
            }
            if game.ending == .shoeFinished { lengths.append(game.handsPlayed) }
        }
        let mean = Double(lengths.reduce(0, +)) / Double(lengths.count)
        print("Blackjack run length: mean \(mean), min \(lengths.min()!), max \(lengths.max()!)")
        #expect((15.0...20.0).contains(mean), "Mean \(mean)")
        #expect(lengths.min()! >= 12, "Shortest \(lengths.min()!)")
        #expect(lengths.max()! <= 24, "Longest \(lengths.max()!)")
    }

    @Test("A finished run saves and loads as finished")
    func finishedRunSaves() throws {
        var game = BlackjackGame(seed: 9)
        while game.ending == nil { try playSimpleStrategy(&game, bet: 50) }
        let restored = try JSONDecoder().decode(BlackjackGame.self, from: JSONEncoder().encode(game))
        #expect(restored.ending == game.ending)
        #expect(restored.chips == game.chips)
        #expect(restored.handsPlayed == game.handsPlayed)
    }
}

@Suite("Blackjack: long simulation")
struct BlackjackSimulationTests {

    @Test("Over 20,000 rounds, chips always add up and the house edge looks right")
    func simulation() throws {
        var rules = BlackjackGame.Rules.standard
        rules.startingChips = 10_000_000
        var game = BlackjackGame(rules: rules, seed: 42)
        var wagered = 0
        var returned = 0
        var runs = 1

        for _ in 0..<20_000 {
            if game.ending != nil {
                game = BlackjackGame(rules: rules, seed: UInt64(42 + runs))
                runs += 1
            }
            let before = game.chips
            try playSimpleStrategy(&game, bet: 100)

            // Every chip is accounted for.
            let bets = game.totalBet
            let payouts = game.hands.reduce(0) { $0 + $1.payout }
            #expect(game.chips == before - bets + payouts)
            #expect(game.hands.allSatisfy { $0.result != nil })
            #expect(game.hands.count <= 4)

            // No physical card is on the table twice.
            let onTable = game.dealerCards + game.hands.flatMap(\.cards)
            #expect(Set(onTable.map(\.id)).count == onTable.count)
            wagered += bets
            returned += payouts
        }

        // This strategy loses a few percent to the house. Far outside that
        // would point to a payout or dealer bug.
        let returnRate = Double(returned) / Double(wagered)
        #expect((0.90...1.0).contains(returnRate), "Return was \(returnRate)")
    }
}
