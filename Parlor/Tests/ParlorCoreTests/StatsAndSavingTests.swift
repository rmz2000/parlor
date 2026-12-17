import Foundation
import Testing
@testable import ParlorCore

private let t0 = Date(timeIntervalSince1970: 1_000_000)
private let english = Locale(identifier: "en_US")

private let utc: Calendar = {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "UTC")!
    return calendar
}()

private func day(_ text: String) -> Date {
    ISO8601DateFormatter().date(from: text + "T12:00:00Z")!
}

/// Plays a Mines game to a win or a loss, finishing `seconds` after the first tap.
private func finished(_ start: MinesGame, win: Bool, seconds: TimeInterval) -> MinesGame {
    var game = start
    let first = game.startHint ?? Position(row: 0, column: 0)
    game.open(first, at: t0)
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

private func minesGame(_ difficulty: MinesDifficulty = .easy, seed: UInt64, win: Bool, seconds: TimeInterval) -> MinesGame {
    finished(MinesGame(difficulty: difficulty, seed: seed), win: win, seconds: seconds)
}

private func daily(_ date: String, win: Bool, seconds: TimeInterval = 90) -> MinesGame {
    finished(MinesGame.daily(for: day(date), calendar: utc), win: win, seconds: seconds)
}

/// Heads-up poker hand where you go all in and get called. By default you
/// hold aces against kings, which wins the tournament.
private func wonPokerHand(playerHolds: String = "Ac Ad", opponentHolds: String = "Kc Kd") throws -> PokerTable {
    let mine = playerHolds.split(separator: " "), theirs = opponentHolds.split(separator: " ")
    var config = PokerTable.Config.standard
    config.opponents = 1
    config.levels = [.init(5, 10)]
    config.startingStack = 500
    var table = PokerTable(config: config, seed: 1)
    table.setButtonForNextHand(0)
    // Dealt from the left of the button: the opponent first.
    let deck = [theirs[0], mine[0], theirs[1], mine[1]].map(String.init) + ["2s", "7h", "9c", "4d", "Js"]
    table.testingDeck = deck.enumerated().map { Card($1, id: $0)! }
    table.testingOpponentActions = [.call]
    try table.startHand()
    try table.act(.allIn)
    return table
}

@Suite("Stats: Mines")
struct MinesStatsTests {

    @Test("Wins set best times and streaks; a loss ends the streak")
    func winsAndLosses() {
        var stats = StatsBook()
        stats.recordMines(minesGame(seed: 1, win: true, seconds: 42))
        #expect(stats.mines(.easy) == .init(played: 1, won: 1, bestTime: 42, currentStreak: 1, bestStreak: 1))

        stats.recordMines(minesGame(seed: 2, win: true, seconds: 30))
        stats.recordMines(minesGame(seed: 3, win: true, seconds: 55))
        #expect(stats.mines(.easy).bestTime == 30)
        #expect(stats.mines(.easy).currentStreak == 3)

        stats.recordMines(minesGame(seed: 4, win: false, seconds: 10))
        #expect(stats.mines(.easy) == .init(played: 4, won: 3, bestTime: 30, currentStreak: 0, bestStreak: 3))
        #expect(stats.mines(.hard) == .init())
    }

    @Test("Recording the same game twice counts it once")
    func noDoubleCounting() {
        var stats = StatsBook()
        let game = minesGame(seed: 1, win: true, seconds: 42)
        stats.recordMines(game)
        stats.recordMines(game)
        #expect(stats.mines(.easy).played == 1)
    }

    @Test("Untouched boards are ignored; abandoned ones count as losses")
    func abandoned() {
        var stats = StatsBook()
        stats.recordMines(MinesGame(difficulty: .easy, seed: 1))
        #expect(stats.mines(.easy).played == 0)

        var started = MinesGame(difficulty: .easy, seed: 2)
        started.open(Position(row: 0, column: 0), at: t0)
        stats.recordMines(started)
        #expect(stats.mines(.easy).played == 1)
        #expect(stats.mines(.easy).won == 0)
    }

    @Test("Daily boards don't count towards Medium's records")
    func dailySeparate() {
        var stats = StatsBook()
        stats.recordMines(daily("2026-12-16", win: true))
        #expect(stats.mines(.medium).played == 0)
        #expect(stats.daily.results["2026-12-16"] == .init(won: true, time: 90))
    }
}

@Suite("Stats: daily streaks")
struct DailyStatsTests {

    @Test("One attempt per day")
    func oneAttempt() {
        var stats = StatsBook()
        stats.recordMines(daily("2026-12-16", win: false))
        stats.recordMines(daily("2026-12-16", win: true))
        #expect(stats.daily.results["2026-12-16"]?.won == false)
    }

    @Test("Streaks count solved days in a row, and survive until the day is over")
    func streaks() {
        var stats = StatsBook()
        for date in ["2026-12-14", "2026-12-15", "2026-12-16"] {
            stats.recordMines(daily(date, win: true))
        }
        #expect(stats.daily.streak(today: day("2026-12-16"), calendar: utc) == 3)
        // The 17th isn't played yet: the streak still stands.
        #expect(stats.daily.streak(today: day("2026-12-17"), calendar: utc) == 3)
        // The 17th was missed entirely: gone by the 18th.
        #expect(stats.daily.streak(today: day("2026-12-18"), calendar: utc) == 0)
        #expect(stats.daily.bestStreak == 3)
    }

    @Test("A loss breaks the streak")
    func lossBreaks() {
        var stats = StatsBook()
        stats.recordMines(daily("2026-12-14", win: true))
        stats.recordMines(daily("2026-12-15", win: false))
        stats.recordMines(daily("2026-12-16", win: true))
        #expect(stats.daily.streak(today: day("2026-12-16"), calendar: utc) == 1)
    }

    @Test("Streaks carry across month and year ends")
    func acrossBoundaries() {
        var stats = StatsBook()
        for date in ["2026-11-30", "2026-12-01", "2026-12-31", "2027-01-01"] {
            stats.recordMines(daily(date, win: true))
        }
        #expect(stats.daily.streak(today: day("2026-12-01"), calendar: utc) == 2)
        #expect(stats.daily.streak(today: day("2027-01-01"), calendar: utc) == 2)
    }
}

@Suite("Stats: card games")
struct CardStatsTests {

    @Test("Blackjack rounds are recorded once, with blackjacks and the biggest win")
    func blackjack() throws {
        let cards = ["As", "9d", "Kh", "7c"].enumerated().map { Card($1, id: $0)! }
        var game = BlackjackGame(rules: .standard, shoe: Shoe(arranged: cards))
        var stats = StatsBook()

        try game.deal(bet: 100)
        stats.recordBlackjack(game)
        stats.recordBlackjack(game)
        #expect(stats.blackjack.rounds == 1)
        #expect(stats.blackjack.handsWon == 1)
        #expect(stats.blackjack.handsLost == 0)
        #expect(stats.blackjack.blackjacks == 1)
        #expect(stats.blackjack.biggestWin == 150)
    }

    @Test("Finished Blackjack runs record the best and average shoe, once each")
    func blackjackRuns() throws {
        var stats = StatsBook()
        var rules = BlackjackGame.Rules.standard
        rules.startingChips = 10
        // A bust ends a 10-chip run with nothing.
        var broke = BlackjackGame(rules: rules, shoe: Shoe(arranged: ["10s", "10d", "6h", "6c", "9h"]
            .enumerated().map { Card($1, id: $0)! }))
        try broke.deal(bet: 10)
        stats.recordBlackjackRun(broke)  // Not over yet: the player is still to act.
        #expect(stats.blackjack.shoes == 0)
        try broke.hit()
        stats.recordBlackjackRun(broke)
        stats.recordBlackjackRun(broke)
        // A blackjack takes another 10-chip run to 25, and the arranged shoe is then empty.
        var lucky = BlackjackGame(rules: rules, shoe: Shoe(arranged: ["As", "9d", "Kh", "7c"]
            .enumerated().map { Card($1, id: $0)! }))
        try lucky.deal(bet: 10)
        #expect(lucky.ending != nil)
        stats.recordBlackjackRun(lucky)

        #expect(stats.blackjack.shoes == 2)
        #expect(stats.blackjack.bestShoe == 25)
        #expect(stats.blackjack.averageShoe == 12)
        #expect(LauncherLine.blackjack(stats: stats, game: nil, locale: english) == "Best shoe 25")
    }

    @Test("Rounds still in play aren't recorded")
    func blackjackUnsettled() throws {
        let cards = ["10s", "6d", "7h", "Kc"].enumerated().map { Card($1, id: $0)! }
        var game = BlackjackGame(rules: .standard, shoe: Shoe(arranged: cards))
        var stats = StatsBook()
        try game.deal(bet: 10)
        stats.recordBlackjack(game)
        stats.recordBlackjackRun(game)
        #expect(stats.blackjack.rounds == 0)
        #expect(stats.blackjack.shoes == 0)
    }

    @Test("Poker hands record wins, the biggest pot and the best winning hand")
    func poker() throws {
        let table = try wonPokerHand()
        #expect(table.lastHand == .init(number: 1, putIn: 500, won: 1_000, returned: 0,
                                        shownHand: table.lastHand?.shownHand))
        var stats = StatsBook()
        stats.recordPoker(table)
        stats.recordPoker(table)
        #expect(stats.poker.hands == 1)
        #expect(stats.poker.handsWon == 1)
        #expect(stats.poker.biggestPot == 1_000)
        #expect(stats.poker.bestWinningHand?.category == .pair)
    }

    @Test("Losing an all-in that was too big to call isn't a big pot")
    func returnedChipsArentAPot() throws {
        var config = PokerTable.Config.standard
        config.opponents = 1
        config.levels = [.init(5, 10)]
        config.startingStack = 500
        var table = PokerTable(config: config, seed: 1)
        table.setStack(200, seat: 1)
        table.setButtonForNextHand(0)
        // Kings against aces: you shove 500, they can only call 200.
        table.testingDeck = "Ac Kc Ad Kd 2s 7h 9c 4d Js".split(separator: " ").enumerated()
            .map { Card(String($1), id: $0)! }
        table.testingOpponentActions = [.call]
        try table.startHand()
        try table.act(.allIn)
        #expect(table.lastHand?.returned == 300)
        #expect(table.lastHand?.net == -200)
        var stats = StatsBook()
        stats.recordPoker(table)
        #expect(stats.poker.biggestPot == 0)
    }

    @Test("Finished tournaments record places, wins and the average, once each")
    func pokerTournaments() throws {
        var stats = StatsBook()
        #expect(LauncherLine.poker(stats: stats, table: nil) == nil)

        let lost = try wonPokerHand(playerHolds: "Kc Kd", opponentHolds: "Ac Ad")
        #expect(lost.result?.place == 2)
        stats.recordPokerTournament(lost)
        stats.recordPokerTournament(lost)
        #expect(stats.poker.tournaments == 1)
        #expect(LauncherLine.poker(stats: stats, table: nil) == "Best 2nd")

        let won = try wonPokerHand()
        stats.recordPokerTournament(won)
        #expect(stats.poker.tournaments == 2)
        #expect(stats.poker.firstPlaces == 1)
        #expect(stats.poker.bestPlace == 1)
        #expect(stats.poker.averagePlace == 1.5)
        #expect(LauncherLine.poker(stats: stats, table: nil) == "Won 1 of 2")
    }
}

