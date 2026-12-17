import Foundation
import Testing
@testable import ParlorCore

private typealias Game = SolitaireGame

/// Builds a layout from card codes. A leading "_" means face down.
/// Foundations list cards from the ace up.
private func layout(_ columns: [[String]], stock: [String] = [], waste: [String] = [],
                    foundations: [String] = []) -> Game.Layout {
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

/// Three suits complete, clubs built up to `clubsThrough`.
private func almostDone(clubsThrough: Int) -> [String] {
    let labels = ["A", "2", "3", "4", "5", "6", "7", "8", "9", "10", "J", "Q", "K"]
    return ["s", "h", "d"].flatMap { suit in labels.map { $0 + suit } }
        + labels.prefix(clubsThrough).map { $0 + "c" }
}

@Suite("Solitaire solver")
struct SolitaireSolverTests {

    @Test("Every deal it calls winnable really is: its solution wins under the real rules",
          arguments: SolitaireGame.DrawMode.allCases)
    func solutionsReplay(mode: SolitaireGame.DrawMode) throws {
        var proved = 0
        for seed in UInt64(0)..<25 {
            let game = Game(drawMode: mode, seed: seed)
            guard let solution = SolitaireSolver.solve(game, budget: 2_000).solution else { continue }
            proved += 1
            let finished = try SolitaireSolver.replay(solution, on: game)
            #expect(finished.status == .won, "Seed \(seed)")
        }
        #expect(proved >= 10, "Only \(proved) of 25 proved")
    }

    @Test("Positions part-way through a game, including a partly drawn stock, solve correctly",
          arguments: SolitaireGame.DrawMode.allCases)
    func midGame(mode: SolitaireGame.DrawMode) throws {
        var checked = 0
        for seed in UInt64(100)..<115 {
            var game = Game(drawMode: mode, seed: seed)
            // Play a few hinted steps so the waste and columns have changed.
            for _ in 0..<12 {
                switch game.hint() {
                case .draw?: try game.draw()
                case .move(let from, let index, let to)?: try game.move(from: from, index: index, to: to)
                case nil: break
                }
            }
            guard let solution = SolitaireSolver.solve(game, budget: 2_000).solution else { continue }
            checked += 1
            #expect(try SolitaireSolver.replay(solution, on: game).status == .won, "Seed \(seed)")
        }
        #expect(checked > 0)
    }

    @Test("A stuck position is not called winnable")
    func unwinnable() {
        // Clubs are built to 10. The jack is face down under the queen, which
        // has nowhere to go: no red king is left, and only kings fill empty columns.
        let game = Game(layout: layout([["_Jc", "Qc"], ["Kc"]], foundations: almostDone(clubsThrough: 10)))
        let result = SolitaireSolver.solve(game, budget: 2_000)
        #expect(result.solution == nil)
        #expect(result.explored < 50)  // It sees there's nothing to try, rather than running out of budget.
    }

    @Test("A position one move from freedom is solved, and the solution plays out")
    func nearlyDone() throws {
        let game = Game(layout: layout([["_Qc", "Jc"], ["Kc"]], foundations: almostDone(clubsThrough: 10)))
        let solution = try #require(SolitaireSolver.solve(game, budget: 2_000).solution)
        #expect(try SolitaireSolver.replay(solution, on: game).status == .won)
    }

    @Test("Draw three: only every third stock card is reachable, from where the waste stands")
    func drawThreeReach() {
        var game = Game(layout: layout([["Ks"]], stock: ["2c", "3c", "4c", "5c", "6c", "7c", "8c"]), drawMode: .three)
        var state = SolitaireSolver.State(game)
        #expect(Set(SolitaireSolver.reachableTalon(state, drawCount: 3)) == [2, 5, 6])

        // After drawing three and then one more batch, the waste top is the 6th card drawn.
        _ = try? game.draw()
        _ = try? game.draw()
        state = SolitaireSolver.State(game)
        #expect(state.drawn == 6)
        #expect(Set(SolitaireSolver.reachableTalon(state, drawCount: 3)) == [5, 6, 2])
        #expect(Set(SolitaireSolver.reachableTalon(state, drawCount: 1)).count == 7)
    }

    @Test("A won game needs no moves")
    func alreadyWon() throws {
        var game = Game(layout: layout([["Kc"]], foundations: almostDone(clubsThrough: 12)))
        try game.tap(.tableau(0))
        #expect(game.status == .won)
        #expect(SolitaireSolver.solve(game, budget: 10).solution == [])
    }
}

@Suite("Solitaire: winnable deals only")
struct WinnableDealTests {

    @Test("Winnable deals are marked, proved, and the same for the same seed")
    func winnableDeals() throws {
        let game = Game.winnable(drawMode: .one, seed: 7, budget: 2_000)
        #expect(game.verifiedWinnable)
        #expect(SolitaireSolver.isWinnable(game, budget: 2_000))
        #expect(Game.winnable(drawMode: .one, seed: 7, budget: 2_000).tableau == game.tableau)

        let restored = try JSONDecoder().decode(Game.self, from: JSONEncoder().encode(game))
        #expect(restored.verifiedWinnable)
    }

    @Test("Ordinary deals aren't marked")
    func ordinaryDeals() {
        #expect(!Game(seed: 1).verifiedWinnable)
    }
}
