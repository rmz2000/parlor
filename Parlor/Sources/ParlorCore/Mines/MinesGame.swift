import Foundation

/// The complete rules and state of one game of Mines.
///
/// A plain value type: the UI owns one, calls `open`, `toggleFlag` and reads
/// the board. It is `Codable`, so saving and resuming is just encoding it.
/// Nothing here touches the clock directly: callers pass `now`, which keeps
/// the rules fully testable.
public struct MinesGame: Codable, Sendable {

    // MARK: Types

    public enum CellState: String, Codable, Sendable {
        case covered
        case opened
        case flagged
    }

    public struct Cell: Codable, Sendable, Equatable {
        public internal(set) var isMine: Bool
        /// Mines in the eight surrounding cells.
        public internal(set) var adjacentMines: Int
        public internal(set) var state: CellState
    }

    public enum Status: Codable, Sendable, Equatable {
        /// No cell opened yet. Mines aren't placed until the first tap
        /// (except on the daily board, which is fixed in advance).
        case ready
        case playing
        case won
        /// The position of the mine that was opened.
        case lost(Position)
    }

    public enum Outcome: Sendable, Equatable {
        case continuing
        case won
        case lost(Position)
    }

    /// What a move did, shaped for the UI.
    public struct MoveResult: Sendable, Equatable {
        /// Opened cells grouped by distance from where the player tapped.
        /// Animate one wave per frame step and play one haptic tick per wave:
        /// this is the cascade.
        public let waves: [[Position]]
        public let outcome: Outcome

        /// True when the move changed nothing (tapping a flag, an
        /// unsatisfied number, or a finished game).
        public var isEmpty: Bool { waves.isEmpty }
        public var openedCount: Int { waves.reduce(0) { $0 + $1.count } }

        static let nothing = MoveResult(waves: [], outcome: .continuing)
    }

    // MARK: State

    public let grid: GridGeometry
    public let mineCount: Int
    public let seed: UInt64
    /// When true, the board is generated so it can be solved by logic alone,
    /// without ever having to guess.
    public let noGuess: Bool
    /// The daily board's date, like "2026-12-16". Nil for normal games.
    public let dailyID: String?
    /// A cell that is guaranteed safe and opens a cascade. Shown on the
    /// daily board, where the first tap can't be made safe after the fact.
    public let startHint: Position?

    public private(set) var cells: [Cell]
    public private(set) var status: Status = .ready
    public private(set) var startedAt: Date?
    public private(set) var finishedAt: Date?
    /// When the clock was stopped, while the player is away from the game.
    public private(set) var pausedAt: Date?
    /// Time spent paused so far. Nil in saves from before games could pause.
    private var pausedTime: TimeInterval?
    /// True when the generator proved this exact layout solvable without guessing.
    public private(set) var verifiedNoGuess = false
    private var minesPlaced = false

    // MARK: Creating games

    public init(
        rows: Int,
        columns: Int,
        mines: Int,
        seed: UInt64 = .random(in: .min ... .max),
        noGuess: Bool = false
    ) {
        self.init(rows: rows, columns: columns, mines: mines, seed: seed,
                  noGuess: noGuess, dailyID: nil, startHint: nil)
    }

    public init(
        difficulty: MinesDifficulty,
        seed: UInt64 = .random(in: .min ... .max),
        noGuess: Bool = false
    ) {
        self.init(rows: difficulty.rows, columns: difficulty.columns, mines: difficulty.mines,
                  seed: seed, noGuess: noGuess)
    }

    init(rows: Int, columns: Int, mines: Int, seed: UInt64, noGuess: Bool,
         dailyID: String?, startHint: Position?) {
        let grid = GridGeometry(rows: rows, columns: columns)
        precondition(mines >= 0 && mines < grid.count, "There must be at least one safe cell")
        self.grid = grid
        self.mineCount = mines
        self.seed = seed
        self.noGuess = noGuess
        self.dailyID = dailyID
        self.startHint = startHint
        self.cells = Array(repeating: Cell(isMine: false, adjacentMines: 0, state: .covered),
                           count: grid.count)
    }

    // MARK: Reading the board

