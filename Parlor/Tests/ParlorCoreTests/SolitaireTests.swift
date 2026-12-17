import Foundation
import Testing
@testable import ParlorCore

private typealias Game = SolitaireGame
private let t0 = Date(timeIntervalSince1970: 1_000_000)

/// Builds a layout from card codes. A leading "_" means face down.
/// Foundations list cards from the ace up.
private func layout(
    _ columns: [[String]],
    stock: [String] = [],
    waste: [String] = [],
    foundations: [String] = []
) -> Game.Layout {
    var nextID = 0
    func card(_ code: String) -> Card {
        defer { nextID += 1 }
        return Card(code, id: nextID)!
    }
    var result = Game.Layout()
    for (index, column) in columns.enumerated() {
        result.tableau[index] = column.map { code in
            code.hasPrefix("_")
                ? Game.Slot(card: card(String(code.dropFirst())), isFaceUp: false)
                : Game.Slot(card: card(code), isFaceUp: true)
        }
    }
    result.stock = stock.map(card)
    result.waste = waste.map(card)
    for code in foundations {
        let c = card(code)
        result.foundations[c.suit.rawValue].append(c)
    }
    return result
}

/// Every foundation built from the ace up to `rank`.
private func foundationsThrough(_ rank: Int) -> [String] {
    let labels = ["A", "2", "3", "4", "5", "6", "7", "8", "9", "10", "J", "Q", "K"]
    return ["s", "h", "d", "c"].flatMap { suit in labels.prefix(rank).map { $0 + suit } }
}

/// Checks the table is a valid Klondike position holding all 52 cards once.
private func expectValid(_ game: Game, sourceLocation: SourceLocation = #_sourceLocation) {
    var all = game.stock + game.waste + game.tableau.flatMap { $0.map(\.card) }
    for suit in Suit.allCases {
        let pile = game.foundation(suit)
        all += pile
        let inOrder = pile.enumerated().allSatisfy { Game.lowRank($1) == $0 + 1 }
        #expect(inOrder, "Foundation out of order", sourceLocation: sourceLocation)
        #expect(pile.allSatisfy { $0.suit == suit }, sourceLocation: sourceLocation)
    }
    #expect(Set(all.map(\.face)).count == 52, sourceLocation: sourceLocation)
    #expect(all.count == 52, sourceLocation: sourceLocation)
    for column in game.tableau {
        guard let firstUp = column.firstIndex(where: \.isFaceUp) else {
            #expect(column.isEmpty, "A column with no face-up card", sourceLocation: sourceLocation)
            continue
        }
        let restFaceUp = column[firstUp...].allSatisfy { $0.isFaceUp }
        #expect(restFaceUp, sourceLocation: sourceLocation)
        for (lower, upper) in zip(column[firstUp...], column[(firstUp + 1)...]) {
            #expect(lower.card.suit.isOutlined != upper.card.suit.isOutlined, sourceLocation: sourceLocation)
            #expect(Game.lowRank(lower.card) == Game.lowRank(upper.card) + 1, sourceLocation: sourceLocation)
        }
    }
}

@Suite("Solitaire: the deal")
struct SolitaireDealTests {

    @Test("Seven columns of 1 to 7, only the top card face up, 24 in the stock")
    func deal() {
        let game = Game(seed: 1)
        #expect(game.tableau.map(\.count) == [1, 2, 3, 4, 5, 6, 7])
        for column in game.tableau {
            #expect(column.last!.isFaceUp)
            #expect(column.dropLast().allSatisfy { !$0.isFaceUp })
        }
        #expect(game.stock.count == 24)
        #expect(game.status == .ready)
        expectValid(game)
    }

    @Test("Same seed, same deal")
    func seeded() {
        #expect(Game(seed: 9).tableau == Game(seed: 9).tableau)
        #expect(Game(seed: 9).tableau != Game(seed: 10).tableau)
    }
}

@Suite("Solitaire: drawing")
struct SolitaireDrawTests {

