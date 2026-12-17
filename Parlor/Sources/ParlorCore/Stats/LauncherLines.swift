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
public enum LauncherLine {

    /// Like "Daily ready · Best 1:42" or "Daily 2:05 · 4-day streak".
    public static func mines(
        stats: StatsBook,
        difficulty: MinesDifficulty,
        daily: MinesGame? = nil,
        now: Date = Date(),
        calendar: Calendar = MinesGame.dailyCalendar
    ) -> String {
        var parts: [String] = []

        let todayID = MinesGame.dailyID(for: now, calendar: calendar)
        switch stats.daily.results[todayID] {
        case nil:
            let underWay = daily?.dailyID == todayID && daily?.status == .playing
            parts.append(underWay ? "Daily in progress" : "Daily ready")
        case let result? where result.won: parts.append("Daily \(ParlorFormat.duration(result.time ?? 0))")
        case _?: parts.append("Daily missed")
        }

        let streak = stats.daily.streak(today: now, calendar: calendar)
        if streak >= 2 {
            parts.append("\(streak)-day streak")
        } else if let best = stats.mines(difficulty).bestTime {
            parts.append("Best \(ParlorFormat.duration(best))")
        }
        return parts.joined(separator: " · ")
    }

    /// "Best 184,200", or nil before the first game.
    public static func pinball(stats: StatsBook, locale: Locale = .current) -> String? {
        stats.pinball.games == 0 ? nil : "Best \(ParlorFormat.chips(stats.pinball.bestScore, locale: locale))"
    }

    /// "Best 3:12" for Draw 1, or "Best 6:40 · Draw 3" if that's all you've
    /// won so far. Nil before the first win.
    public static func solitaire(stats: StatsBook) -> String? {
        if let best = stats.solitaire(.one).bestTime {
            return "Best \(ParlorFormat.duration(best))"
        }
        return stats.solitaire(.three).bestTime.map { "Best \(ParlorFormat.duration($0)) · Draw 3" }
    }

    /// "Hand 7 · 1,240" during a run, "Best shoe 1,840" between runs, or
    /// nil before the first run.
    public static func blackjack(stats: StatsBook, game: BlackjackGame?, locale: Locale = .current) -> String? {
        if let game, game.ending == nil, game.handsPlayed > 0 {
            return "Hand \(game.handsPlayed) · \(ParlorFormat.chips(game.chipsIncludingBets, locale: locale))"
        }
        return stats.blackjack.bestShoe.map { "Best shoe \(ParlorFormat.chips($0, locale: locale))" }
    }

    /// "Hand 12 · 3 left" during a tournament, "Won 2 of 9" or "Best 2nd"
    /// between them, or nil before the first.
    public static func poker(stats: StatsBook, table: PokerTable?) -> String? {
        if let table, table.phase != .finished, table.handNumber > 0 {
            return "Hand \(table.handNumber) · \(table.playersLeft) left"
        }
        let record = stats.poker
        guard record.tournaments > 0 else { return nil }
        if record.firstPlaces > 0 { return "Won \(record.firstPlaces) of \(record.tournaments)" }
        return record.bestPlace.map { "Best \(ParlorFormat.place($0))" }
    }
}