    public subscript(position: Position) -> Cell {
        cells[grid.index(of: position)]
    }

    /// True on the daily board until its start cell has been opened. The
    /// mines are already placed, so any other first move could end the day.
    private var isWaitingForStart: Bool {
        startHint != nil && status == .ready
    }

    public var isFinished: Bool {
        switch status {
        case .won, .lost: true
        case .ready, .playing: false
        }
    }

    /// False until the first tap places the mines (the daily board is
    /// placed in advance).
    public var isMinesPlaced: Bool { minesPlaced }

    public var flagCount: Int { cells.lazy.filter { $0.state == .flagged }.count }
    /// The counter shown to the player. Can go negative if they over-flag.
    public var minesLeft: Int { mineCount - flagCount }
    public var openedCount: Int { cells.lazy.filter { $0.state == .opened }.count }

    /// Where the mines are. Empty until they have been placed.
    public var minePositions: [Position] {
        cells.indices.filter { cells[$0].isMine }.map(grid.position(at:))
    }

    /// Seconds played. The timer starts on the first opened cell, stops
    /// when the game ends, and doesn't count time spent paused.
    public func elapsed(at now: Date) -> TimeInterval {
        guard let startedAt else { return 0 }
        let end = finishedAt ?? pausedAt ?? now
        return max(0, end.timeIntervalSince(startedAt) - (pausedTime ?? 0))
    }

    /// Stops the clock. Does nothing unless a game is under way and running.
    public mutating func pause(at now: Date = Date()) {
        guard status == .playing, pausedAt == nil else { return }
        pausedAt = now
    }

    /// Starts the clock again after `pause`.
    public mutating func resume(at now: Date = Date()) {
        guard let since = pausedAt else { return }
        pausedTime = (pausedTime ?? 0) + max(0, now.timeIntervalSince(since))
        pausedAt = nil
    }

    // MARK: Moves

    /// Opens a covered cell, or "chords" an opened number whose mines are all
    /// flagged (opening the rest of its neighbours).
    @discardableResult
    public mutating func open(_ position: Position, at now: Date = Date()) -> MoveResult {
        guard !isFinished, grid.contains(position) else { return .nothing }
        guard !isWaitingForStart || position == startHint else { return .nothing }
        resume(at: now)  // A move means the player is back.
        let index = grid.index(of: position)

        switch cells[index].state {
        case .flagged:
            return .nothing
        case .opened:
            return chord(position, at: now)
        case .covered:
            break
        }

        if !minesPlaced {
            placeMines(safeAround: position)
        }
        if status == .ready {
            status = .playing
            startedAt = now
        }
        if cells[index].isMine {
            return lose(at: position, now: now)
        }
        return finish(waves: flood(from: [position]), now: now)
    }

    /// Flags or unflags a covered cell. Returns true if anything changed.
    @discardableResult
    public mutating func toggleFlag(_ position: Position) -> Bool {
        guard !isFinished, grid.contains(position) else { return false }
        let index = grid.index(of: position)
        switch cells[index].state {
        case .covered:
            guard !isWaitingForStart else { return false }
            cells[index].state = .flagged
        case .flagged:
            cells[index].state = .covered
        case .opened:
            return false
        }
        return true
    }

    // MARK: Rules

    private mutating func chord(_ position: Position, at now: Date) -> MoveResult {
        let cell = self[position]
        guard cell.adjacentMines > 0 else { return .nothing }
        let neighbors = grid.neighbors(of: position)
        let flags = neighbors.filter { self[$0].state == .flagged }.count
        guard flags == cell.adjacentMines else { return .nothing }

        let toOpen = neighbors.filter { self[$0].state == .covered }
        guard !toOpen.isEmpty else { return .nothing }

        // A wrong flag means chording opens a real mine.
        if let mine = toOpen.first(where: { self[$0].isMine }) {
            return lose(at: mine, now: now)
        }
        return finish(waves: flood(from: toOpen), now: now)
    }