    @Test("Draw one or three at a time; fewer when the stock runs low")
    func drawing() throws {
        var one = Game(drawMode: .one, seed: 2)
        try one.draw(at: t0)
        #expect(one.waste.count == 1)

        var three = Game(layout: layout([], stock: ["2s", "3s"]), drawMode: .three)
        let events = try three.draw(at: t0)
        #expect(events == [.drew([Card("3s", id: 1)!, Card("2s", id: 0)!])])
        #expect(three.stock.isEmpty)
    }

    @Test("An empty stock turns the waste back over, in the same order")
    func recycle() throws {
        var game = Game(drawMode: .one, seed: 3)
        let firstDraw = try game.draw(at: t0)
        for _ in 0..<23 { try game.draw(at: t0) }
        #expect(game.stock.isEmpty)
        #expect(try game.draw(at: t0) == [.recycledWaste])
        #expect(game.waste.isEmpty)
        #expect(try game.draw(at: t0) == firstDraw)
    }

    @Test("Nothing to draw is illegal")
    func emptyDraw() {
        var game = Game(layout: layout([["Ks"]]))
        #expect(throws: Game.Failure.illegalMove) { try game.draw(at: t0) }
    }
}

@Suite("Solitaire: moving cards")
struct SolitaireMoveTests {

    @Test("Columns build down in alternating colours")
    func alternating() throws {
        var game = Game(layout: layout([["Qs"], ["Jh"], ["Jc"]]))
        #expect(game.destinations(from: .tableau(1), index: 0) == [.tableau(0)])
        #expect(game.destinations(from: .tableau(2), index: 0).isEmpty)  // Same colour.
        try game.move(from: .tableau(1), to: .tableau(0), at: t0)
        #expect(game.tableau[0].map(\.card.description) == ["Qs", "Jh"])
    }

    @Test("Only kings go to an empty column, and the card underneath turns up")
    func kingsAndFlips() throws {
        var game = Game(layout: layout([["Jh"], [], ["_5d", "Kd"]]))
        #expect(throws: Game.Failure.illegalMove) { try game.move(from: .tableau(0), to: .tableau(1), at: t0) }
        let events = try game.move(from: .tableau(2), index: 1, to: .tableau(1), at: t0)
        #expect(events.last == .flipped(game.tableau[2][0].card, column: 2))
        #expect(game.tableau[2][0].isFaceUp)
    }

    @Test("A run moves together; face-down cards can't be picked up")
    func runs() throws {
        var game = Game(layout: layout([["8c"], ["_2c", "7h", "6s"]]))
        #expect(game.cards(at: .tableau(1), index: 0) == nil)
        try game.move(from: .tableau(1), index: 1, to: .tableau(0), at: t0)
        #expect(game.tableau[0].map(\.card.description) == ["8c", "7h", "6s"])
        #expect(game.tableau[1].map(\.isFaceUp) == [true])
    }

    @Test("Foundations build up by suit from the ace, and cards can come back down")
    func foundations() throws {
        var game = Game(layout: layout([["As"], ["2s"], ["3h"], ["2h"]]))
        #expect(throws: Game.Failure.illegalMove) { try game.move(from: .tableau(1), to: .foundation(.spades), at: t0) }
        try game.move(from: .tableau(0), to: .foundation(.spades), at: t0)
        #expect(throws: Game.Failure.illegalMove) { try game.move(from: .tableau(2), to: .foundation(.hearts), at: t0) }
        try game.move(from: .tableau(1), to: .foundation(.spades), at: t0)
        #expect(game.foundation(.spades).map(\.description) == ["As", "2s"])

        // 2s back down onto the 3h.
        try game.move(from: .foundation(.spades), to: .tableau(2), at: t0)
        #expect(game.tableau[2].map(\.card.description) == ["3h", "2s"])
    }