@Suite("Launcher lines")
struct LauncherLineTests {

    @Test("Durations read like a stopwatch", arguments: [
        (5.0, "0:05"), (102.9, "1:42"), (725, "12:05"), (3723, "1:02:03"), (-3, "0:00"),
    ])
    func durations(seconds: TimeInterval, text: String) {
        #expect(ParlorFormat.duration(seconds) == text)
    }

    @Test("Mines: daily status, then a streak or the best time")
    func minesLine() {
        var stats = StatsBook()
        let today = day("2026-12-16")
        #expect(LauncherLine.mines(stats: stats, difficulty: .easy, now: today, calendar: utc) == "Daily ready")

        stats.recordMines(minesGame(seed: 1, win: true, seconds: 102))
        #expect(LauncherLine.mines(stats: stats, difficulty: .easy, now: today, calendar: utc)
                == "Daily ready · Best 1:42")

        stats.recordMines(daily("2026-12-16", win: true, seconds: 125))
        #expect(LauncherLine.mines(stats: stats, difficulty: .easy, now: today, calendar: utc)
                == "Daily 2:05 · Best 1:42")

        stats.recordMines(daily("2026-12-14", win: true))
        stats.recordMines(daily("2026-12-15", win: true))
        #expect(LauncherLine.mines(stats: stats, difficulty: .easy, now: today, calendar: utc)
                == "Daily 2:05 · 3-day streak")
    }

    @Test("Mines: a lost daily reads as missed")
    func minesMissed() {
        var stats = StatsBook()
        stats.recordMines(daily("2026-12-16", win: false))
        #expect(LauncherLine.mines(stats: stats, difficulty: .easy, now: day("2026-12-16"), calendar: utc)
                == "Daily missed")
    }

    @Test("Blackjack: the run in progress, or the best shoe")
    func blackjackLine() throws {
        var game = BlackjackGame(seed: 1)
        #expect(LauncherLine.blackjack(stats: StatsBook(), game: game, locale: english) == nil)
        repeat { try game.deal(bet: 10) } while game.phase != .playerTurn
        #expect(LauncherLine.blackjack(stats: StatsBook(), game: game, locale: english)
                == "Hand \(game.handsPlayed) · \(ParlorFormat.chips(game.chipsIncludingBets, locale: english))")
    }

    @Test("Poker: the tournament in progress")
    func pokerLine() throws {
        var table = PokerTable(seed: 3)
        #expect(LauncherLine.poker(stats: StatsBook(), table: table) == nil)
        try table.startHand()
        #expect(LauncherLine.poker(stats: StatsBook(), table: table) == "Hand 1 · 5 left")
    }

    @Test("Places and signed chips read naturally")
    func words() {
        #expect([1, 2, 3, 4, 5, 11, 12, 13, 21, 22].map(ParlorFormat.place)
                == ["1st", "2nd", "3rd", "4th", "5th", "11th", "12th", "13th", "21st", "22nd"])
        #expect(ParlorFormat.signedChips(240, locale: english) == "+240")
        #expect(ParlorFormat.signedChips(-1_000, locale: english) == "\u{2212}1,000")
        #expect(ParlorFormat.signedChips(0) == "Even")
    }
}

