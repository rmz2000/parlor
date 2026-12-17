import Foundation

/// Everything the app keeps between launches, in one file.
///
/// Each game slot is read on its own. If one can't be read (an update
/// changed its format, say), only that game is dropped. Stats are never
/// lost because of one game.
///
/// Version 2 removed the shared chip bankroll: Blackjack and Poker now
/// keep their own chips inside each run. A version 1 file still loads; its
/// bankroll is ignored, and any Blackjack or Poker game in it is dropped
/// because its format changed.
public struct SaveFile: Codable, Sendable {
    public static let currentVersion = 2

    public var stats = StatsBook()
    /// The difficulty last played, so Mines reopens on it.
    public var minesDifficulty: MinesDifficulty = .easy

    /// The Mines game on the current difficulty, if any.
    public var mines: MinesGame?
    /// Games left half played on the other difficulties, by difficulty.
    public private(set) var parkedMines: [String: MinesGame] = [:]
    /// Today's daily board, kept until it's finished or the day changes.
    public var dailyMines: MinesGame?
    /// The Blackjack run in progress, or the last one, finished.
    public var blackjack: BlackjackGame?
    /// The Poker tournament in progress, or the last one, finished.
    public var poker: PokerTable?
    public var solitaire: SolitaireGame?
    /// The Pinball game left half played, if any.
    public var pinball: PinballGame?

    /// Game slots that couldn't be read on load, like ["poker"]. Not saved.
    public private(set) var droppedSlots: [String] = []

    public init() {}

    /// Changes the Mines difficulty. A game in progress is put aside, paused,
    /// and comes back when you return to its difficulty: switching is never
    /// a loss.
    public mutating func switchMines(to difficulty: MinesDifficulty, at now: Date = Date()) {
        guard difficulty != minesDifficulty else { return }
        if var current = mines, current.status == .playing, let old = current.difficulty {
            current.pause(at: now)
            parkedMines[old.rawValue] = current
        }
        minesDifficulty = difficulty
        mines = parkedMines.removeValue(forKey: difficulty.rawValue)
            ?? MinesGame(difficulty: difficulty, noGuess: true)
    }

    /// The difficulty of a Mines game that was left half played, if there
    /// is one: the current game first, then any put aside.
    public var unfinishedMines: MinesDifficulty? {
        if let mines, mines.status == .playing { return minesDifficulty }
        return MinesDifficulty.allCases.first { parkedMines[$0.rawValue]?.status == .playing }
    }

    /// Stops the clock on every timed game, for when the player leaves the app.
    public mutating func pauseClocks(at now: Date = Date()) {
        mines?.pause(at: now)
        dailyMines?.pause(at: now)
        solitaire?.pause(at: now)
    }

    // MARK: Coding

    enum CodingKeys: String, CodingKey {
        case version, stats, minesDifficulty
        case mines, parkedMines, dailyMines, blackjack, poker, solitaire, pinball
    }

    enum LoadError: Error, Equatable {
        /// Written by a newer version of the app. Leave it alone.
        case newerVersion(Int)
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let version = try container.decode(Int.self, forKey: .version)
        guard version <= Self.currentVersion else { throw LoadError.newerVersion(version) }

        stats = try container.decode(StatsBook.self, forKey: .stats)
        minesDifficulty = (try? container.decode(MinesDifficulty.self, forKey: .minesDifficulty)) ?? .easy

        mines = decodeSlot(MinesGame.self, .mines, from: container)
        parkedMines = decodeSlot([String: MinesGame].self, .parkedMines, from: container) ?? [:]
        dailyMines = decodeSlot(MinesGame.self, .dailyMines, from: container)
        blackjack = decodeSlot(BlackjackGame.self, .blackjack, from: container)
        poker = decodeSlot(PokerTable.self, .poker, from: container)
        solitaire = decodeSlot(SolitaireGame.self, .solitaire, from: container)
        pinball = decodeSlot(PinballGame.self, .pinball, from: container)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(Self.currentVersion, forKey: .version)
        try container.encode(stats, forKey: .stats)
        try container.encode(minesDifficulty, forKey: .minesDifficulty)
        try container.encodeIfPresent(mines, forKey: .mines)
        if !parkedMines.isEmpty {
            try container.encode(parkedMines, forKey: .parkedMines)
        }
        try container.encodeIfPresent(dailyMines, forKey: .dailyMines)
        try container.encodeIfPresent(blackjack, forKey: .blackjack)
        try container.encodeIfPresent(poker, forKey: .poker)
        try container.encodeIfPresent(solitaire, forKey: .solitaire)
        try container.encodeIfPresent(pinball, forKey: .pinball)
    }

    private mutating func decodeSlot<T: Decodable>(
        _ type: T.Type, _ key: CodingKeys, from container: KeyedDecodingContainer<CodingKeys>
    ) -> T? {
        guard container.contains(key) else { return nil }
        do {
            return try container.decode(type, forKey: key)
        } catch {
            droppedSlots.append(key.stringValue)
            return nil
        }
    }
}

/// Reads and writes the save file.
///
/// Writes are atomic: the new file replaces the old one in a single step,
/// so a crash or a dead battery mid-save leaves the previous save intact.
/// A file that can't be read is moved aside, never deleted.
public struct SaveStore: Sendable {

    public enum LoadOutcome: Equatable, Sendable {
        /// No save yet: a first launch.
        case fresh
        case loaded
        /// Loaded, but these game slots couldn't be read and were dropped.
        case loadedWithDroppedSlots([String])
        /// The file couldn't be read at all. It was moved to `backup` and
        /// the app starts fresh.
        case unreadable(backup: URL)
    }

    public let fileURL: URL

    public init(directory: URL) {
        fileURL = directory.appendingPathComponent("parlor-save.json")
    }

    /// The app's own location: Application Support/Parlor.
    public static func standard() throws -> SaveStore {
        let support = try FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask,
                                                  appropriateFor: nil, create: true)
        return SaveStore(directory: support.appendingPathComponent("Parlor", isDirectory: true))
    }

    public func load() -> (file: SaveFile, outcome: LoadOutcome) {
        guard let data = try? Data(contentsOf: fileURL) else {
            return (SaveFile(), .fresh)
        }
        do {
            let file = try JSONDecoder().decode(SaveFile.self, from: data)
            return (file, file.droppedSlots.isEmpty ? .loaded : .loadedWithDroppedSlots(file.droppedSlots))
        } catch {
            let backup = fileURL.deletingLastPathComponent()
                .appendingPathComponent("parlor-save-unreadable-\(Int(Date().timeIntervalSince1970)).json")
            try? FileManager.default.moveItem(at: fileURL, to: backup)
            return (SaveFile(), .unreadable(backup: backup))
        }
    }

    public func save(_ file: SaveFile) throws {
        try FileManager.default.createDirectory(at: fileURL.deletingLastPathComponent(),
                                                withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        try encoder.encode(file).write(to: fileURL, options: [.atomic])
    }
}
