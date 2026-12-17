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

    /// A Mines game in progress, if any.
    public var mines: MinesGame?
    /// Today's daily board, kept until it's finished or the day changes.
    public var dailyMines: MinesGame?
    /// The Blackjack run in progress, or the last one, finished.
    public var blackjack: BlackjackGame?
    /// The Poker tournament in progress, or the last one, finished.
    public var poker: PokerTable?
    public var solitaire: SolitaireGame?

    /// Game slots that couldn't be read on load, like ["poker"]. Not saved.
    public private(set) var droppedSlots: [String] = []

    public init() {}

    /// Stops the clock on every timed game, for when the player leaves the app.
    public mutating func pauseClocks(at now: Date = Date()) {
        mines?.pause(at: now)
        dailyMines?.pause(at: now)
        solitaire?.pause(at: now)
    }

    // MARK: Coding

    enum CodingKeys: String, CodingKey {
        case version, stats, minesDifficulty
        case mines, dailyMines, blackjack, poker, solitaire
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
        dailyMines = decodeSlot(MinesGame.self, .dailyMines, from: container)
        blackjack = decodeSlot(BlackjackGame.self, .blackjack, from: container)
        poker = decodeSlot(PokerTable.self, .poker, from: container)
        solitaire = decodeSlot(SolitaireGame.self, .solitaire, from: container)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(Self.currentVersion, forKey: .version)
        try container.encode(stats, forKey: .stats)
        try container.encode(minesDifficulty, forKey: .minesDifficulty)
        try container.encodeIfPresent(mines, forKey: .mines)
        try container.encodeIfPresent(dailyMines, forKey: .dailyMines)
        try container.encodeIfPresent(blackjack, forKey: .blackjack)
        try container.encodeIfPresent(poker, forKey: .poker)
        try container.encodeIfPresent(solitaire, forKey: .solitaire)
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
