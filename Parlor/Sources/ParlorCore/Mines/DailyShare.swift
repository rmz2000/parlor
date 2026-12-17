import Foundation

/// The text shared after a daily Mines board.
///
/// Everyone plays the same board each day, so the result must not give
/// anything away: no mine positions, no board picture. It shows how much
/// of the board you cleared as a bar of ten squares, and your time if you
/// solved it. Plain black and white squares (■ □), not emoji, to match the
/// design. No streaks: a result is only about today.
///
///     Parlor · Today
///     Mines, Dec 16
///     ■■■■■■■■■■
///     Solved in 2:05
public enum DailyShare {

    public static let title = "Parlor · Today"

    /// The share text, or nil if `game` isn't a finished daily board.
    public static func text(
        for game: MinesGame,
        link: URL? = nil,
        locale: Locale = .current
    ) -> String? {
        guard let dailyID = game.dailyID, game.isFinished,
              let date = StatsBook.date(fromDailyID: dailyID, calendar: utcCalendar)
        else { return nil }

        let won = game.status == .won
        let fraction = won ? 1 : clearedFraction(game)
        var lines = [
            title,
            "Mines, \(shortDate(date, locale: locale))",
            bar(cleared: fraction),
            won ? "Solved in \(ParlorFormat.duration(game.elapsed(at: game.finishedAt ?? Date())))"
                : "\(Int((fraction * 100).rounded(.down)))% cleared",
        ]
        if let link {
            lines.append(link.absoluteString)
        }
        return lines.joined(separator: "\n")
    }

    /// Ten squares: one filled for each full tenth of the safe cells opened.
    static func bar(cleared fraction: Double) -> String {
        let filled = min(10, max(0, Int((fraction * 10).rounded(.down))))
        return String(repeating: "■", count: filled) + String(repeating: "□", count: 10 - filled)
    }

    /// The share of safe cells opened. The mine that ended the game doesn't count.
    static func clearedFraction(_ game: MinesGame) -> Double {
        let safeCells = game.grid.count - game.mineCount
        let opened = game.cells.filter { $0.state == .opened && !$0.isMine }.count
        return Double(opened) / Double(safeCells)
    }

    /// "Dec 16" in English, "16 dic" in Spanish, and so on.
    private static func shortDate(_ date: Date, locale: Locale) -> String {
        let formatter = DateFormatter()
        formatter.locale = locale
        formatter.timeZone = utcCalendar.timeZone
        formatter.setLocalizedDateFormatFromTemplate("MMMd")
        return formatter.string(from: date)
    }

    /// Daily IDs are plain dates, so they're read and counted in UTC to
    /// avoid any time-zone shift.
    private static let utcCalendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        return calendar
    }()
}