    /// Opens the seed cells, then spreads outward through cells with no
    /// adjacent mines, one ring at a time.
    private mutating func flood(from seeds: [Position]) -> [[Position]] {
        var waves: [[Position]] = []
        var current: [Position] = []

        for seed in seeds {
            let index = grid.index(of: seed)
            if cells[index].state == .covered {
                cells[index].state = .opened
                current.append(seed)
            }
        }

        while !current.isEmpty {
            waves.append(current)
            var next: [Position] = []
            for position in current where self[position].adjacentMines == 0 {
                for neighbor in grid.neighbors(of: position) {
                    let index = grid.index(of: neighbor)
                    // Neighbours of a zero are never mines. Flags are left alone.
                    if cells[index].state == .covered {
                        cells[index].state = .opened
                        next.append(neighbor)
                    }
                }
            }
            current = next
        }
        return waves
    }

    private mutating func finish(waves: [[Position]], now: Date) -> MoveResult {
        guard openedCount == grid.count - mineCount else {
            return MoveResult(waves: waves, outcome: .continuing)
        }
        status = .won
        finishedAt = now
        // Flag every remaining mine so the finished board reads cleanly.
        for index in cells.indices where cells[index].isMine {
            cells[index].state = .flagged
        }
        return MoveResult(waves: waves, outcome: .won)
    }

    private mutating func lose(at position: Position, now: Date) -> MoveResult {
        cells[grid.index(of: position)].state = .opened
        status = .lost(position)
        finishedAt = now
        return MoveResult(waves: [[position]], outcome: .lost(position))
    }

    // MARK: Mine placement

    /// Places mines so the tapped cell and its neighbours are safe, which
    /// makes the first tap open a cascade. In no-guess mode, keeps trying
    /// layouts until the solver can clear one by logic alone.
    mutating func placeMines(safeAround start: Position) {
        var generator = SeededGenerator(seed: seed)

        var safe = Set(grid.neighbors(of: start))
        safe.insert(start)
        if grid.count - safe.count < mineCount {
            safe = [start]  // A very dense board can only protect the tapped cell.
        }
        let candidates = grid.allPositions.filter { !safe.contains($0) }

        let maxAttempts = noGuess ? Self.noGuessAttempts : 1
        var chosen: [Position] = []
        for _ in 0..<maxAttempts {
            var pool = candidates
            generator.shuffle(&pool)
            chosen = Array(pool.prefix(mineCount))
            if noGuess, MinesSolver.canSolve(grid: grid, mines: Set(chosen), start: start) {
                verifiedNoGuess = true
                break
            }
        }
        layMines(at: chosen)
    }

    static let noGuessAttempts = 2_000

    mutating func layMines(at positions: [Position]) {
        for position in positions {
            cells[grid.index(of: position)].isMine = true
        }
        for index in cells.indices {
            cells[index].adjacentMines = grid.neighborIndices(of: index)
                .filter { cells[$0].isMine }.count
        }
        minesPlaced = true
    }
}

// MARK: - Daily board

extension MinesGame {

    /// Daily boards are dated in the Gregorian calendar, in the player's own
    /// time zone. The phone's calendar setting must not come into it, or a
    /// phone set to the Buddhist or Hebrew calendar would get a different board.
    public static var dailyCalendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .current
        return calendar
    }

    /// The date key for a daily board, like "2026-12-16", in the player's
    /// own calendar day.
    public static func dailyID(for date: Date, calendar: Calendar = MinesGame.dailyCalendar) -> String {
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", parts.year ?? 0, parts.month ?? 0, parts.day ?? 0)
    }

    /// Today's board: the same layout for everyone on the same date,
    /// Medium size, solvable without guessing, starting from `startHint`.
    public static func daily(for date: Date = Date(), calendar: Calendar = MinesGame.dailyCalendar) -> MinesGame {
        let id = dailyID(for: date, calendar: calendar)
        let difficulty = MinesDifficulty.medium
        let start = Position(row: difficulty.rows / 2, column: difficulty.columns / 2)
        var game = MinesGame(
            rows: difficulty.rows,
            columns: difficulty.columns,
            mines: difficulty.mines,
            seed: SeededGenerator.stableSeed("parlor.mines.daily.\(id)"),
            noGuess: true,
            dailyID: id,
            startHint: start
        )
        game.placeMines(safeAround: start)
        return game
    }
}
