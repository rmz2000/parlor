import Observation
import ParlorCore
import SwiftUI

/// The games in the launcher, in order.
enum GameKind: String, CaseIterable, Identifiable {
    case mines, blackjack, poker, solitaire, pinball

    var id: String { rawValue }

    var name: String {
        switch self {
        case .mines: "Mines"
        case .blackjack: "Blackjack"
        case .poker: "Poker"
        case .solitaire: "Solitaire"
        case .pinball: "Pinball"
        }
    }

    /// Games with a screen so far.
    var isPlayable: Bool { true }
}

/// Owns everything that's saved: stats and games in progress.
/// Views read and change `file`; the model saves it at the right moments.
@MainActor
@Observable
final class AppModel {
    var file: SaveFile
    private let store: SaveStore?

    init() {
        if let store = try? SaveStore.standard() {
            self.store = store
            // Games come back paused. A save from before clocks could pause
            // is paused as of when it was written, which is when you left.
            let written = try? FileManager.default
                .attributesOfItem(atPath: store.fileURL.path)[.modificationDate] as? Date
            var loaded = store.load().file
            loaded.pauseClocks(at: written ?? Date())
            file = loaded
        } else {
            store = nil
            file = SaveFile()
        }
    }

    /// Writes the save file. Called after each finished game or round and
    /// when the app goes to the background.
    func save() {
        try? store?.save(file)
    }

    /// Where today's daily board stands.
    func today(now: Date = Date()) -> Today {
        Today(stats: file.stats, board: file.dailyMines, now: now)
    }

    /// The text to share for today, once it's finished.
    func todayShareText(now: Date = Date()) -> String? {
        guard let board = file.dailyMines, board.dailyID == MinesGame.dailyID(for: now) else { return nil }
        return DailyShare.text(for: board)
    }

    /// The quiet line under a game in the launcher.
    func launcherLine(for game: GameKind, now: Date = Date()) -> String? {
        switch game {
        case .mines: LauncherLine.mines(stats: file.stats, difficulty: file.minesDifficulty,
                                        daily: file.dailyMines, now: now)
        case .blackjack: LauncherLine.blackjack(stats: file.stats, game: file.blackjack)
        case .poker: LauncherLine.poker(stats: file.stats, table: file.poker)
        case .solitaire: LauncherLine.solitaire(stats: file.stats)
        case .pinball: LauncherLine.pinball(stats: file.stats)
        }
    }
}
