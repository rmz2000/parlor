import Foundation

/// Every record the app keeps: personal bests, streaks and totals.
///
/// The app calls one `record` method when a game, round or hand finishes.
/// Each method ignores a repeat call for the same game, so recording twice
/// (after a restore, say) can't inflate the numbers.
public struct StatsBook: Codable, Sendable, Equatable {

    // MARK: Records

    public struct MinesRecord: Codable, Sendable, Equatable {
        public internal(set) var played = 0
        public internal(set) var won = 0
        /// Fastest win, in seconds.
        public internal(set) var bestTime: TimeInterval?
        public internal(set) var currentStreak = 0
        public internal(set) var bestStreak = 0
    }

    public struct DailyResult: Codable, Sendable, Equatable {
        public let won: Bool
        /// Seconds taken. Set for wins only.
        public let time: TimeInterval?
    }

    public struct DailyRecord: Codable, Sendable, Equatable {
        /// One attempt per day, keyed by date like "2026-12-16".
        public internal(set) var results: [String: DailyResult] = [:]
        public internal(set) var bestStreak = 0

        /// Days in a row solved, ending today, or yesterday if today's
        /// board hasn't been played yet (so the streak isn't lost at midnight).
        public func streak(today: Date, calendar: Calendar = MinesGame.dailyCalendar) -> Int {
            var day = today
            if results[MinesGame.dailyID(for: day, calendar: calendar)] == nil {
                day = calendar.date(byAdding: .day, value: -1, to: day)!
            }
            var count = 0
            while results[MinesGame.dailyID(for: day, calendar: calendar)]?.won == true {
                count += 1
                day = calendar.date(byAdding: .day, value: -1, to: day)!
            }
            return count
        }
    }

    public struct BlackjackRecord: Codable, Sendable, Equatable {
        public internal(set) var rounds = 0
        public internal(set) var handsWon = 0
        public internal(set) var handsLost = 0
        public internal(set) var pushes = 0
        public internal(set) var blackjacks = 0
        /// Largest net gain in a single round.
        public internal(set) var biggestWin = 0
        /// Runs finished: each one a shoe played from 1,000 chips.
        public internal(set) var shoes = 0
        /// The most chips a run has ended with.
        public internal(set) var bestShoe: Int?
        /// Chips at the end of every finished run, added up, for the average.
        public internal(set) var totalFinalChips = 0

        /// The average chips a run ends with, or nil before the first.
        public var averageShoe: Int? { shoes == 0 ? nil : totalFinalChips / shoes }

        init() {}

