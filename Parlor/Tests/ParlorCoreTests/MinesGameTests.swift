import Foundation
import Testing
@testable import ParlorCore

/// Builds a game with mines exactly where a test wants them.
private func board(_ rows: Int, _ columns: Int, mines: [Position]) -> MinesGame {
    var game = MinesGame(rows: rows, columns: columns, mines: mines.count, seed: 0)
    game.layMines(at: mines)
    return game
}

private func p(_ row: Int, _ column: Int) -> Position { Position(row: row, column: column) }

private let t0 = Date(timeIntervalSince1970: 1_000)

@Suite("Mines: first tap and placement")
struct MinesPlacementTests {

    @Test("The first tap and its neighbours are never mines", arguments: MinesDifficulty.allCases)
    func firstTapIsSafe(difficulty: MinesDifficulty) {
        for seed in UInt64(0)..<200 {
            var game = MinesGame(difficulty: difficulty, seed: seed)
            let tap = p(Int(seed) % difficulty.rows, Int(seed / 3) % difficulty.columns)
            let result = game.open(tap, at: t0)

            #expect(result.outcome == .continuing)
            #expect(!game[tap].isMine)
            for neighbor in game.grid.neighbors(of: tap) {
                #expect(!game[neighbor].isMine)
            }
            // A safe 3x3 means the first tap is a zero, so it always cascades.
            #expect(game[tap].adjacentMines == 0)
            #expect(result.openedCount > 1)
        }
    }

    @Test("Places exactly the right number of mines", arguments: MinesDifficulty.allCases)
    func mineCount(difficulty: MinesDifficulty) {
        var game = MinesGame(difficulty: difficulty, seed: 42)
        game.open(p(0, 0), at: t0)
        #expect(game.minePositions.count == difficulty.mines)
    }

    @Test("Adjacent-mine numbers are correct")
    func adjacencyNumbers() {
        var game = MinesGame(difficulty: .hard, seed: 7)
        game.open(p(9, 6), at: t0)
        let mines = Set(game.minePositions)
        for position in game.grid.allPositions {
            let expected = game.grid.neighbors(of: position).filter(mines.contains).count
            #expect(game[position].adjacentMines == expected)
        }
    }

    @Test("Same seed and first tap give the same board")
    func deterministic() {
        var a = MinesGame(difficulty: .medium, seed: 1234)
        var b = MinesGame(difficulty: .medium, seed: 1234)
        a.open(p(3, 3), at: t0)
        b.open(p(3, 3), at: t0)
        #expect(a.minePositions == b.minePositions)

        var c = MinesGame(difficulty: .medium, seed: 1235)
        c.open(p(3, 3), at: t0)
        #expect(a.minePositions != c.minePositions)
    }

    @Test("A board too dense for a safe 3x3 still protects the tapped cell")
    func denseBoard() {
        var game = MinesGame(rows: 3, columns: 3, mines: 8, seed: 9)
        let result = game.open(p(1, 1), at: t0)
        #expect(!game[p(1, 1)].isMine)
        #expect(result.outcome == .won)  // The only safe cell is open.
    }
}

@Suite("Mines: opening and the cascade")
struct MinesCascadeTests {

    @Test("Opening a number opens only that cell")
    func openNumber() {
        var game = board(3, 3, mines: [p(0, 0)])
        let result = game.open(p(1, 1), at: t0)
        #expect(result.waves == [[p(1, 1)]])
        #expect(game[p(1, 1)].adjacentMines == 1)
        #expect(game.status == .playing)
    }

    @Test("A zero cascades outward in rings, each cell once")
    func cascadeWaves() {
        // One mine in the top-left corner of a 5x5. Opening the far corner
        // should open every safe cell.
        var game = board(5, 5, mines: [p(0, 0)])
        let result = game.open(p(4, 4), at: t0)

        #expect(result.outcome == .won)
        #expect(result.waves.first == [p(4, 4)])
        let all = result.waves.flatMap { $0 }
        #expect(all.count == 24)
        #expect(Set(all).count == all.count)

        // Every cell in a wave touches a zero from the wave before.
        for (k, wave) in result.waves.enumerated().dropFirst() {
            let previousZeros = result.waves[k - 1].filter { game[$0].adjacentMines == 0 }
            for cell in wave {
                #expect(previousZeros.contains { game.grid.neighbors(of: $0).contains(cell) })
            }
        }
    }

    @Test("A cascade stops at flags and leaves them flagged")
    func cascadeRespectsFlags() {
        var game = board(4, 4, mines: [p(0, 0)])
        game.toggleFlag(p(3, 0))  // A wrong flag on a safe cell.
        game.open(p(3, 3), at: t0)
        #expect(game[p(3, 0)].state == .flagged)
        #expect(game.status == .playing)  // Not won: one safe cell is still under a flag.
    }

