import Foundation
import Testing
@testable import ParlorCore

private let t0 = Date(timeIntervalSince1970: 3_000_000)
private func at(_ seconds: TimeInterval) -> Date { t0.addingTimeInterval(seconds) }

@Suite("Clocks: time away isn't time played")
struct ClockTests {

    private func startedMines() -> MinesGame {
        var game = MinesGame(difficulty: .hard, seed: 5)
        game.open(Position(row: 9, column: 6), at: t0)
        precondition(game.status == .playing)
        return game
    }

    private func startedSolitaire() throws -> SolitaireGame {
        var game = SolitaireGame(drawMode: .one, seed: 1)
        try game.draw(at: t0)
        return game
    }

    @Test("Mines stops counting while paused")
    func mines() {
        var game = startedMines()
        game.pause(at: at(10))
        #expect(game.elapsed(at: at(500)) == 10)
        game.resume(at: at(500))
        #expect(game.elapsed(at: at(505)) == 15)
    }

    @Test("Several breaks add up")
    func severalBreaks() {
        var game = startedMines()
        game.pause(at: at(10))
        game.resume(at: at(110))
        game.pause(at: at(120))
        game.resume(at: at(1_120))
        #expect(game.elapsed(at: at(1_125)) == 25)
    }

    @Test("Pausing twice keeps the first moment, and resuming twice does nothing")
    func idempotent() {
        var game = startedMines()
        game.pause(at: at(10))
        game.pause(at: at(60))
        game.resume(at: at(100))
        game.resume(at: at(200))
        #expect(game.elapsed(at: at(105)) == 15)
    }

    @Test("A move restarts a paused clock")
    func moveResumes() {
        var game = startedMines()
        game.pause(at: at(10))
        game.open(game.minePositions[0], at: at(100))
        #expect(game.pausedAt == nil)
        #expect(game.elapsed(at: at(999)) == 10)
    }

    @Test("A board nobody has touched has nothing to pause")
    func untouched() {
        var game = MinesGame(difficulty: .easy, seed: 1)
        game.pause(at: t0)
        #expect(game.pausedAt == nil)
    }

    @Test("Solitaire stops counting while paused")
    func solitaire() throws {
        var game = try startedSolitaire()
        game.pause(at: at(20))
        #expect(game.elapsed(at: at(10_000)) == 20)
        game.resume(at: at(10_000))
        #expect(game.elapsed(at: at(10_007)) == 27)
    }

    @Test("A Solitaire move restarts a paused clock")
    func solitaireMoveResumes() throws {
        var game = try startedSolitaire()
        game.pause(at: at(20))
        try game.draw(at: at(120))
        #expect(game.pausedAt == nil)
        #expect(game.elapsed(at: at(125)) == 25)
    }

    @Test("A pause survives saving and relaunching")
    func survivesSaving() throws {
        var file = SaveFile()
        file.mines = startedMines()
        file.solitaire = try startedSolitaire()
        file.pauseClocks(at: at(30))
        let loaded = try JSONDecoder().decode(SaveFile.self, from: JSONEncoder().encode(file))
        #expect(loaded.mines?.elapsed(at: at(100_000)) == 30)
        #expect(loaded.solitaire?.elapsed(at: at(100_000)) == 30)
    }

    @Test("Games saved before clocks could pause still load")
    func olderSaves() throws {
        let data = try JSONEncoder().encode(startedMines())
        let json = try #require(String(data: data, encoding: .utf8))
        #expect(!json.contains("pausedAt"))
        let loaded = try JSONDecoder().decode(MinesGame.self, from: data)
        #expect(loaded.elapsed(at: at(42)) == 42)
    }
}
