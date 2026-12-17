import Foundation
import Testing
@testable import ParlorCore

private typealias Action = PokerTable.Action

/// A table with a chosen button, an arranged deck and scripted opponents.
/// Cards are dealt one at a time starting left of the button, twice round,
/// then the flop, turn and river, with no burn cards.
private func table(
    opponents: Int,
    button: Int,
    deck: String,
    script: [Action],
    stacks: [Int: Int] = [:],
    buyIn: Int = 500
) throws -> PokerTable {
    var config = PokerTable.Config.standard
    config.opponents = opponents
    // One fixed level, so scripted hands keep 5/10 blinds.
    config.levels = [.init(5, 10)]
    config.startingStack = 500
    var table = PokerTable(config: config, seed: 1)
    table.setStack(buyIn, seat: 0)
    table.setButtonForNextHand(button)
    table.testingDeck = deck.split(separator: " ").enumerated().map { Card(String($1), id: $0)! }
    table.testingOpponentActions = script
    for (seat, stack) in stacks {
        table.setStack(stack, seat: seat)
    }
    return table
}

/// Every chip at the table: stacks, plus the pot while a hand is running.
private func totalChips(_ table: PokerTable) -> Int {
    let stacks = table.seats.reduce(0) { $0 + $1.stack }
    let handRunning = table.phase == .playerTurn
    return stacks + (handRunning ? table.pot : 0)
}

@Suite("Poker: blinds and order")
struct PokerOrderTests {

    @Test("Heads-up, the button posts the small blind and acts first before the flop")
    func headsUp() throws {
        var game = try table(opponents: 1, button: 0,
                             deck: "2c 3c 2d 3d 7h 8h 9d Jc Qs", script: [.check, .check])
        let events = try game.startHand()
        #expect(events.contains(.postedBlind(seat: 0, amount: 5)))
        #expect(events.contains(.postedBlind(seat: 1, amount: 10)))
        #expect(game.phase == .playerTurn)
        #expect(game.options?.callAmount == 5)

        // After the flop, the big blind (not the button) acts first.
        let next = try game.act(.call)
        #expect(next.contains(.dealtBoard(.flop, game.board)))
        #expect(next.contains(.acted(seat: 1, action: .check, streetTotal: 0)))
        #expect(game.toAct == 0)
        #expect(game.board.count == 3)
    }

    @Test("Three-handed, the player left of the big blind acts first")
    func threeHanded() throws {
        // Button 1, small blind 2, big blind 0 (you). Seat 1 acts first,
        // then the small blind, then you.
        var game = try table(opponents: 2, button: 1,
                             deck: "2c 3c 4c 2d 3d 4d 7h 8h 9d Jc Qs", script: [.fold, .call])
        let events = try game.startHand()
        #expect(events.contains(.postedBlind(seat: 2, amount: 5)))
        #expect(events.contains(.postedBlind(seat: 0, amount: 10)))
        #expect(game.seats[1].hasFolded)
        #expect(game.seats[2].streetBet == 10)
        #expect(game.phase == .playerTurn)
        #expect(game.options?.canCheck == true)  // The big blind's option.
    }

    @Test("Minimum raises follow the last full raise")
    func minimumRaise() throws {
        var game = try table(opponents: 1, button: 0,
                             deck: "2c 3c 2d 3d 7h 8h 9d Jc Qs", script: [.raise(to: 60)])
        try game.startHand()
        #expect(game.options?.minimumRaiseTo == 20)
        try game.act(.raise(to: 30))  // A raise of 20.
        // Opponent re-raised to 60, a raise of 30: you must raise to at least 90.
        #expect(game.options?.callAmount == 30)
        #expect(game.options?.minimumRaiseTo == 90)
        #expect(throws: PokerTable.Failure.illegalAction) { try game.act(.raise(to: 80)) }
        #expect(throws: PokerTable.Failure.illegalAction) { try game.act(.check) }
    }
}

@Suite("Poker: betting rules")
struct PokerBettingTests {