@Suite("Saving")
struct SavingTests {

    private func temporaryStore() -> SaveStore {
        SaveStore(directory: FileManager.default.temporaryDirectory
            .appendingPathComponent("parlor-tests-\(UUID().uuidString)", isDirectory: true))
    }

    /// A save with every game mid-play.
    private func busySave() throws -> SaveFile {
        var file = SaveFile()
        file.stats.recordMines(minesGame(seed: 1, win: true, seconds: 42))
        file.minesDifficulty = .hard

        var mines = MinesGame(difficulty: .hard, seed: 5)
        mines.open(Position(row: 9, column: 6), at: t0)
        file.mines = mines
        file.dailyMines = MinesGame.daily(for: day("2026-12-16"), calendar: utc)

        let cards = ["10s", "6d", "7h", "Kc"].enumerated().map { Card($1, id: $0)! }
        var blackjack = BlackjackGame(rules: .standard, shoe: Shoe(arranged: cards))
        try blackjack.deal(bet: 100)
        file.blackjack = blackjack

        var poker = PokerTable(seed: 3)
        repeat { try poker.startHand() } while poker.phase != .playerTurn
        file.poker = poker
        return file
    }

    @Test("A first launch starts fresh")
    func fresh() {
        let (file, outcome) = temporaryStore().load()
        #expect(outcome == .fresh)
        #expect(file.blackjack == nil && file.poker == nil)
    }

