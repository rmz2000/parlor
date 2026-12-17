import Foundation
import Testing
@testable import ParlorCore

@Suite("Home screen lines")
struct HomeScreenLineTests {
    private let t0 = Date(timeIntervalSince1970: 1_000_000)
    private let english = Locale(identifier: "en_US")

    private func allLines(_ file: SaveFile) -> [LauncherLine] {
        [.mines(file), .blackjack(file, locale: english), .poker(file), .solitaire(file), .pinball(file, locale: english)]
    }

    private func minesUnderWay(_ difficulty: MinesDifficulty) -> MinesGame {
        var game = MinesGame(difficulty: difficulty, seed: 3)
        game.open(Position(row: 0, column: 0), at: t0)
        #expect(game.status == .playing)
        return game
    }

    @Test func aNewPlayerSeesHowLongEachGameTakes() {
        #expect(allLines(SaveFile()).map(\.text) == ["1–3 min", "3–5 min", "10–15 min", "5–10 min", "1 min"])
        #expect(allLines(SaveFile()).allSatisfy { !$0.isContinue })
    }

    @Test func aBestFollowsTheEstimate() throws {
        let json = #"{"version":2,"stats":{"pinball":{"games":3,"bestScore":4600}}}"#
        let file = try JSONDecoder().decode(SaveFile.self, from: Data(json.utf8))
        #expect(LauncherLine.pinball(file, locale: english).text == "1 min · Best 4,600")
    }

    @Test func aZeroScoreIsNotABest() {
        var file = SaveFile()
        file.stats.recordPinball(score: 0, gameID: "a")
        #expect(LauncherLine.pinball(file).text == "1 min")
    }

    @Test func aZeroSecondWinIsNotABest() throws {
        let json = #"{"version":2,"stats":{"solitaire":{"played":1,"won":1,"bestTime":0}}}"#
        let file = try JSONDecoder().decode(SaveFile.self, from: Data(json.utf8))
        #expect(LauncherLine.solitaire(file).text == "5–10 min")
    }

    @Test func pinballContinuesOnItsBall() {
        var file = SaveFile()
        file.pinball = PinballGame(score: 0, ball: 2, islandShots: 0, gameID: "a", motion: nil)
        #expect(LauncherLine.pinball(file) == LauncherLine(text: "Continue · Ball 2", isContinue: true))
    }

    @Test func minesContinuesOnItsDifficulty() {
        var file = SaveFile()
        file.mines = minesUnderWay(.easy)
        #expect(LauncherLine.mines(file) == LauncherLine(text: "Continue · Easy", isContinue: true))
    }

    @Test func aMinesGamePutAsideStillCounts() {
        var file = SaveFile()
        file.mines = minesUnderWay(.easy)
        file.switchMines(to: .hard, at: t0)
        #expect(file.unfinishedMines == .easy)
        #expect(LauncherLine.mines(file).text == "Continue · Easy")
    }

    @Test func theDailyBoardDoesNotCountAsAMinesGame() {
        var file = SaveFile()
        var daily = MinesGame.daily(for: t0)
        daily.open(daily.startHint!, at: t0)
        file.dailyMines = daily
        #expect(!LauncherLine.mines(file).isContinue)
    }

    @Test func solitaireContinuesOnceAMoveIsMade() throws {
        var file = SaveFile()
        file.solitaire = SolitaireGame(seed: 5)
        #expect(!LauncherLine.solitaire(file).isContinue)
        _ = try file.solitaire?.draw(at: t0)
        #expect(LauncherLine.solitaire(file) == LauncherLine(text: "Continue · 1 move", isContinue: true))
    }

    @Test func blackjackContinuesMidRun() throws {
        var file = SaveFile()
        file.blackjack = BlackjackGame(seed: 1)
        #expect(!LauncherLine.blackjack(file).isContinue)
        _ = try file.blackjack?.deal(bet: 10)
        #expect(LauncherLine.blackjack(file) == LauncherLine(text: "Continue · Hand 1", isContinue: true))
    }

    @Test func pokerContinuesMidTournament() throws {
        var file = SaveFile()
        file.poker = PokerTable(seed: 1)
        #expect(!LauncherLine.poker(file).isContinue)
        _ = try file.poker?.startHand()
        #expect(LauncherLine.poker(file) == LauncherLine(text: "Continue · Hand 1", isContinue: true))
    }
}
