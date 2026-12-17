import Foundation

/// Formatting in the app's voice: short, calm, numbers first.
public enum ParlorFormat {

    /// "0:05", "1:42", "12:05", "1:02:03". Seconds round down, as a stopwatch does.
    public static func duration(_ seconds: TimeInterval) -> String {
        let total = max(0, Int(seconds))
        let hours = total / 3600, minutes = (total % 3600) / 60, secs = total % 60
        if hours > 0 {
            return String(format: "%d:%02d:%02d", hours, minutes, secs)
        }
        return String(format: "%d:%02d", minutes, secs)
    }

    /// "2,400" in English; grouping follows the player's language.
    public static func chips(_ amount: Int, locale: Locale = .current) -> String {
        amount.formatted(.number.locale(locale))
    }

    /// "+240", "−1,000" or "Even": a change in chips.
    public static func signedChips(_ amount: Int, locale: Locale = .current) -> String {
        if amount > 0 { return "+" + chips(amount, locale: locale) }
        if amount < 0 { return "\u{2212}" + chips(-amount, locale: locale) }
        return "Even"
    }

    /// "1st", "2nd", "3rd", "4th", "11th".
    public static func place(_ place: Int) -> String {
        let suffix: String
        switch (place % 10, place % 100) {
        case (_, 11...13): suffix = "th"
        case (1, _): suffix = "st"
        case (2, _): suffix = "nd"
        case (3, _): suffix = "rd"
        default: suffix = "th"
        }
        return "\(place)\(suffix)"
    }
}

/// The one quiet line under each game name in the launcher.
///
/// Every game follows the same rule. A game left unfinished says so, with
/// how far it got: "Continue · Hand 8". Otherwise the line says roughly how
/// long the game takes, followed by your best if you have one worth
/// mentioning: "1–3 min · Best 0:41". A zero is never a best.
public struct LauncherLine: Equatable, Sendable {
    public let text: String
    /// There's a game to pick up where it was left.
    public let isContinue: Bool

    static func continuing(_ progress: String) -> LauncherLine {
        LauncherLine(text: "Continue · \(progress)", isContinue: true)
    }

    static func idle(_ playtime: String, best: String?) -> LauncherLine {
        LauncherLine(text: [playtime, best].compactMap { $0 }.joined(separator: " · "), isContinue: false)
    }

    /// Rough session lengths. Estimates, not promises.
    public enum Playtime {
        public static let mines = "1–3 min"
        public static let pinball = "1 min"
        public static let blackjack = "3–5 min"
        public static let solitaire = "5–10 min"
        public static let poker = "10–15 min"
    }

    private static func best(time: TimeInterval?) -> String? {
        guard let time, time >= 1 else { return nil }
        return "Best \(ParlorFormat.duration(time))"
    }

    /// The daily board isn't counted here: it has its own place, in Today.
    public static func mines(_ file: SaveFile) -> LauncherLine {
        if let difficulty = file.unfinishedMines {
            return continuing(difficulty.rawValue.capitalized)
        }
        return idle(Playtime.mines, best: best(time: file.stats.mines(file.minesDifficulty).bestTime))
    }

    public static func pinball(_ file: SaveFile, locale: Locale = .current) -> LauncherLine {
        if let game = file.pinball {
            return continuing("Ball \(game.ball)")
        }
        let score = file.stats.pinball.bestScore
        return idle(Playtime.pinball, best: score > 0 ? "Best \(ParlorFormat.chips(score, locale: locale))" : nil)
    }

    public static func solitaire(_ file: SaveFile) -> LauncherLine {
        if let game = file.solitaire, game.status == .playing, game.moves > 0 {
            return continuing(game.moves == 1 ? "1 move" : "\(game.moves) moves")
        }
        let time = file.stats.solitaire(.one).bestTime ?? file.stats.solitaire(.three).bestTime
        return idle(Playtime.solitaire, best: best(time: time))
    }

    public static func blackjack(_ file: SaveFile, locale: Locale = .current) -> LauncherLine {
        if let game = file.blackjack, game.ending == nil, game.handsPlayed > 0 || game.phase != .betting {
            return continuing("Hand \(max(game.handsPlayed, 1))")
        }
        let shoe = file.stats.blackjack.bestShoe ?? 0
        return idle(Playtime.blackjack, best: shoe > 0 ? "Best \(ParlorFormat.chips(shoe, locale: locale))" : nil)
    }

    public static func poker(_ file: SaveFile) -> LauncherLine {
        if let table = file.poker, table.phase != .finished, table.handNumber > 0 {
            return continuing("Hand \(table.handNumber)")
        }
        let record = file.stats.poker
        var best: String?
        if record.firstPlaces > 0 {
            best = "Won \(record.firstPlaces) of \(record.tournaments)"
        } else if let place = record.bestPlace, place < PokerTable.Config.standard.players {
            // Finishing last isn't a best.
            best = "Best \(ParlorFormat.place(place))"
        }
        return idle(Playtime.poker, best: best)
    }
}