    @Test("Everything comes back exactly, mid-game")
    func roundTrip() throws {
        let store = temporaryStore()
        let original = try busySave()
        try store.save(original)
        let (loaded, outcome) = store.load()

        #expect(outcome == .loaded)
        #expect(loaded.stats == original.stats)
        #expect(loaded.minesDifficulty == .hard)
        #expect(loaded.mines?.cells == original.mines?.cells)
        #expect(loaded.dailyMines?.minePositions == original.dailyMines?.minePositions)
        #expect(loaded.blackjack?.hands == original.blackjack?.hands)
        #expect(loaded.blackjack?.chips == 900)
        #expect(loaded.poker?.seats == original.poker?.seats)
        #expect(loaded.poker?.level == original.poker?.level)
    }

    @Test("Saving again replaces the previous save")
    func overwrite() throws {
        let store = temporaryStore()
        var file = SaveFile()
        try store.save(file)
        file.minesDifficulty = .medium
        try store.save(file)
        #expect(store.load().file.minesDifficulty == .medium)
    }

    @Test("A damaged file is moved aside, not deleted, and the app starts fresh")
    func damaged() throws {
        let store = temporaryStore()
        try store.save(SaveFile())
        let garbage = Data("{ not json".utf8)
        try garbage.write(to: store.fileURL)

        let (file, outcome) = store.load()
        guard case .unreadable(let backup) = outcome else {
            Issue.record("Expected unreadable, got \(outcome)")
            return
        }
        #expect(try Data(contentsOf: backup) == garbage)
        #expect(!FileManager.default.fileExists(atPath: store.fileURL.path))
        #expect(file.stats == StatsBook())
    }

