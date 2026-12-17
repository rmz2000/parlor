import Foundation
import Testing
@testable import ParlorCore

private let t0 = Date(timeIntervalSince1970: 2_000_000)

/// Plays a Mines board to a win or a loss, `seconds` after the first tap.
private func played(_ difficulty: MinesDifficulty = .easy, seed: UInt64, win: Bool,
                    seconds: TimeInterval) -> MinesGame {
    var game = MinesGame(difficulty: difficulty, seed: seed)
    game.open(game.startHint ?? Position(row: 0, column: 0), at: t0)
    let end = t0.addingTimeInterval(seconds)
    if win {
        for position in game.grid.allPositions where !game[position].isMine && game[position].state == .covered {
            game.open(position, at: end)
        }
    } else {
        game.open(game.minePositions[0], at: end)
    }
    return game
}

/// A solved Solitaire game: the first seed the solver can finish quickly.
private func solvedSolitaire() throws -> SolitaireGame {
    for seed in UInt64(1)...200 {
        let game = SolitaireGame(drawMode: .one, seed: seed)
        if let solution = SolitaireSolver.solve(game, budget: 2_000).solution {
            return try SolitaireSolver.replay(solution, on: game)
        }
    }
    throw CancellationError()
}

/// What an app relaunch does to the stats: write them out and read them back.
private func relaunched(_ stats: StatsBook) throws -> StatsBook {
    try JSONDecoder().decode(StatsBook.self, from: JSONEncoder().encode(stats))
}

@Suite("Results: personal bests")
struct PersonalBestTests {

    @Test("Times: lower is better")
    func times() {
        #expect(PersonalBest.time(52, previousBest: nil) == .first)
        #expect(PersonalBest.time(45, previousBest: 52) == .improved(margin: 7))
        #expect(PersonalBest.time(52, previousBest: 52) == .matched)
        #expect(PersonalBest.time(60, previousBest: 52) == .behind(margin: 8, best: 52))
    }

    @Test("Scores: higher is better")
    func scores() {
        #expect(PersonalBest.score(4_600, previousBest: nil) == .first)
        #expect(PersonalBest.score(5_000, previousBest: 4_600) == .improved(margin: 400))
        #expect(PersonalBest.score(4_600, previousBest: 4_600) == .matched)
        #expect(PersonalBest.score(900, previousBest: 4_600) == .behind(margin: 3_700, best: 4_600))
    }

    @Test("Places: 1st is best")
    func places() {
        #expect(PersonalBest.place(3, previousBest: nil) == .first)
        #expect(PersonalBest.place(1, previousBest: 2) == .improved(margin: 1))
        #expect(PersonalBest.place(4, previousBest: 2) == .behind(margin: 2, best: 2))
    }

    @Test("Only a result that is behind isn't a best")
    func isBest() {
        #expect(PersonalBest.first.isBest)
        #expect(PersonalBest.improved(margin: 1).isBest)
        #expect(PersonalBest.matched.isBest)
        #expect(!PersonalBest.behind(margin: 1, best: 0).isBest)
    }
}

@Suite("Results: Mines")
struct MinesResultTests {

    @Test("A win cleared the whole board; a loss part of it")
    func clearedFraction() {
        let won = played(seed: 11, win: true, seconds: 40)
        #expect(won.status == .won)
        #expect(won.clearedFraction == 1)
        #expect(won.safeCellsOpened == won.safeCellCount)

        let lost = played(seed: 11, win: false, seconds: 40)
        guard case .lost = lost.status else {
            Issue.record("Expected a loss")
            return
        }
        #expect(lost.clearedFraction > 0 && lost.clearedFraction < 1)
        #expect(lost.safeCellsOpened == lost.openedCount - lost.cells.filter { $0.isMine && $0.state == .opened }.count)
    }

