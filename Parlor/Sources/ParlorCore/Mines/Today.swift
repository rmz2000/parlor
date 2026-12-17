import Foundation

/// Where today's daily board stands, for the Today section on the home screen.
public enum Today: Equatable, Sendable {
    case ready
    case inProgress(elapsed: TimeInterval)
    case solved(time: TimeInterval)
    /// Played and lost. `cleared` is a whole percentage, when the board is
    /// still around to measure.
    case missed(cleared: Int?)

    public init(
        stats: StatsBook,
        board: MinesGame?,
        now: Date = Date(),
        calendar: Calendar = MinesGame.dailyCalendar
    ) {
        let id = MinesGame.dailyID(for: now, calendar: calendar)
        let board = board?.dailyID == id ? board : nil
        let cleared = board.map { Int(($0.clearedFraction * 100).rounded(.down)) }

        // The record is the last word: one attempt per day.
        if let result = stats.daily.results[id] {
            self = result.won ? .solved(time: result.time ?? 0) : .missed(cleared: cleared)
            return
        }
        switch board?.status {
        case .won?:
            self = .solved(time: board!.elapsed(at: board!.finishedAt ?? now))
        case .lost?:
            self = .missed(cleared: cleared)
        case .playing?:
            self = .inProgress(elapsed: board!.elapsed(at: now))
        case .ready?, nil:
            self = .ready
        }
    }

    public var isDone: Bool {
        switch self {
        case .solved, .missed: true
        case .ready, .inProgress: false
        }
    }

    /// The line under "Mines" in the Today section.
    public var line: String {
        switch self {
        case .ready: "Ready"
        case .inProgress(let elapsed): "Continue · \(ParlorFormat.duration(elapsed))"
        case .solved(let time): "Done in \(ParlorFormat.duration(time))"
        case .missed(let cleared?): "Done · \(cleared)% cleared"
        case .missed(nil): "Done for today"
        }
    }
}