    @Test("A short all-in raise doesn't reopen betting for those who already acted")
    func shortAllIn() throws {
        // Button 0 (you), small blind 1, big blind 2 with only 45 chips.
        var game = try table(opponents: 2, button: 0,
                             deck: "2c 2d 2h 3c 3d 3h 7h 8h 9d Jc Qs",
                             script: [.call, .allIn], stacks: [2: 45])
        try game.startHand()
        try game.act(.raise(to: 30))  // Full raise of 20. Seat 1 calls, seat 2 goes all in for 45.

        let options = try #require(game.options)
        #expect(game.seats[2].isAllIn)
        #expect(options.callAmount == 15)
        #expect(!options.canRaise)
        #expect(throws: PokerTable.Failure.illegalAction) { try game.act(.raise(to: 100)) }
    }

    @Test("A player put all in by the big blind still gets cards and can win")
    func allInFromBlind() throws {
        // Seat 2's whole stack is the big blind. They hold aces.
        var game = try table(opponents: 2, button: 0,
                             deck: "2c Ac 7d 3c Ad 2h 3s 8h 9c 4d Js",
                             script: [.call, .check, .check, .check],
                             stacks: [2: 10])
        try game.startHand()
        #expect(game.seats[2].isAllIn)
        #expect(game.seats[2].holeCards.count == 2)
        try game.act(.call)
        while game.phase == .playerTurn { try game.act(.check) }

        #expect(game.phase == .handOver)
        #expect(game.seats[2].stack == 30)  // 10 from each of three players.
        #expect(totalChips(game) == 1_010)
    }

    @Test("Everyone folding to a raise wins the pot without a showdown")
    func uncontested() throws {
        var game = try table(opponents: 1, button: 0,
                             deck: "2c 3c 2d 3d 7h 8h 9d Jc Qs", script: [.fold])
        try game.startHand()
        let events = try game.act(.raise(to: 30))
        // The blinds (10 each, matched) are won; the 20 nobody called comes back.
        #expect(events.contains(.wonPot(seat: 0, amount: 20, hand: nil, bestFive: [])))
        #expect(events.contains(.returned(seat: 0, amount: 20)))
        #expect(!events.contains { if case .showedDown = $0 { true } else { false } })
        #expect(game.player.stack == 510)
        #expect(game.phase == .handOver)
    }

    @Test("All in before the flop runs out the board and shows down")
    func allInRunout() throws {
        // You get aces, the opponent kings; the board doesn't help them.
        var game = try table(opponents: 1, button: 0,
                             deck: "Kc Ac Kd Ad 2s 7h 9c 4d Js", script: [.call])
        try game.startHand()
        let events = try game.act(.allIn)
        #expect(game.board.count == 5)
        #expect(events.filter { if case .showedDown = $0 { true } else { false } }.count == 2)
        #expect(game.player.stack == 1_000)
        #expect(game.seats[1].stack == 0)

        // Heads-up, knocking out the only opponent wins the tournament.
        #expect(events.contains(.eliminated(seat: 1, place: 2)))
        #expect(game.phase == .finished)
        #expect(game.result?.place == 1)
    }

    @Test("A split pot gives the odd chip to the first winner left of the button")
    func oddChip() throws {
        // The board is a royal flush, so everyone left in ties.
        var game = try table(opponents: 2, button: 0,
                             deck: "2c 2d 2h 3c 3d 3h As Ks Qs Js 10s",
                             script: [.fold, .check, .check, .check, .check])
        try game.startHand()
        try game.act(.call)   // Small blind folds, big blind checks.
        try game.act(.check)  // Flop.
        try game.act(.check)  // Turn.
        let events = try game.act(.check)  // River.

        // Pot of 25 split two ways: seat 2 (first left of the button) gets 13.
        #expect(events.contains { if case .wonPot(seat: 2, amount: 13, _, _) = $0 { true } else { false } })
        #expect(events.contains { if case .wonPot(seat: 0, amount: 12, _, _) = $0 { true } else { false } })
        #expect(game.player.stack == 502)
    }