    @Test("The best before a win decides new best or not, and the record updates once")
    func bests() throws {
        var stats = StatsBook()
        let first = played(seed: 1, win: true, seconds: 60)
        #expect(PersonalBest.time(first.elapsed(at: first.finishedAt!), previousBest: stats.mines(.easy).bestTime) == .first)
        stats.recordMines(first)

        let slower = played(seed: 2, win: true, seconds: 75)
        #expect(PersonalBest.time(75, previousBest: stats.mines(.easy).bestTime) == .behind(margin: 15, best: 60))
        stats.recordMines(slower)
        #expect(stats.mines(.easy).bestTime == 60)

        let faster = played(seed: 3, win: true, seconds: 48)
        #expect(PersonalBest.time(48, previousBest: stats.mines(.easy).bestTime) == .improved(margin: 12))
        stats.recordMines(faster)
        #expect(stats.mines(.easy).bestTime == 48)
        #expect(stats.mines(.easy).won == 3)

        let loss = played(seed: 4, win: false, seconds: 20)
        stats.recordMines(loss)
        #expect(stats.mines(.easy).played == 4)
        #expect(stats.mines(.easy).won == 3)
        #expect(stats.mines(.easy).bestTime == 48)
    }
}

@Suite("Results: recorded once, even across a relaunch")
struct RecordedOnceTests {

    @Test("Mines")
    func mines() throws {
        var stats = StatsBook()
        let game = played(seed: 5, win: true, seconds: 30)
        stats.recordMines(game)
        stats = try relaunched(stats)
        stats.recordMines(game)
        #expect(stats.mines(.easy).played == 1)
        #expect(stats.mines(.easy).won == 1)
    }

    @Test("Solitaire")
    func solitaire() throws {
        var stats = StatsBook()
        let game = try solvedSolitaire()
        #expect(game.status == .won)
        stats.recordSolitaire(game)
        stats = try relaunched(stats)
        stats.recordSolitaire(game)
        #expect(stats.solitaire.played == 1)
        #expect(stats.solitaire.won == 1)
        #expect(stats.solitaire.fewestMoves == game.moves)
    }

    @Test("Pinball")
    func pinball() throws {
        var stats = StatsBook()
        stats.recordPinball(score: 4_600, gameID: "a")
        stats = try relaunched(stats)
        stats.recordPinball(score: 4_600, gameID: "a")
        #expect(stats.pinball.games == 1)
        stats.recordPinball(score: 2_000, gameID: "b")
        #expect(stats.pinball.games == 2)
        #expect(stats.pinball.bestScore == 4_600)
    }

    @Test("Blackjack runs")
    func blackjack() throws {
        var stats = StatsBook()
        var rules = BlackjackGame.Rules.standard
        rules.startingChips = 10
        var game = BlackjackGame(rules: rules, seed: 1)
        while game.ending == nil {
            try game.deal(bet: 10)
            while game.phase == .playerTurn { try game.stand() }
        }
        stats.recordBlackjackRun(game)
        stats = try relaunched(stats)
        stats.recordBlackjackRun(game)
        #expect(stats.blackjack.shoes == 1)
    }

    @Test("Poker tournaments")
    func poker() throws {
        var stats = StatsBook()
        var table = PokerTable(seed: 2)
        while table.phase != .finished {
            try table.startHand()
            while table.phase == .playerTurn { try table.act(.allIn) }
        }
        stats.recordPokerTournament(table)
        stats = try relaunched(stats)
        stats.recordPokerTournament(table)
        #expect(stats.poker.tournaments == 1)
    }
}

@Suite("Mines: switching difficulty")
struct MinesSwitchingTests {

    private func fileWithEasyUnderWay() -> SaveFile {
        var file = SaveFile()
        var game = MinesGame(difficulty: .easy, seed: 11)
        game.open(Position(row: 4, column: 4), at: t0)
        precondition(game.status == .playing)
        file.mines = game
        return file
    }

    @Test("A game in progress is kept, and comes back as it was")
    func comesBack() {
        var file = fileWithEasyUnderWay()
        let cells = file.mines?.cells
        file.switchMines(to: .hard, at: t0.addingTimeInterval(20))
        #expect(file.minesDifficulty == .hard)
        #expect(file.mines?.status == .ready)
        #expect(file.mines?.difficulty == .hard)

        file.switchMines(to: .easy, at: t0.addingTimeInterval(900))
        #expect(file.mines?.cells == cells)
        #expect(file.mines?.status == .playing)
        #expect(file.parkedMines.isEmpty)
    }

    @Test("Switching records nothing")
    func noLoss() {
        var file = fileWithEasyUnderWay()
        let before = file.stats
        file.switchMines(to: .medium, at: t0)
        #expect(file.stats == before)
    }

    @Test("A game that's put aside doesn't keep timing")
    func paused() {
        var file = fileWithEasyUnderWay()
        file.switchMines(to: .hard, at: t0.addingTimeInterval(20))
        #expect(file.parkedMines["easy"]?.elapsed(at: t0.addingTimeInterval(9_999)) == 20)
    }