    @Test("Tapping a flag does nothing")
    func tapFlag() {
        var game = board(3, 3, mines: [p(0, 0)])
        game.toggleFlag(p(2, 2))
        do { let check = game.open(p(2, 2), at: t0).isEmpty; #expect(check) }
        #expect(game.status == .ready)
    }
}

@Suite("Mines: flags and chording")
struct MinesFlagTests {

    @Test("Flags toggle and drive the mines-left counter")
    func flags() {
        var game = board(3, 3, mines: [p(0, 0)])
        #expect(game.minesLeft == 1)
        do { let check = game.toggleFlag(p(0, 0)); #expect(check) }
        #expect(game.minesLeft == 0)
        do { let check = game.toggleFlag(p(1, 1)); #expect(check) }
        #expect(game.minesLeft == -1)
        do { let check = game.toggleFlag(p(1, 1)); #expect(check) }
        #expect(game.minesLeft == 0)
    }

    @Test("Opened cells can't be flagged")
    func flagOpened() {
        var game = board(3, 3, mines: [p(0, 0)])
        game.open(p(1, 1), at: t0)
        do { let check = !game.toggleFlag(p(1, 1)); #expect(check) }
    }

    @Test("Chording a satisfied number opens its other neighbours")
    func chord() {
        var game = board(3, 3, mines: [p(0, 0)])
        game.open(p(1, 1), at: t0)
        game.toggleFlag(p(0, 0))
        let result = game.open(p(1, 1), at: t0)
        #expect(result.openedCount == 7)
        #expect(result.outcome == .won)
    }

    @Test("Chording an unsatisfied number does nothing")
    func chordUnsatisfied() {
        var game = board(3, 3, mines: [p(0, 0)])
        game.open(p(1, 1), at: t0)
        do { let check = game.open(p(1, 1), at: t0).isEmpty; #expect(check) }
    }

    @Test("Chording with a wrong flag sets off the real mine")
    func chordWrongFlag() {
        var game = board(3, 3, mines: [p(0, 0)])
        game.open(p(1, 1), at: t0)
        game.toggleFlag(p(2, 2))
        let result = game.open(p(1, 1), at: t0)
        #expect(result.outcome == .lost(p(0, 0)))
    }
}

@Suite("Mines: winning, losing and the timer")
struct MinesEndTests {

    @Test("Opening a mine loses, and the board then ignores moves")
    func lose() {
        var game = board(3, 3, mines: [p(0, 0), p(2, 2)])
        game.open(p(1, 1), at: t0)
        let result = game.open(p(0, 0), at: t0.addingTimeInterval(5))
        #expect(result.outcome == .lost(p(0, 0)))
        #expect(game.status == .lost(p(0, 0)))
        #expect(game.isFinished)
        do { let check = game.open(p(0, 1), at: t0).isEmpty; #expect(check) }
        do { let check = !game.toggleFlag(p(0, 1)); #expect(check) }
        #expect(game.elapsed(at: t0.addingTimeInterval(60)) == 5)
    }

    @Test("Opening every safe cell wins and flags the mines")
    func win() {
        var game = board(4, 4, mines: [p(0, 0), p(3, 3)])
        var last = MinesGame.MoveResult(waves: [], outcome: .continuing)
        for position in game.grid.allPositions where !game[position].isMine {
            if game[position].state == .covered {
                last = game.open(position, at: t0.addingTimeInterval(12))
            }
        }
        #expect(last.outcome == .won)
        #expect(game.status == .won)
        #expect(game[p(0, 0)].state == .flagged)
        #expect(game[p(3, 3)].state == .flagged)
        #expect(game.minesLeft == 0)
    }

    @Test("The timer starts on the first open and stops at the end")
    func timer() {
        var game = board(3, 3, mines: [p(0, 0)])
        #expect(game.elapsed(at: t0) == 0)
        game.toggleFlag(p(0, 0))
        #expect(game.startedAt == nil)  // Flagging doesn't start the clock.
        game.open(p(1, 1), at: t0)
        #expect(game.elapsed(at: t0.addingTimeInterval(30)) == 30)
        game.open(p(1, 1), at: t0.addingTimeInterval(42))  // Chord to win.
        #expect(game.status == .won)
        #expect(game.elapsed(at: t0.addingTimeInterval(500)) == 42)
    }
}

@Suite("Mines: saving")
struct MinesSavingTests {

    @Test("A game in progress survives encoding and decoding")
    func roundTrip() throws {
        var game = MinesGame(difficulty: .medium, seed: 99)
        game.open(p(7, 5), at: t0)
        game.toggleFlag(p(0, 0))

        let data = try JSONEncoder().encode(game)
        var restored = try JSONDecoder().decode(MinesGame.self, from: data)

        #expect(restored.cells == game.cells)
        #expect(restored.status == game.status)
        #expect(restored.startedAt == game.startedAt)
        #expect(restored.minePositions == game.minePositions)

        // And it keeps playing the same way.
        let next = game.grid.allPositions.first { !game[$0].isMine && game[$0].state == .covered }!
        do { let check = restored.open(next, at: t0) == game.open(next, at: t0); #expect(check) }
    }
}