    @Test("A save from a newer app version is kept safe, not overwritten")
    func newerVersion() throws {
        let store = temporaryStore()
        try store.save(SaveFile())
        var json = try JSONSerialization.jsonObject(with: Data(contentsOf: store.fileURL)) as! [String: Any]
        json["version"] = 99
        let newer = try JSONSerialization.data(withJSONObject: json)
        try newer.write(to: store.fileURL)

        guard case .unreadable(let backup) = store.load().outcome else {
            Issue.record("Expected unreadable")
            return
        }
        #expect(try Data(contentsOf: backup) == newer)
    }

    @Test("An unreadable game is dropped alone", arguments: [
        "poker", "blackjack",
    ])
    func droppedSlotRefunds(slot: String) throws {
        let store = temporaryStore()
        let original = try busySave()
        try store.save(original)

        var json = try JSONSerialization.jsonObject(with: Data(contentsOf: store.fileURL)) as! [String: Any]
        json[slot] = ["from": "a future version"]
        try JSONSerialization.data(withJSONObject: json).write(to: store.fileURL)

        let (loaded, outcome) = store.load()
        #expect(outcome == .loadedWithDroppedSlots([slot]))
        #expect(loaded.stats == original.stats)
        #expect(loaded.mines != nil)
        #expect(slot == "poker" ? loaded.poker == nil : loaded.blackjack == nil)
        #expect(slot == "poker" ? loaded.blackjack != nil : loaded.poker != nil)
    }

    @Test("A save from before runs and tournaments loads: stats kept, old tables dropped")
    func versionOneSave() throws {
        let store = temporaryStore()
        var file = SaveFile()
        file.stats.recordMines(minesGame(seed: 1, win: true, seconds: 42))
        try store.save(file)

        // Rewrite it the way version 1 looked: a shared chip balance, chip
        // refunds, tables in the old format, and older card-game stats.
        var json = try JSONSerialization.jsonObject(with: Data(contentsOf: store.fileURL)) as! [String: Any]
        json["version"] = 1
        json["bankroll"] = ["balance": 470]
        json["chipsOnBlackjackTable"] = 0
        json["chipsOnPokerTable"] = 720
        json["blackjack"] = ["rules": ["decks": 6], "phase": "settled"]
        json["poker"] = ["config": ["opponents": 4, "opponentStack": 500], "phase": "handOver"]
        var stats = json["stats"] as! [String: Any]
        stats["blackjack"] = ["rounds": 5, "handsWon": 1, "handsLost": 3, "pushes": 1,
                              "blackjacks": 0, "biggestWin": 200]
        stats["poker"] = ["hands": 3, "handsWon": 1, "biggestPot": 470]
        json["stats"] = stats
        try JSONSerialization.data(withJSONObject: json).write(to: store.fileURL)

        let (loaded, outcome) = store.load()
        #expect(outcome == .loadedWithDroppedSlots(["blackjack", "poker"]))
        #expect(loaded.stats.mines(.easy).won == 1)
        #expect(loaded.stats.blackjack.rounds == 5)
        #expect(loaded.stats.blackjack.biggestWin == 200)
        #expect(loaded.stats.blackjack.shoes == 0)
        #expect(loaded.stats.poker.hands == 3)
        #expect(loaded.stats.poker.tournaments == 0)

        // Saving writes version 2, with the old chip keys gone.
        try store.save(loaded)
        let rewritten = try JSONSerialization.jsonObject(with: Data(contentsOf: store.fileURL)) as! [String: Any]
        #expect(rewritten["version"] as? Int == 2)
        #expect(rewritten["bankroll"] == nil)
        #expect(rewritten["chipsOnPokerTable"] == nil)
    }
}

