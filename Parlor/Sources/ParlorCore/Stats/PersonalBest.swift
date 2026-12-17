import Foundation

/// How a finished game compares with the best before it.
///
/// Result screens compute this before recording the game, so "before"
/// means the record as it stood when the game began.
public enum PersonalBest: Equatable, Sendable {
    /// Nothing to compare with: the first result of its kind.
    case first
    /// Better than the previous best, by `margin` (seconds or points).
    case improved(margin: Double)
    /// Exactly the previous best.
    case matched
    /// Short of the previous best, by `margin`.
    case behind(margin: Double, best: Double)

    public var isBest: Bool {
        switch self {
        case .first, .improved, .matched: true
        case .behind: false
        }
    }

    /// Times, where lower is better.
    public static func time(_ time: TimeInterval, previousBest: TimeInterval?) -> PersonalBest {
        guard let previousBest else { return .first }
        if time < previousBest { return .improved(margin: previousBest - time) }
        if time == previousBest { return .matched }
        return .behind(margin: time - previousBest, best: previousBest)
    }

    /// Scores and chip counts, where higher is better.
    public static func score(_ score: Int, previousBest: Int?) -> PersonalBest {
        guard let previousBest else { return .first }
        if score > previousBest { return .improved(margin: Double(score - previousBest)) }
        if score == previousBest { return .matched }
        return .behind(margin: Double(previousBest - score), best: Double(previousBest))
    }

    /// Places, where 1st is best and lower is better.
    public static func place(_ place: Int, previousBest: Int?) -> PersonalBest {
        guard let previousBest else { return .first }
        if place < previousBest { return .improved(margin: Double(previousBest - place)) }
        if place == previousBest { return .matched }
        return .behind(margin: Double(place - previousBest), best: Double(previousBest))
    }
}

extension MinesGame {
    /// Safe cells on the board.
    public var safeCellCount: Int { grid.count - mineCount }

    /// Safe cells you opened.
    public var safeCellsOpened: Int {
        cells.lazy.filter { $0.state == .opened && !$0.isMine }.count
    }

    /// How much of the board you cleared, from 0 to 1. A win is 1.
    public var clearedFraction: Double {
        safeCellCount == 0 ? 1 : Double(safeCellsOpened) / Double(safeCellCount)
    }
}