    @Test("Side pots pay the right players at showdown")
    func sidePotShowdown() throws {
        // Seat 2 is all in for 50 with aces. Seats 0 and 1 keep betting into
        // a side pot, which seat 1 wins with kings. You hold 7-2.
        var game = try table(opponents: 2, button: 0,
                             deck: "Kc Ac 7d Kd Ad 2h 3s 8h 9c 4d Js",
                             script: [.call, .allIn, .call, .raise(to: 100), .check, .check],
                             stacks: [2: 50])
        try game.startHand()
        try game.act(.raise(to: 40))  // Seat 1 calls; seat 2 goes all in for 50 (a short raise).
        try game.act(.call)           // You call 10 more; seat 1 calls too.
        try game.act(.call)           // Flop: seat 1 bets 100, you call.
        var events: [PokerTable.Event] = []
        while game.phase == .playerTurn { events += try game.act(.check) }

        #expect(game.seats[2].stack == 150)  // Main pot: 50 from each.
        #expect(game.seats[1].stack == 550)  // Side pot: 100 from each of seats 0 and 1.
        #expect(game.player.stack == 350)
        #expect(totalChips(game) == 1_050)
        #expect(events.contains { if case .wonPot(seat: 2, amount: 150, let hand?, _) = $0 { hand.category == .pair } else { false } })
        #expect(events.contains { if case .wonPot(seat: 1, amount: 200, _, _) = $0 { true } else { false } })
    }
}

@Suite("Poker: tournaments")
struct PokerTournamentTests {

    @Test("Five players start level with 1,000 chips at 10/20")
    func start() {
        let game = PokerTable(seed: 1)
        #expect(game.seats.count == 5)
        #expect(game.seats.allSatisfy { $0.stack == 1_000 })
        #expect(game.blinds == .init(10, 20))
        #expect(game.playersLeft == 5)
        #expect(game.leader == nil)
        #expect(game.result == nil)
    }