        public init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            rounds = try c.decodeIfPresent(Int.self, forKey: .rounds) ?? 0
            handsWon = try c.decodeIfPresent(Int.self, forKey: .handsWon) ?? 0
            handsLost = try c.decodeIfPresent(Int.self, forKey: .handsLost) ?? 0
            pushes = try c.decodeIfPresent(Int.self, forKey: .pushes) ?? 0
            blackjacks = try c.decodeIfPresent(Int.self, forKey: .blackjacks) ?? 0
            biggestWin = try c.decodeIfPresent(Int.self, forKey: .biggestWin) ?? 0
            shoes = try c.decodeIfPresent(Int.self, forKey: .shoes) ?? 0
            bestShoe = try c.decodeIfPresent(Int.self, forKey: .bestShoe)
            totalFinalChips = try c.decodeIfPresent(Int.self, forKey: .totalFinalChips) ?? 0
        }
    }

    public struct PokerRecord: Codable, Sendable, Equatable {
        public internal(set) var hands = 0
        /// Hands where you finished ahead.
        public internal(set) var handsWon = 0
        /// Most chips taken in one hand you came out ahead on.
        public internal(set) var biggestPot = 0
        /// The strongest hand you've won a showdown with.
        public internal(set) var bestWinningHand: PokerHandValue?
        public internal(set) var tournaments = 0
        /// Tournaments won.
        public internal(set) var firstPlaces = 0
        /// Every finishing place added up, for the average.
        public internal(set) var totalPlaces = 0
        public internal(set) var bestPlace: Int?

        /// The average finishing place, like 2.4, or nil before the first.
        public var averagePlace: Double? {
            tournaments == 0 ? nil : Double(totalPlaces) / Double(tournaments)
        }

        init() {}

        public init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            hands = try c.decodeIfPresent(Int.self, forKey: .hands) ?? 0
            handsWon = try c.decodeIfPresent(Int.self, forKey: .handsWon) ?? 0
            biggestPot = try c.decodeIfPresent(Int.self, forKey: .biggestPot) ?? 0
            bestWinningHand = try c.decodeIfPresent(PokerHandValue.self, forKey: .bestWinningHand)
            tournaments = try c.decodeIfPresent(Int.self, forKey: .tournaments) ?? 0
            firstPlaces = try c.decodeIfPresent(Int.self, forKey: .firstPlaces) ?? 0
            totalPlaces = try c.decodeIfPresent(Int.self, forKey: .totalPlaces) ?? 0
            bestPlace = try c.decodeIfPresent(Int.self, forKey: .bestPlace)
        }
    }

    public struct SolitaireRecord: Codable, Sendable, Equatable {
        public internal(set) var played = 0
        public internal(set) var won = 0
        public internal(set) var bestTime: TimeInterval?
        public internal(set) var fewestMoves: Int?
    }

    public struct PinballRecord: Codable, Sendable, Equatable {
        public internal(set) var games = 0
        public internal(set) var bestScore = 0
    }

    public private(set) var minesByDifficulty: [String: MinesRecord] = [:]
    public private(set) var daily = DailyRecord()
    public private(set) var blackjack = BlackjackRecord()
    public private(set) var poker = PokerRecord()
    /// Draw 1's records. Saved as "solitaire": records from before the two
    /// modes were kept apart count as Draw 1.
    public private(set) var solitaire = SolitaireRecord()
    public private(set) var solitaireDrawThree = SolitaireRecord()
    public private(set) var pinball = PinballRecord()

    // The last thing recorded for each game, to ignore repeats.
    private var lastMinesKey: String?
    private var lastBlackjackKey: String?
    private var lastBlackjackRunKey: String?
    private var lastPokerKey: String?
    private var lastPokerTournamentKey: String?
    private var lastSolitaireKey: String?
    private var lastPinballKey: String?

    public init() {}

    // MARK: Coding

    enum CodingKeys: String, CodingKey {
        case minesByDifficulty, daily, blackjack, poker, solitaire, solitaireDrawThree, pinball
        case lastMinesKey, lastBlackjackKey, lastPokerKey, lastSolitaireKey, lastPinballKey
        case lastBlackjackRunKey, lastPokerTournamentKey
    }

    /// Reads every record that's present and starts any missing one fresh,
    /// so a save from before a game was added still loads with all its
    /// other stats (and its chips) intact.
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        minesByDifficulty = try c.decodeIfPresent([String: MinesRecord].self, forKey: .minesByDifficulty) ?? [:]
        daily = try c.decodeIfPresent(DailyRecord.self, forKey: .daily) ?? DailyRecord()
        blackjack = try c.decodeIfPresent(BlackjackRecord.self, forKey: .blackjack) ?? BlackjackRecord()
        poker = try c.decodeIfPresent(PokerRecord.self, forKey: .poker) ?? PokerRecord()
        solitaire = try c.decodeIfPresent(SolitaireRecord.self, forKey: .solitaire) ?? SolitaireRecord()
        solitaireDrawThree = try c.decodeIfPresent(SolitaireRecord.self, forKey: .solitaireDrawThree) ?? SolitaireRecord()
        pinball = try c.decodeIfPresent(PinballRecord.self, forKey: .pinball) ?? PinballRecord()
        lastMinesKey = try c.decodeIfPresent(String.self, forKey: .lastMinesKey)
        lastBlackjackKey = try c.decodeIfPresent(String.self, forKey: .lastBlackjackKey)
        lastPokerKey = try c.decodeIfPresent(String.self, forKey: .lastPokerKey)
        lastSolitaireKey = try c.decodeIfPresent(String.self, forKey: .lastSolitaireKey)
        lastPinballKey = try c.decodeIfPresent(String.self, forKey: .lastPinballKey)
        lastBlackjackRunKey = try c.decodeIfPresent(String.self, forKey: .lastBlackjackRunKey)
        lastPokerTournamentKey = try c.decodeIfPresent(String.self, forKey: .lastPokerTournamentKey)
    }

    /// The records for one way of playing Solitaire. Draw 3 is much harder,
    /// so it has its own bests.
    public func solitaire(_ mode: SolitaireGame.DrawMode) -> SolitaireRecord {
        mode == .three ? solitaireDrawThree : solitaire
    }

    public func mines(_ difficulty: MinesDifficulty) -> MinesRecord {
        minesByDifficulty[difficulty.rawValue] ?? MinesRecord()
    }

    // MARK: Recording

    /// Records a Mines game that has ended, or one being abandoned mid-play
    /// (which counts as a loss). Untouched boards are ignored. Daily boards
    /// go to the daily record, one attempt per day.
    public mutating func recordMines(_ game: MinesGame) {
        let won: Bool
        switch game.status {
        case .ready: return
        case .won: won = true
        case .lost, .playing: won = false
        }
        let time = won ? game.elapsed(at: game.finishedAt ?? Date()) : nil

        if let dailyID = game.dailyID {
            guard daily.results[dailyID] == nil else { return }
            daily.results[dailyID] = DailyResult(won: won, time: time)
            daily.bestStreak = max(daily.bestStreak, dailyStreakEnding(at: dailyID))
            return
        }

        let key = "\(game.seed)-\(game.startedAt?.timeIntervalSince1970 ?? 0)"
        guard key != lastMinesKey, let difficulty = game.difficulty else { return }
        lastMinesKey = key

        var record = mines(difficulty)
        record.played += 1
        if won, let time {
            record.won += 1
            record.bestTime = min(record.bestTime ?? .infinity, time)
            record.currentStreak += 1
            record.bestStreak = max(record.bestStreak, record.currentStreak)
        } else {
            record.currentStreak = 0
        }
        minesByDifficulty[difficulty.rawValue] = record
    }

    /// Records a settled Blackjack round.
    public mutating func recordBlackjack(_ game: BlackjackGame) {
        guard game.phase == .settled else { return }
        let key = "\(game.id)-\(game.roundNumber)"
        guard key != lastBlackjackKey else { return }
        lastBlackjackKey = key

        blackjack.rounds += 1
        for hand in game.hands {
            switch hand.result {
            case .blackjack:
                blackjack.blackjacks += 1
                blackjack.handsWon += 1
            case .win: blackjack.handsWon += 1
            case .push: blackjack.pushes += 1
            case .lose, .bust: blackjack.handsLost += 1
            case nil: break
            }
        }
        let net = game.hands.reduce(0) { $0 + $1.payout } - game.totalBet
        blackjack.biggestWin = max(blackjack.biggestWin, net)
    }

    /// Records a finished Blackjack run: the chips it ended with.
    public mutating func recordBlackjackRun(_ game: BlackjackGame) {
        guard game.ending != nil else { return }
        let key = game.id.uuidString
        guard key != lastBlackjackRunKey else { return }
        lastBlackjackRunKey = key

        blackjack.shoes += 1
        blackjack.bestShoe = max(blackjack.bestShoe ?? 0, game.chips)
        blackjack.totalFinalChips += game.chips
    }

    /// Records the Poker hand that just finished.
    public mutating func recordPoker(_ table: PokerTable) {
        guard let hand = table.lastHand else { return }
        let key = "\(table.id)-\(hand.number)"
        guard key != lastPokerKey else { return }
        lastPokerKey = key

        poker.hands += 1
        if hand.net > 0 {
            poker.handsWon += 1
        }
        if hand.net > 0 {
            poker.biggestPot = max(poker.biggestPot, hand.won)
        }
        if hand.net > 0, let shown = hand.shownHand {
            poker.bestWinningHand = max(poker.bestWinningHand ?? shown, shown)
        }
    }

    /// Records a finished Poker tournament: the place you came.
    public mutating func recordPokerTournament(_ table: PokerTable) {
        guard let result = table.result else { return }
        let key = table.id.uuidString
        guard key != lastPokerTournamentKey else { return }
        lastPokerTournamentKey = key

        poker.tournaments += 1
        poker.totalPlaces += result.place
        if result.place == 1 { poker.firstPlaces += 1 }
        poker.bestPlace = min(poker.bestPlace ?? .max, result.place)
    }

    /// Records a won Solitaire game, or one being abandoned after at least
    /// one move (which counts as played, not won).
    public mutating func recordSolitaire(_ game: SolitaireGame) {
        guard game.status != .ready else { return }
        let key = "\(game.seed)-\(game.startedAt?.timeIntervalSince1970 ?? 0)"
        guard key != lastSolitaireKey else { return }
        lastSolitaireKey = key

        var record = solitaire(game.drawMode)
        record.played += 1
        if game.status == .won, let finishedAt = game.finishedAt {
            record.won += 1
            record.bestTime = min(record.bestTime ?? .infinity, game.elapsed(at: finishedAt))
            record.fewestMoves = min(record.fewestMoves ?? .max, game.moves)
        }
        if game.drawMode == .three {
            solitaireDrawThree = record
        } else {
            solitaire = record
        }
    }

    /// Records a finished Pinball game. `gameID` identifies the game, so
    /// recording it twice counts once.
    public mutating func recordPinball(score: Int, gameID: String) {
        guard gameID != lastPinballKey else { return }
        lastPinballKey = gameID
        pinball.games += 1
        pinball.bestScore = max(pinball.bestScore, score)
    }

    private func dailyStreakEnding(at dailyID: String) -> Int {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        guard let date = Self.date(fromDailyID: dailyID, calendar: calendar) else { return 0 }
        return daily.streak(today: date, calendar: calendar)
    }

    static func date(fromDailyID id: String, calendar: Calendar) -> Date? {
        let parts = id.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3 else { return nil }
        return calendar.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2], hour: 12))
    }
}

extension MinesGame {
    /// The preset this board matches, if any.
    public var difficulty: MinesDifficulty? {
        MinesDifficulty.allCases.first {
            $0.rows == grid.rows && $0.columns == grid.columns && $0.mines == mineCount
        }
    }
}
