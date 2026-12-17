import Foundation
import Testing
@testable import ParlorCore

private let english = Locale(identifier: "en_US")
private let t0 = Date(timeIntervalSince1970: 1_000_000)

private let utc: Calendar = {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "UTC")!
    return calendar
}()

private func day(_ text: String) -> Date {
    ISO8601DateFormatter().date(from: text + "T12:00:00Z")!
}

/// A daily board solved in `seconds`.
private func solved(_ date: String, seconds: TimeInterval) -> MinesGame {
    var game = MinesGame.daily(for: day(date), calendar: utc)
    game.open(game.startHint!, at: t0)
    for position in game.grid.allPositions where !game[position].isMine && game[position].state == .covered {
        game.open(position, at: t0.addingTimeInterval(seconds))
    }
    return game
}

/// A daily board lost right after the opening cascade.
private func missed(_ date: String) -> MinesGame {
    var game = MinesGame.daily(for: day(date), calendar: utc)
    game.open(game.startHint!, at: t0)
    game.open(game.minePositions[0], at: t0.addingTimeInterval(20))
    return game
}

@Suite("Daily share text")
struct DailyShareTests {

    @Test("A solved board shares a full bar and the time")
    func solvedText() throws {
        let game = solved("2026-12-16", seconds: 125)
        let text = try #require(DailyShare.text(for: game, locale: english))
        #expect(text == "Parlor · Today\nMines, Dec 16\n■■■■■■■■■■\nSolved in 2:05")
    }

    @Test("A missed board shows how much was cleared, and no time")
    func missedText() throws {
        // On 2026-12-16 the opening cascade clears 41 of 116 safe cells: 3 tenths.
        let game = missed("2026-12-16")
        let text = try #require(DailyShare.text(for: game, locale: english))
        let lines = text.split(separator: "\n")
        #expect(lines.prefix(3) == ["Parlor · Today", "Mines, Dec 16", "■■■□□□□□□□"])
        #expect(lines.last?.hasSuffix("% cleared") == true)
        #expect(!text.contains("Solved"))
    }

    @Test("A share never mentions a streak, however many days in a row")
    func noStreak() throws {
        let today = solved("2026-12-16", seconds: 95)
        let text = try #require(DailyShare.text(for: today, locale: english))
        #expect(!text.lowercased().contains("streak"))
    }

    @Test("A link goes on the last line")
    func link() throws {
        let game = solved("2026-12-16", seconds: 60)
        let url = URL(string: "https://example.com/parlor")!
        let text = try #require(DailyShare.text(for: game, link: url, locale: english))
        #expect(text.hasSuffix("\nhttps://example.com/parlor"))
    }

    @Test("Nothing to share for unfinished or non-daily boards")
    func nothingToShare() {
        let fresh = MinesGame.daily(for: day("2026-12-16"), calendar: utc)
        #expect(DailyShare.text(for: fresh, locale: english) == nil)

        var normal = MinesGame(difficulty: .easy, seed: 1)
        normal.open(Position(row: 0, column: 0), at: t0)
        normal.open(normal.minePositions[0], at: t0)
        #expect(DailyShare.text(for: normal, locale: english) == nil)
    }

    @Test("Bars fill one square per full tenth", arguments: [
        (0.0, "□□□□□□□□□□"), (0.09, "□□□□□□□□□□"), (0.1, "■□□□□□□□□□"),
        (0.55, "■■■■■□□□□□"), (0.99, "■■■■■■■■■□"), (1.0, "■■■■■■■■■■"),
    ])
    func bars(fraction: Double, bar: String) {
        #expect(DailyShare.bar(cleared: fraction) == bar)
    }

    @Test("Shares give nothing away about the board")
    func spoilerFree() throws {
        // Two different days, same outcome and time: identical apart from the date.
        let a = try #require(DailyShare.text(for: solved("2026-12-16", seconds: 70), locale: english))
        let b = try #require(DailyShare.text(for: solved("2026-12-17", seconds: 70), locale: english))
        #expect(a.split(separator: "\n").dropFirst(2) == b.split(separator: "\n").dropFirst(2))
    }
}