    @Test("Untouched and finished boards aren't kept")
    func nothingToKeep() {
        var file = SaveFile()
        file.mines = MinesGame(difficulty: .easy, seed: 1)
        file.switchMines(to: .hard, at: t0)
        #expect(file.parkedMines.isEmpty)
    }

    @Test("Parked games survive a relaunch")
    func relaunch() throws {
        var file = fileWithEasyUnderWay()
        file.switchMines(to: .hard, at: t0.addingTimeInterval(20))
        let loaded = try JSONDecoder().decode(SaveFile.self, from: JSONEncoder().encode(file))
        #expect(loaded.parkedMines["easy"]?.status == .playing)
    }
}

@Suite("Solitaire: Draw 1 and Draw 3 are kept apart")
struct SolitaireModeStatsTests {

    private func won(_ mode: SolitaireGame.DrawMode, seconds: TimeInterval) throws -> SolitaireGame {
        // One king away from done, finished `seconds` after the first move.
        var layout = SolitaireGame.Layout()
        for suit in Suit.allCases {
            let ranks = ["A", "2", "3", "4", "5", "6", "7", "8", "9", "10", "J", "Q", "K"]
            let letter = ["clubs": "c", "diamonds": "d", "hearts": "h", "spades": "s"]["\(suit)"]!
            layout.foundations[suit.rawValue] = ranks.enumerated().map {
                Card($1 + letter, id: suit.rawValue * 13 + $0)!
            }
        }
        let last = layout.foundations[0].removeLast()
        let queen = layout.foundations[0].removeLast()
        layout.tableau[0] = [.init(card: last, isFaceUp: true), .init(card: queen, isFaceUp: true)]
        var game = SolitaireGame(layout: layout, drawMode: mode)
        // Two real games never start at the same instant.
        let start = t0.addingTimeInterval(Double(mode.rawValue))
        try game.move(from: .tableau(0), index: 1, to: .foundation(queen.suit), at: start)
        try game.move(from: .tableau(0), index: 0, to: .foundation(last.suit),
                      at: start.addingTimeInterval(seconds))
        precondition(game.status == .won)
        return game
    }

    @Test("Each mode keeps its own best time")
    func separateBests() throws {
        var stats = StatsBook()
        stats.recordSolitaire(try won(.one, seconds: 60))
        stats.recordSolitaire(try won(.three, seconds: 300))
        #expect(stats.solitaire(.one).bestTime == 60)
        #expect(stats.solitaire(.three).bestTime == 300)
        #expect(stats.solitaire(.one).won == 1)
        #expect(stats.solitaire(.three).won == 1)
    }

    @Test("Records from before the split count as Draw 1")
    func olderStats() throws {
        let json = #"{"solitaire":{"played":4,"won":2,"bestTime":36,"fewestMoves":198}}"#
        let stats = try JSONDecoder().decode(StatsBook.self, from: Data(json.utf8))
        #expect(stats.solitaire(.one).bestTime == 36)
        #expect(stats.solitaire(.three).bestTime == nil)
    }

    @Test("The home screen names Draw 3 when that's the only best")
    func launcherLine() throws {
        var stats = StatsBook()
        stats.recordSolitaire(try won(.three, seconds: 300))
        #expect(LauncherLine.solitaire(stats: stats) == "Best 5:00 · Draw 3")
    }
}

@Suite("Home screen: today's daily")
struct DailyLineTests {

    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        return calendar
    }

    private func line(_ daily: MinesGame?) -> String {
        LauncherLine.mines(stats: StatsBook(), difficulty: .easy, daily: daily, now: t0, calendar: calendar)
    }

    @Test("Ready until you open a cell, then in progress")
    func states() {
        var daily = MinesGame.daily(for: t0, calendar: calendar)
        #expect(line(nil) == "Daily ready")
        #expect(line(daily) == "Daily ready")
        daily.open(daily.startHint!, at: t0)
        #expect(daily.status == .playing)
        #expect(line(daily) == "Daily in progress")
    }

    @Test("Yesterday's unfinished board doesn't count as today's")
    func yesterday() {
        var daily = MinesGame.daily(for: t0.addingTimeInterval(-86_400), calendar: calendar)
        daily.open(daily.startHint!, at: t0)
        #expect(line(daily) == "Daily ready")
    }
}