    @Test("The blinds go up every few hands")
    func blindsRise() throws {
        var config = PokerTable.Config.standard
        config.handsPerLevel = 2
        var game = PokerTable(config: config, seed: 4)
        var raised: [PokerTable.Event] = []
        for _ in 0..<5 {
            let events = try game.startHand()
            raised += events.filter { if case .blindsRaised = $0 { true } else { false } }
            while game.phase == .playerTurn { try game.act(.fold) }
            if game.phase == .finished { break }
        }
        #expect(raised == [.blindsRaised(level: 1, blinds: .init(15, 30)),
                           .blindsRaised(level: 2, blinds: .init(25, 50))])
        #expect(game.blinds == .init(25, 50))
    }

    @Test("Knocking out your last opponent wins the tournament")
    func winning() throws {
        // You're the button and small blind; the opponent's 10-chip big
        // blind puts them all in. Your aces hold.
        var game = try table(opponents: 1, button: 0, deck: "2c As 7d Ah Kh 9s 4d 3c Jh",
                             script: [], stacks: [1: 10])
        try game.startHand()
        let events = try game.act(.call)
        #expect(events.contains(.eliminated(seat: 1, place: 2)))
        #expect(events.last == .tournamentEnded(place: 1))
        #expect(game.phase == .finished)
        #expect(game.result?.place == 1)
        #expect(game.result?.finalChips == 510)
        #expect(throws: PokerTable.Failure.tournamentOver) { try game.startHand() }
    }

    @Test("Running out of chips ends it for you, with your place")
    func eliminated() throws {
        var game = try table(opponents: 2, button: 0, deck: "As 7d Kc Ah 2c Kd 9s 8h 4d 3c Jh",
                             script: [.call, .check], stacks: [:], buyIn: 10)
        // Seat 1 posts 5, seat 2 posts 10, you're all in for 10, seat 1
        // calls, seat 2 checks. Seat 1's aces win.
        try game.startHand()
        let events = try game.act(.allIn)
        #expect(events.contains(.eliminated(seat: 0, place: 3)))
        #expect(events.last == .tournamentEnded(place: 3))
        #expect(game.result == .init(place: 3, players: 3, handsPlayed: 1, finalChips: 0, peakChips: 500))
        #expect(game.playersLeft == 2)
    }

    @Test("Players out on the same hand are placed by the chips they started it with")
    func sameHandEliminations() throws {
        // Seat 1 (5 chips) and seat 2 (10 chips) are all in on the blinds.
        var game = try table(opponents: 2, button: 0, deck: "2c 3d As 7h 8d Ah Kh 9s 4c Jd Qc",
                             script: [], stacks: [1: 5, 2: 10])
        try game.startHand()
        let events = try game.act(.call)
        #expect(events.contains(.eliminated(seat: 2, place: 2)))
        #expect(events.contains(.eliminated(seat: 1, place: 3)))
        #expect(game.result?.place == 1)
        #expect(game.result?.finalChips == 515)
    }

    @Test("When everyone folds, the unmatched part of the bet comes back, not as winnings")
    func uncontestedReturn() throws {
        // You raise to 100 from the small blind; the big blind folds.
        var game = try table(opponents: 1, button: 0, deck: "2c 3c 2d 3d 7h 8h 9d Jc Qs", script: [.fold])
        try game.startHand()
        let events = try game.act(.raise(to: 100))
        #expect(events.contains(.returned(seat: 0, amount: 90)))
        #expect(events.contains(.wonPot(seat: 0, amount: 20, hand: nil, bestFive: [])))
        #expect(game.player.stack == 510)
        #expect(game.lastHand?.net == 10)
    }

    @Test("The leader is whoever has the most chips")
    func leader() {
        var game = PokerTable(seed: 1)
        game.setStack(1_400, seat: 3)
        #expect(game.leader == 3)
        game.setStack(1_400, seat: 0)
        #expect(game.leader == nil)
    }

    @Test("A saved hand resumes exactly, opponents' choices included")
    func saving() throws {
        var game = PokerTable(seed: 77)
        repeat {
            try game.startHand()
        } while game.phase != .playerTurn

        let data = try JSONEncoder().encode(game)
        var restored = try JSONDecoder().decode(PokerTable.self, from: data)
        let action: Action = game.options!.canCheck ? .check : .call
        let original = try game.act(action)
        let resumed = try restored.act(action)
        #expect(original == resumed)
        #expect(game.seats == restored.seats)
    }
}

@Suite("Poker: long simulation")
struct PokerSimulationTests {

    @Test("Whole tournaments with real opponents: they always finish, chips add up, styles differ")
    func simulation() throws {
        var policy = SeededGenerator(seed: 5)
        var dealt: [PokerStyle: Int] = [:]
        var played: [PokerStyle: Int] = [:]
        var lengths: [Int] = []
        var places: [Int] = []

        for tournament in 0..<6 {
            var game = PokerTable(seed: UInt64(2026 + tournament))
            let chips = totalChips(game)

            while game.phase != .finished {
                #expect(game.handNumber < 400, "The tournament should have finished")
                if game.handNumber >= 400 { break }
                var events = try game.startHand()
                let stylesNow = game.seats.map(\.style)
                let dealtIn = Set(game.seats.filter(\.isInHand).map(\.id))

                while game.phase == .playerTurn {
                    let options = try #require(game.options)
                    let roll = policy.nextInt(upperBound: 10)
                    let action: Action
                    if options.canRaise && roll == 0 {
                        action = .raise(to: options.minimumRaiseTo)
                    } else if options.canCheck {
                        action = .check
                    } else if options.callAmount <= game.blinds.big * 2 || roll < 3 {
                        action = .call
                    } else {
                        action = .fold
                    }
                    events += try game.act(action)
                }

                #expect(game.phase == .handOver || game.phase == .finished)
                #expect(totalChips(game) == chips)
                #expect(game.seats.allSatisfy { $0.stack >= 0 })

                // Voluntarily putting chips in before the flop, per style.
                var preflop = true
                var voluntary = Set<Int>()
                for event in events {
                    if case .dealtBoard = event { preflop = false }
                    if preflop, case .acted(let seat, let action, _) = event,
                       action != .fold && action != .check {
                        voluntary.insert(seat)
                    }
                }
                for seat in dealtIn where seat != 0 {
                    guard let style = stylesNow[seat] else { continue }
                    dealt[style, default: 0] += 1
                    if voluntary.contains(seat) { played[style, default: 0] += 1 }
                }
            }

            let result = try #require(game.result)
            lengths.append(result.handsPlayed)
            places.append(result.place)
            // Everyone knocked out has a different place, below the players left.
            let out = game.seats.compactMap(\.place).filter { $0 > game.playersLeft }
            #expect(Set(out).count == out.count)
            #expect(out.allSatisfy { (game.playersLeft + 1...5).contains($0) })
            #expect((1...5).contains(result.place))
        }
        print("Poker tournament lengths: \(lengths), places: \(places)")

        func rate(_ style: PokerStyle) -> Double {
            Double(played[style] ?? 0) / Double(max(1, dealt[style] ?? 0))
        }
        // Loose styles play more hands than the rock.
        #expect(rate(.maniac) > rate(.rock), "maniac \(rate(.maniac)) vs rock \(rate(.rock))")
        #expect(rate(.caller) > rate(.rock), "caller \(rate(.caller)) vs rock \(rate(.rock))")
    }

