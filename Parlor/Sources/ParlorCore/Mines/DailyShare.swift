import Foundation

/// The text shared after a daily Mines board.
///
/// Everyone plays the same board each day, so the result must not give
/// anything away: no mine positions, no board picture. It shows how much
/// of the board you cleared as a bar of ten squares, and your time or
/// "Missed". Plain black and white squares (■ □), not emoji, to match the
/// design.
///
///     Parlor Mines · Dec 16
///     ■■■■■■■■■■ 2:05
///     3-day streak
public enum DailyShare {

    /// The first word of the first line. The app's name is still a
    /// working title, so it lives in one place.
    public static let title = "Parlor Mines"

    /// The share text, or nil if `game` isn't a finished daily board.
    public static func text(
        for game: MinesGame,
        stats: StatsBook,
        link: URL? = nil,
        locale: Locale = .current
    ) -> String? {
        guard let dailyID = game.dailyID, game.isFinished,
              let date = StatsBook.date(fromDailyID: dailyID, calendar: utcCalendar)
        else { return nil }

        var lines = ["\(title) · \(shortDate(date, locale: locale))"]

        let won = game.status == .won
        let result = won ? ParlorFormat.duration(game.elapsed(at: game.finishedAt ?? Date())) : "Missed"
        lines.append("\(bar(cleared: won ? 1 : clearedFraction(game))) \(result)")

        let streak = stats.daily.streak(today: date, calendar: utcCalendar)
        if streak >= 2 {
            lines.append("\(streak)-day streak")
        }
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