    @Test("Tap sends a card to its foundation first, then to a column with cards, then an empty one")
    func tap() throws {
        var game = Game(layout: layout([["As"], ["9h"], [], ["Kd"], ["8s"], ["8c"]]))
        try game.tap(.tableau(0), at: t0)
        #expect(game.foundation(.spades).count == 1)

        try game.tap(.tableau(4), at: t0)      // 8s onto 9h, not the empty column.
        #expect(game.tableau[1].count == 2)

        #expect(throws: Game.Failure.illegalMove) { try game.tap(.tableau(5), at: t0) }  // 8c: nowhere to go.
    }
}

@Suite("Solitaire: undo, finishing and hints")
struct SolitaireFlowTests {

    @Test("Undo restores the table exactly, including a flipped card")
    func undo() throws {
        var game = Game(layout: layout([["8c"], ["_2c", "7h"]]))
        let before = game.layout
        try game.move(from: .tableau(1), index: 1, to: .tableau(0), at: t0)
        #expect(game.tableau[1][0].isFaceUp)
        try game.undo()
        #expect(game.layout == before)
        #expect(game.moves == 2)  // The move and the undo both count.
        #expect(throws: Game.Failure.nothingToUndo) { try game.undo() }
    }

    @Test("Auto-complete puts everything away, lowest cards first")
    func autoComplete() throws {
        var game = Game(layout: layout([
            ["Ks", "Qh", "Jc"], ["Kh", "Qs", "Jd"], ["Kc", "Qd", "Js"], ["Kd", "Qc", "Jh"],
        ], foundations: foundationsThrough(10)))
        #expect(game.canAutoComplete)
        let events = try game.autoComplete(at: t0)

        let ranks = events.compactMap { event -> Int? in
            if case .moved(let cards, _, _) = event { return Game.lowRank(cards[0]) }
            return nil
        }
        #expect(ranks.count == 12)
        #expect(ranks == ranks.sorted())
        #expect(events.last == .won)
        #expect(game.status == .won)
        #expect(throws: Game.Failure.gameOver) { try game.draw(at: t0) }
    }

    @Test("Auto-complete waits until every card is face up")
    func autoCompleteNeedsFaceUp() {
        let game = Game(layout: layout([["_Ks", "Qh"]], foundations: foundationsThrough(11)))
        #expect(!game.canAutoComplete)
    }

    @Test("Winning stops the clock")
    func timer() throws {
        var game = Game(layout: layout([["Ks"], ["Kh"], ["Kd"], ["Kc"]], foundations: foundationsThrough(12)))
        try game.tap(.tableau(0), at: t0)
        try game.tap(.tableau(1), at: t0.addingTimeInterval(5))
        try game.tap(.tableau(2), at: t0.addingTimeInterval(9))
        try game.tap(.tableau(3), at: t0.addingTimeInterval(14))
        #expect(game.status == .won)
        #expect(game.elapsed(at: t0.addingTimeInterval(500)) == 14)
    }

    @Test("Hints: foundations first, then uncovering cards, then the waste, then drawing")
    func hints() {
        let foundation = Game(layout: layout([["_3d", "8c"], ["As"]], stock: ["2d"]))
        #expect(foundation.hint() == .move(from: .tableau(1), index: 0, to: .foundation(.spades)))

        let uncover = Game(layout: layout([["9h"], ["_3d", "8c"]], waste: ["Kd"]))
        #expect(uncover.hint() == .move(from: .tableau(1), index: 1, to: .tableau(0)))

        let fromWaste = Game(layout: layout([["9h"]], waste: ["8c"]))
        #expect(fromWaste.hint() == .move(from: .waste, index: 0, to: .tableau(0)))

        let draw = Game(layout: layout([["9h"]], stock: ["2d"]))
        #expect(draw.hint() == .draw)

        let stuck = Game(layout: layout([["9h"], ["9c"]]))
        #expect(stuck.hint() == nil)
    }

    @Test("Hints give up after a full pass of drawing changes nothing")
    func hintsGiveUp() throws {
        var game = Game(layout: layout([["9h"]], stock: ["2d", "3d", "4d"]))
        var draws = 0
        while game.hint() == .draw {
            try game.draw(at: t0)
            draws += 1
            #expect(draws < 20)
            if draws >= 20 { break }
        }
        #expect(game.hint() == nil)
    }