@Suite("Stats: Pinball and older saves")
struct PinballStatsTests {

    @Test("Pinball keeps the best score, counts each game once, and shows it in the launcher")
    func pinball() {
        var stats = StatsBook()
        #expect(LauncherLine.pinball(stats: stats) == nil)
        stats.recordPinball(score: 12_400, gameID: "a")
        stats.recordPinball(score: 12_400, gameID: "a")
        stats.recordPinball(score: 184_200, gameID: "b")
        stats.recordPinball(score: 900, gameID: "c")
        #expect(stats.pinball == .init(games: 3, bestScore: 184_200))
        #expect(LauncherLine.pinball(stats: stats, locale: Locale(identifier: "en_US")) == "Best 184,200")
    }

    @Test("Stats saved before a game existed still load, with nothing lost")
    func olderStatsLoad() throws {
        var stats = StatsBook()
        stats.recordBlackjack(try {
            let cards = ["As", "9d", "Kh", "7c"].enumerated().map { Card($1, id: $0)! }
            var game = BlackjackGame(rules: .standard, shoe: Shoe(arranged: cards))
            try game.deal(bet: 100)
            return game
        }())
        var json = try JSONSerialization.jsonObject(with: JSONEncoder().encode(stats)) as! [String: Any]
        json["pinball"] = nil
        json["solitaire"] = nil
        let older = try JSONSerialization.data(withJSONObject: json)

        let loaded = try JSONDecoder().decode(StatsBook.self, from: older)
        #expect(loaded.blackjack == stats.blackjack)
        #expect(loaded.pinball == .init())
        #expect(loaded.solitaire == .init())
    }
}

@Suite struct PinballSaveTests {
    private let game = PinballGame(score: 3_100, ball: 2, islandShots: 3, gameID: "abc",
                                   motion: .init(x: 120.5, y: 600, dx: -84, dy: 210))

    @Test func aGameInProgressSurvivesSaving() throws {
        var file = SaveFile()
        file.pinball = game
        let loaded = try JSONDecoder().decode(SaveFile.self, from: JSONEncoder().encode(file))
        #expect(loaded.pinball == game)
    }

    @Test func aGameBetweenBallsHasNoMotion() throws {
        var file = SaveFile()
        file.pinball = game
        file.pinball?.motion = nil
        let loaded = try JSONDecoder().decode(SaveFile.self, from: JSONEncoder().encode(file))
        #expect(loaded.pinball?.ball == 2)
        #expect(loaded.pinball?.motion == nil)
    }

    @Test func aSaveFromBeforePinballWasKeptStillLoads() throws {
        let loaded = try JSONDecoder().decode(SaveFile.self, from: JSONEncoder().encode(SaveFile()))
        #expect(loaded.pinball == nil)
        #expect(loaded.droppedSlots.isEmpty)
    }

    @Test func anUnreadableGameIsDroppedAlone() throws {
        var json = try #require(JSONSerialization.jsonObject(
            with: JSONEncoder().encode(SaveFile())) as? [String: Any])
        json["pinball"] = ["score": "not a number"]
        let loaded = try JSONDecoder().decode(SaveFile.self,
                                              from: JSONSerialization.data(withJSONObject: json))
        #expect(loaded.pinball == nil)
        #expect(loaded.droppedSlots == ["pinball"])
    }
}
