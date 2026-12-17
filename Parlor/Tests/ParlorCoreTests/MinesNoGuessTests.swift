import Foundation
import Testing
@testable import ParlorCore

private func p(_ row: Int, _ column: Int) -> Position { Position(row: row, column: column) }

@Suite("Mines: no-guess boards and the solver")
struct MinesNoGuessTests {

    @Test("The solver clears a board that needs only simple logic")
    func solvesEasyBoard() {
        // One corner mine: opening the far corner reveals everything.
        let grid = GridGeometry(rows: 5, columns: 5)
        #expect(MinesSolver.canSolve(grid: grid, mines: [p(0, 0)], start: p(4, 4)))
    }

    @Test("The solver refuses a true 50/50")
    func refusesCoinFlip() {
        // A 2x3 strip with one mine in the top row's last two cells, and
        // nothing that can tell them apart.
        //   . . ?
        //   . . ?   (start bottom-left; mine at (0,2), (1,2) safe)
        // The 1s at column 1 touch both column-2 cells equally.
        let grid = GridGeometry(rows: 2, columns: 3)
        #expect(!MinesSolver.canSolve(grid: grid, mines: [p(0, 2)], start: p(1, 0)))
    }

    @Test("The solver never opens a mine or flags a safe cell on random boards")
    func solverIsSound() {
        // The solver asserts on any wrong move, so simply running it over
        // many random layouts checks that every rule is sound.
        let difficulty = MinesDifficulty.hard
        let grid = GridGeometry(rows: difficulty.rows, columns: difficulty.columns)
        var generator = SeededGenerator(seed: 2026)
        let start = p(difficulty.rows / 2, difficulty.columns / 2)
        var safe = Set(grid.neighbors(of: start))
        safe.insert(start)
        let candidates = grid.allPositions.filter { !safe.contains($0) }
        for _ in 0..<300 {
            var pool = candidates
            generator.shuffle(&pool)
            _ = MinesSolver.canSolve(grid: grid, mines: Set(pool.prefix(difficulty.mines)), start: start)
        }
    }

    @Test("No-guess boards are verified and solvable", arguments: MinesDifficulty.allCases)
    func noGuessBoards(difficulty: MinesDifficulty) {
        var verified = 0
        let samples = 20
        for seed in UInt64(0)..<UInt64(samples) {
            var game = MinesGame(difficulty: difficulty, seed: seed, noGuess: true)
            let start = p(difficulty.rows / 2, difficulty.columns / 2)
            game.open(start, at: Date())
            if game.verifiedNoGuess {
                verified += 1
                #expect(MinesSolver.canSolve(grid: game.grid, mines: Set(game.minePositions), start: start))
            }
        }
        // Generation should essentially always find a no-guess layout.
        #expect(verified == samples)
    }
}

@Suite("Mines: daily board")
struct MinesDailyTests {

