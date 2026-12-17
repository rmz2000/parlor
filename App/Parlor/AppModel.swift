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
    func launcherLine(for game: GameKind) -> LauncherLine {
        switch game {
        case .mines: .mines(file)
        case .blackjack: .blackjack(file)
        case .poker: .poker(file)
        case .solitaire: .solitaire(file)
        case .pinball: .pinball(file)
        }
    }

    /// The games in the order the launcher shows them: anything left
    /// unfinished first, then the rest in their usual order.
    var launcherOrder: [GameKind] {
        let all = GameKind.allCases
        return all.filter { launcherLine(for: $0).isContinue } + all.filter { !launcherLine(for: $0).isContinue }
    }

    /// Gets a game ready to be opened from the launcher. If the only
    /// unfinished Mines game is on another difficulty, that's the one that opens.
    func prepareToOpen(_ game: GameKind) {
        guard game == .mines, file.mines?.status != .playing,
              let difficulty = file.unfinishedMines else { return }
        file.switchMines(to: difficulty)
        save()
    }
}