    @Test("A saved game resumes exactly, undo history included")
    func saving() throws {
        var game = Game(seed: 11)
        try game.draw(at: t0)
        try game.draw(at: t0)
        let data = try JSONEncoder().encode(game)
        var restored = try JSONDecoder().decode(Game.self, from: data)
        #expect(restored.layout == game.layout)
        try restored.undo()
        try game.undo()
        #expect(restored.layout == game.layout)
    }
}

@Suite("Solitaire: long simulation")
struct SolitaireSimulationTests {

    @Test("Hundreds of deals played by the hints stay valid, and some are won",
          arguments: SolitaireGame.DrawMode.allCases)
    func simulation(mode: SolitaireGame.DrawMode) throws {
        var wins = 0
        for seed in UInt64(0)..<300 {
            var game = Game(drawMode: mode, seed: seed)
            var steps = 0
            while game.status != .won, steps < 2_000 {
                steps += 1
                if game.canAutoComplete {
                    try game.autoComplete(at: t0)
                    break
                }
                switch game.hint() {
                case .draw?: try game.draw(at: t0)
                case .move(let from, let index, let to)?: try game.move(from: from, index: index, to: to, at: t0)
                case nil: steps = .max
                }
                if steps % 25 == 0 { expectValid(game) }
            }
            expectValid(game)
            if game.status == .won { wins += 1 }
        }
        #expect(wins > 0, "No wins with draw \(mode.rawValue)")
    }
}

@Suite("Solitaire: stats, saving and the launcher")
struct SolitaireStatsTests {

    @Test("Wins record the best time and fewest moves, once")
    func stats() throws {
        var game = Game(layout: layout([["Ks"], ["Kh"], ["Kd"], ["Kc"]], foundations: foundationsThrough(12)))
        for column in 0..<4 { try game.tap(.tableau(column), at: t0.addingTimeInterval(Double(column) * 20)) }

        var stats = StatsBook()
        stats.recordSolitaire(Game(seed: 1))  // Untouched: ignored.
        stats.recordSolitaire(game)
        stats.recordSolitaire(game)
        #expect(stats.solitaire == .init(played: 1, won: 1, bestTime: 60, fewestMoves: 4))
        var file = SaveFile()
        file.stats = stats
        #expect(LauncherLine.solitaire(file).text == "5–10 min · Best 1:00")
        #expect(LauncherLine.solitaire(SaveFile()).text == "5–10 min")
    }

    @Test("A game in progress is saved and restored")
    func saveSlot() throws {
        var file = SaveFile()
        var game = Game(drawMode: .three, seed: 4)
        try game.draw(at: t0)
        file.solitaire = game
        let restored = try JSONDecoder().decode(SaveFile.self, from: JSONEncoder().encode(file))
        #expect(restored.solitaire?.layout == game.layout)
        #expect(restored.solitaire?.drawMode == .three)
    }
}

@Suite struct SolitaireHintWordsTests {
    private let game = SolitaireGame(drawMode: .one, seed: 7)

    @Test func aDrawIsDescribed() {
        #expect(game.describe(.draw) == "Draw a card")
    }

    @Test func aMoveToTheFoundationNamesTheCard() {
        let card = game.tableau[0][0].card
        let words = game.describe(.move(from: .tableau(0), index: 0, to: .foundation(card.suit)))
        #expect(words == "\(card.rank.label)\(card.suit.glyph)\u{FE0E} to the foundation")
    }

    @Test func aMoveBetweenColumnsNamesBothCards() {
        let moving = game.tableau[0][0].card, under = game.tableau[1].last!.card
        let words = game.describe(.move(from: .tableau(0), index: 0, to: .tableau(1)))
        #expect(words == "\(moving.rank.label)\(moving.suit.glyph)\u{FE0E} to the \(under.rank.label)\(under.suit.glyph)\u{FE0E}")
    }
}