    private let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        return calendar
    }()

    private func date(_ text: String) -> Date {
        ISO8601DateFormatter().date(from: text)!
    }

    @Test("Everyone gets the same board on the same day")
    func sameDaySameBoard() {
        let morning = MinesGame.daily(for: date("2026-12-16T07:00:00Z"), calendar: calendar)
        let evening = MinesGame.daily(for: date("2026-12-16T22:30:00Z"), calendar: calendar)
        #expect(morning.dailyID == "2026-12-16")
        #expect(morning.minePositions == evening.minePositions)
    }

    @Test("A different day gives a different board")
    func differentDay() {
        let today = MinesGame.daily(for: date("2026-12-16T12:00:00Z"), calendar: calendar)
        let tomorrow = MinesGame.daily(for: date("2026-12-17T12:00:00Z"), calendar: calendar)
        #expect(today.minePositions != tomorrow.minePositions)
    }

    @Test("The daily board is medium, no-guess, and its start cell cascades")
    func dailyShape() throws {
        var game = MinesGame.daily(for: date("2026-12-16T12:00:00Z"), calendar: calendar)
        let start = try #require(game.startHint)
        #expect(game.grid == GridGeometry(rows: 14, columns: 10))
        #expect(game.mineCount == 24)
        #expect(game.verifiedNoGuess)
        #expect(game.status == .ready)

        let result = game.open(start, at: Date())
        #expect(result.outcome == .continuing)
        #expect(result.openedCount > 1)
    }

    @Test("Until the start cell is opened, no other cell can be")
    func firstOpenMustBeTheStartCell() throws {
        let fresh = MinesGame.daily(for: date("2026-12-16T12:00:00Z"), calendar: calendar)
        let start = try #require(fresh.startHint)
        for position in fresh.grid.allPositions where position != start {
            var game = fresh
            let result = game.open(position, at: Date())
            #expect(result.isEmpty)
            #expect(game.status == .ready)
            #expect(game.startedAt == nil)
            #expect(game.cells == fresh.cells)
        }
    }

    @Test("Flags can't be placed until the start cell is opened")
    func noFlagsBeforeTheStart() throws {
        var game = MinesGame.daily(for: date("2026-12-16T12:00:00Z"), calendar: calendar)
        let start = try #require(game.startHint)
        let corner = Position(row: 0, column: 0)
        let flaggedStart = game.toggleFlag(start)
        let flaggedCorner = game.toggleFlag(corner)
        #expect(!flaggedStart)
        #expect(!flaggedCorner)
        #expect(game.flagCount == 0)

        game.open(start, at: Date())
        let covered = try #require(game.grid.allPositions.first { game[$0].state == .covered })
        let flaggedAfter = game.toggleFlag(covered)
        #expect(flaggedAfter)
    }

    @Test("A flag left on the start cell by an older version can be removed")
    func olderSaveWithAFlaggedStartCell() throws {
        let fresh = MinesGame.daily(for: date("2026-12-16T12:00:00Z"), calendar: calendar)
        let start = try #require(fresh.startHint)
        var json = try #require(
            JSONSerialization.jsonObject(with: JSONEncoder().encode(fresh)) as? [String: Any])
        var cells = try #require(json["cells"] as? [[String: Any]])
        cells[fresh.grid.index(of: start)]["state"] = "flagged"
        json["cells"] = cells
        var game = try JSONDecoder().decode(
            MinesGame.self, from: JSONSerialization.data(withJSONObject: json))

        #expect(game[start].state == .flagged)
        let unflagged = game.toggleFlag(start)
        #expect(unflagged)
        #expect(game[start].state == .covered)
        let result = game.open(start, at: Date())
        #expect(result.openedCount > 1)
    }

    @Test("The daily board doesn't change between app runs")
    func stableAcrossRuns() {
        // Locks today's layout. If this fails, a code change would give
        // players a different daily board from everyone else's.
        let game = MinesGame.daily(for: date("2026-12-16T12:00:00Z"), calendar: calendar)
        let fingerprint = game.minePositions.map { $0.row * 10 + $0.column }
        #expect(fingerprint == DailyFingerprint.dec16)
    }
}

/// Recorded from the first run of the generator. See `stableAcrossRuns`.
enum DailyFingerprint {
    static let dec16 = [17, 18, 22, 25, 40, 49, 51, 55, 59, 71, 88, 92, 93, 95, 96, 97, 102, 109, 114, 123, 133, 136, 137, 138]
}

@Suite("Seeded generator")
struct SeededGeneratorTests {

    @Test("Matches the published SplitMix64 reference values")
    func referenceValues() {
        var generator = SeededGenerator(seed: 0)
        #expect(generator.next() == 0xE220_A839_7B1D_CDAF)
        #expect(generator.next() == 0x6E78_9E6A_A1B9_65F4)
        #expect(generator.next() == 0x06C4_5D18_8009_454F)
    }

    @Test("nextInt stays in range and covers it")
    func boundedInts() {
        var generator = SeededGenerator(seed: 5)
        var seen = Set<Int>()
        for _ in 0..<2_000 {
            let value = generator.nextInt(upperBound: 7)
            #expect((0..<7).contains(value))
            seen.insert(value)
        }
        #expect(seen.count == 7)
    }

    @Test("Stable seeds are stable")
    func stableSeed() {
        // FNV-1a reference: the empty string hashes to the offset basis.
        #expect(SeededGenerator.stableSeed("") == 0xCBF2_9CE4_8422_2325)
        #expect(SeededGenerator.stableSeed("a") == 0xAF63_DC4C_8601_EC8C)
    }
}