    @Test("With the player folding every hand, the opponents still finish the job")
    func alwaysFinishes() throws {
        var lengths: [Int] = []
        defer { print("Poker hands until the folding player is out: \(lengths)") }
        for seed in 0..<5 {
            var game = PokerTable(seed: UInt64(seed))
            while game.phase != .finished && game.handNumber < 400 {
                try game.startHand()
                while game.phase == .playerTurn {
                    try game.act(game.options!.canCheck ? .check : .fold)
                }
            }
            #expect(game.phase == .finished)
            #expect(game.result != nil)
            lengths.append(game.handNumber)
        }
    }
}

@Suite struct AllInConfirmationTests {
    /// A table waiting for the player to act.
    private func tableOnPlayersTurn() throws -> PokerTable {
        for seed in UInt64(1)...200 {
            var table = PokerTable(seed: seed)
            _ = try table.startHand()
            if table.phase == .playerTurn, table.options?.canRaise == true { return table }
        }
        throw PokerTestSetupError()
    }

    @Test func allInAlwaysNeedsConfirming() throws {
        #expect(try tableOnPlayersTurn().commitsAllChips(.allIn))
    }

    @Test func aRaiseToTheMaximumIsAllIn() throws {
        let table = try tableOnPlayersTurn()
        let options = try #require(table.options)
        #expect(table.commitsAllChips(.raise(to: options.maximumRaiseTo)))
    }

    @Test func ordinaryBettingIsNotAllIn() throws {
        let table = try tableOnPlayersTurn()
        let options = try #require(table.options)
        #expect(!table.commitsAllChips(.fold))
        #expect(!table.commitsAllChips(.check))
        if options.callAmount < table.player.stack {
            #expect(!table.commitsAllChips(.call))
        }
        if options.minimumRaiseTo < options.maximumRaiseTo {
            #expect(!table.commitsAllChips(.raise(to: options.minimumRaiseTo)))
        }
    }

    @Test func aCallForTheWholeStackIsAllIn() throws {
        // Stacks of exactly one big blind: calling it takes everything.
        var config = PokerTable.Config()
        config.startingStack = 20
        var checked = false
        for seed in UInt64(1)...400 where !checked {
            var table = PokerTable(config: config, seed: seed)
            _ = try table.startHand()
            guard table.phase == .playerTurn, let options = table.options,
                  options.callAmount > 0, options.callAmount >= table.player.stack else { continue }
            #expect(table.commitsAllChips(.call))
            checked = true
        }
        #expect(checked)
    }
}

private struct PokerTestSetupError: Error {}
