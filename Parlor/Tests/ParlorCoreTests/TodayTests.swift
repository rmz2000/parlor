import Foundation
import Testing
@testable import ParlorCore

@Suite("Today")
struct TodayTests {
    private let t0 = Date(timeIntervalSince1970: 1_797_508_800)  // midday UTC

    private var utc: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        return calendar
    }

    private func board(at date: Date? = nil) -> MinesGame {
        MinesGame.daily(for: date ?? t0, calendar: utc)
    }

    private func today(_ game: MinesGame?, stats: StatsBook = StatsBook(), after seconds: TimeInterval = 0) -> Today {
        Today(stats: stats, board: game, now: t0.addingTimeInterval(seconds), calendar: utc)
    }

    @Test func readyBeforeAnythingIsOpened() {
        #expect(today(nil) == .ready)
        #expect(today(board()) == .ready)
        #expect(today(board()).line == "Ready")
    }

    @Test func inProgressOnceACellIsOpen() {
        var game = board()
        game.open(game.startHint!, at: t0)
        #expect(today(game, after: 42).line == "Continue · 0:42")
    }

    @Test func solvedShowsTheTime() {
        var game = board()
        game.open(game.startHint!, at: t0)
        for position in game.grid.allPositions where !game[position].isMine && game[position].state == .covered {
            game.open(position, at: t0.addingTimeInterval(102))
        }
        #expect(today(game, after: 500).line == "Done in 1:42")
        #expect(today(game).isDone)
    }

    @Test func aLostBoardIsDone() {
        var game = board()
        game.open(game.startHint!, at: t0)
        game.open(game.minePositions[0], at: t0.addingTimeInterval(20))
        let state = today(game)
        #expect(state.isDone)
        #expect(state.line.hasPrefix("Done · "))
        #expect(state.line.hasSuffix("% cleared"))
    }

    @Test func theRecordSurvivesLosingTheBoard() {
        var game = board()
        game.open(game.startHint!, at: t0)
        game.open(game.minePositions[0], at: t0.addingTimeInterval(20))
        var stats = StatsBook()
        stats.recordMines(game)
        #expect(today(nil, stats: stats).line == "Done for today")
    }

    @Test func yesterdaysBoardIsNotToday() {
        var game = board(at: t0.addingTimeInterval(-86_400))
        game.open(game.startHint!, at: t0)
        #expect(today(game) == .ready)
    }

    @Test func everyoneGetsTheSameBoardForTheSameDate() {
        #expect(board().minePositions == board(at: t0.addingTimeInterval(3_600)).minePositions)
        #expect(board().minePositions != board(at: t0.addingTimeInterval(86_400)).minePositions)
    }

    @Test func theDateIsGregorianWhateverThePhoneIsSetTo() {
        #expect(MinesGame.dailyCalendar.identifier == .gregorian)
        var buddhist = Calendar(identifier: .buddhist)
        buddhist.timeZone = utc.timeZone
        #expect(MinesGame.dailyID(for: t0, calendar: buddhist) != MinesGame.dailyID(for: t0, calendar: utc))
    }
}
