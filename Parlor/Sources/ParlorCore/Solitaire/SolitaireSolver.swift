import Foundation

/// Proves that a Klondike deal can be won.
///
/// The solver sees every card, face-down ones included (it knows the deal),
/// and searches for a full sequence of legal moves to a win. It only ever
/// makes legal moves, so a deal it calls winnable really is winnable; its
/// solution can be replayed through `SolitaireGame` to check (the tests do).
/// It also skips moves that can't help, so it may fail to prove some
/// winnable deals. That only means "winnable deals only" passes over them.
public enum SolitaireSolver {

    /// States explored before giving up on a deal.
    public static let defaultBudget = 20_000

    /// True if the solver found a way to win within `budget` states.
    public static func isWinnable(_ game: SolitaireGame, budget: Int = defaultBudget) -> Bool {
        solve(game, budget: budget).solution != nil
    }

    // MARK: Model

    /// A solver move, named by the cards involved so it can be replayed.
    enum Move: Equatable, Sendable {
        /// Put this card on its foundation.
        case foundation(UInt8)
        /// Move this card (and any cards on it) onto the column topped by
        /// `onto`, or into an empty column when `onto` is nil.
        case column(UInt8, onto: UInt8?)
    }

    struct Result {
        var solution: [Move]?
        var explored: Int
    }

    /// Cards as numbers 0–51: suit × 13 + rank − 1, with the ace as rank 1.
    static func code(_ card: Card) -> UInt8 {
        UInt8(card.suit.rawValue * 13 + SolitaireGame.lowRank(card) - 1)
    }

    @inline(__always) static func suit(_ c: UInt8) -> Int { Int(c) / 13 }
    @inline(__always) static func rank(_ c: UInt8) -> Int { Int(c) % 13 + 1 }
    /// Diamonds and hearts are the outlined suits.
    @inline(__always) static func outlined(_ c: UInt8) -> Bool { suit(c) == 1 || suit(c) == 2 }

    /// A compact copy of the table.
    struct State {
        /// Cards on each foundation, by suit.
        var foundations: [Int]
        /// Stock and waste as one sequence in drawing order.
        var talon: [UInt8]
        /// How many talon cards have been drawn; the waste top is `talon[drawn - 1]`.
        var drawn: Int
        var down: [[UInt8]]
        var up: [[UInt8]]

        init(_ game: SolitaireGame) {
            foundations = Suit.allCases.map { game.foundation($0).count }
            talon = game.waste.map(SolitaireSolver.code) + game.stock.reversed().map(SolitaireSolver.code)
            drawn = game.waste.count
            down = game.tableau.map { $0.filter { !$0.isFaceUp }.map { SolitaireSolver.code($0.card) } }
            up = game.tableau.map { $0.filter(\.isFaceUp).map { SolitaireSolver.code($0.card) } }
        }

        func fitsFoundation(_ c: UInt8) -> Bool {
            foundations[suit(c)] == rank(c) - 1
        }

        /// Nothing could ever need this card in a column again: both suits
        /// of the other colour are already past the rank that would go on it.
        func isSafeToPutAway(_ c: UInt8) -> Bool {
            let r = rank(c)
            if r <= 2 { return true }
            let others = outlined(c) ? [0, 3] : [1, 2]
            return others.allSatisfy { foundations[$0] >= r - 1 }
        }

        func fits(_ c: UInt8, onColumn d: Int) -> Bool {
            guard let top = up[d].last else { return down[d].isEmpty && rank(c) == 13 }
            return outlined(top) != outlined(c) && rank(top) == rank(c) + 1
        }

        /// A key that ignores column order, so the same position reached
        /// with columns swapped is only searched once.
        func key(drawCount: Int) -> [UInt8] {
            var key = foundations.map(UInt8.init)
            if drawCount > 1 { key.append(UInt8(drawn)) }
            key += talon
            key.append(254)
            let columns = (0..<7).map { down[$0] + [253] + up[$0] }.sorted { $0.lexicographicallyPrecedes($1) }
            for column in columns {
                key += column
                key.append(252)
            }
            return key
        }
    }
}

extension SolitaireSolver {

    // MARK: Search

    static func solve(_ game: SolitaireGame, budget: Int) -> Result {
        guard game.status != .won else { return Result(solution: [], explored: 0) }
        let drawCount = game.drawMode.rawValue

        var root = State(game)
        var rootMoves: [Move] = []
        normalize(&root, drawCount: drawCount, moves: &rootMoves)
        if isWon(root, drawCount: drawCount) {
            return Result(solution: rootMoves, explored: 1)
        }

        struct Frame {
            var children: [(moves: [Move], state: State)]
            var next = 0
        }
        var visited: Set<[UInt8]> = [root.key(drawCount: drawCount)]
        var stack = [Frame(children: children(of: root, drawCount: drawCount))]

        // Depth-first, best moves first. The path is the chosen child of
        // each frame on the stack.
        while !stack.isEmpty {
            let top = stack.count - 1
            guard stack[top].next < stack[top].children.count else {
                stack.removeLast()
                continue
            }
            let child = stack[top].children[stack[top].next]
            stack[top].next += 1

            guard visited.insert(child.state.key(drawCount: drawCount)).inserted else { continue }
            if visited.count > budget {
                return Result(solution: nil, explored: visited.count)
            }
            if isWon(child.state, drawCount: drawCount) {
                var path = rootMoves
                for frame in stack {
                    path += frame.children[frame.next - 1].moves
                }
                return Result(solution: path, explored: visited.count)
            }
            stack.append(Frame(children: children(of: child.state, drawCount: drawCount)))
        }
        return Result(solution: nil, explored: visited.count)
    }

    /// Won once nothing is face down and every remaining card can be
    /// reached: with draw one, any stock card can be drawn to whenever it's
    /// needed, so the rest always goes up. With draw three the stock must
    /// be empty too.
    static func isWon(_ state: State, drawCount: Int) -> Bool {
        state.down.allSatisfy(\.isEmpty) && (drawCount == 1 || state.talon.isEmpty)
    }

    /// Turns up uncovered cards and puts away every card that's safe to,
    /// recording the moves.
    static func normalize(_ state: inout State, drawCount: Int, moves: inout [Move]) {
        var changed = true
        while changed {
            changed = false
            for column in 0..<7 {
                if state.up[column].isEmpty, let card = state.down[column].popLast() {
                    state.up[column].append(card)
                    changed = true
                }
                if let card = state.up[column].last, state.fitsFoundation(card), state.isSafeToPutAway(card) {
                    state.up[column].removeLast()
                    state.foundations[suit(card)] += 1
                    moves.append(.foundation(card))
                    changed = true
                }
            }
            // With draw one, any stock card is always reachable.
            if drawCount == 1 {
                for index in state.talon.indices.reversed() {
                    let card = state.talon[index]
                    if state.fitsFoundation(card), state.isSafeToPutAway(card) {
                        state.talon.remove(at: index)
                        state.foundations[suit(card)] += 1
                        moves.append(.foundation(card))
                        changed = true
                    }
                }
                state.drawn = 0
            }
        }
    }

    /// Which talon cards can be brought to the top of the waste by drawing.
    static func reachableTalon(_ state: State, drawCount: Int) -> [Int] {
        let count = state.talon.count
        guard count > 0 else { return [] }
        if drawCount == 1 { return Array(0..<count) }

        var reachable: [Int] = []
        var position = state.drawn
        if position > 0 { reachable.append(position - 1) }
        var seen: Set<Int> = [position]
        while true {
            if position == count { position = 0 }  // Turn the waste over.
            position = min(position + drawCount, count)
            guard seen.insert(position).inserted else { break }
            if !reachable.contains(position - 1) { reachable.append(position - 1) }
        }
        return reachable
    }

    /// Useful moves from a position, best first, each followed by its
    /// automatic consequences.
    static func children(of state: State, drawCount: Int) -> [(moves: [Move], state: State)] {
        var tiers: [[(moves: [Move], state: State)]] = Array(repeating: [], count: 5)

        func add(_ tier: Int, _ move: Move, _ next: State) {
            var next = next
            var moves = [move]
            normalize(&next, drawCount: drawCount, moves: &moves)
            tiers[tier].append((moves, next))
        }

        /// Columns a card can move to: every fitting column with cards, and
        /// the first empty one (they're all alike).
        func targets(for card: UInt8, excluding source: Int?) -> [Int] {
            var result: [Int] = []
            var usedEmpty = false
            for column in 0..<7 where column != source && state.fits(card, onColumn: column) {
                if state.up[column].isEmpty {
                    if usedEmpty { continue }
                    usedEmpty = true
                }
                result.append(column)
            }
            return result
        }

        for column in 0..<7 where !state.up[column].isEmpty {
            let run = state.up[column]
            let hasDown = !state.down[column].isEmpty

            // The whole face-up run to another column.
            for target in targets(for: run[0], excluding: column) {
                let intoEmpty = state.up[target].isEmpty
                // A king run with nothing under it gains nothing from an empty column.
                if intoEmpty && !hasDown { continue }
                var next = state
                next.up[target] += run
                next.up[column] = []
                add(hasDown ? 0 : 4, .column(run[0], onto: state.up[target].last), next)
            }

            // The top card up to its foundation.
            if let top = run.last, state.fitsFoundation(top) {
                var next = state
                next.up[column].removeLast()
                next.foundations[suit(top)] += 1
                add(hasDown && run.count == 1 ? 0 : 2, .foundation(top), next)
            }

            // Part of the run, when that frees the card under it to go up.
            for start in run.indices.dropFirst() where state.fitsFoundation(run[start - 1]) {
                for target in targets(for: run[start], excluding: column) {
                    var next = state
                    next.up[target] += run[start...]
                    next.up[column].removeSubrange(start...)
                    add(3, .column(run[start], onto: state.up[target].last), next)
                }
            }
        }

        for index in reachableTalon(state, drawCount: drawCount) {
            let card = state.talon[index]
            var taken = state
            taken.talon.remove(at: index)
            taken.drawn = drawCount == 1 ? 0 : index

            if state.fitsFoundation(card) {
                var next = taken
                next.foundations[suit(card)] += 1
                add(1, .foundation(card), next)
            }
            for target in targets(for: card, excluding: nil) {
                var next = taken
                next.up[target].append(card)
                add(1, .column(card, onto: state.up[target].last), next)
            }
        }

        return tiers.flatMap { $0 }
    }
}

extension SolitaireSolver {

    // MARK: Replaying a solution

    enum ReplayError: Error {
        case cardNotFound(UInt8)
        case noDestination(Move)
        case illegal(Move)
        case notWon
    }

    /// Plays a solver solution through the real game rules, then finishes
    /// the game. Used to check that every claimed win is genuine.
    static func replay(_ moves: [Move], on start: SolitaireGame) throws -> SolitaireGame {
        var game = start
        for move in moves {
            switch move {
            case .foundation(let card):
                let (pile, index) = try bringToHand(card, in: &game)
                do { try game.move(from: pile, index: index, to: .foundation(Suit(rawValue: suit(card))!)) }
                catch { throw ReplayError.illegal(move) }
            case .column(let card, let onto):
                let (pile, index) = try bringToHand(card, in: &game)
                let target = (0..<7).first { column in
                    if let onto { return game.tableau[column].last.map { code($0.card) == onto } ?? false }
                    return game.tableau[column].isEmpty
                }
                guard let target else { throw ReplayError.noDestination(move) }
                do { try game.move(from: pile, index: index, to: .tableau(target)) }
                catch { throw ReplayError.illegal(move) }
            }
        }
        try finish(&game)
        guard game.status == .won else { throw ReplayError.notWon }
        return game
    }

    /// Finds a card face up in a column, or draws until it's on the waste.
    private static func bringToHand(_ card: UInt8, in game: inout SolitaireGame) throws -> (SolitaireGame.Pile, Int) {
        for column in 0..<7 {
            if let index = game.tableau[column].firstIndex(where: { $0.isFaceUp && code($0.card) == card }) {
                return (.tableau(column), index)
            }
        }
        let limit = 3 * (game.stock.count + game.waste.count + 2)
        for _ in 0..<limit {
            if let top = game.waste.last, code(top) == card { return (.waste, 0) }
            do { try game.draw() } catch { break }
        }
        throw ReplayError.cardNotFound(card)
    }

    /// Puts the remaining cards away: always the lowest card left, which
    /// always fits.
    private static func finish(_ game: inout SolitaireGame) throws {
        while game.status != .won {
            if game.canAutoComplete {
                try game.autoComplete()
                return
            }
            let candidates = game.tableau.compactMap { $0.last?.card } + game.stock + game.waste
            guard let lowest = candidates.min(by: { SolitaireGame.lowRank($0) < SolitaireGame.lowRank($1) }) else {
                throw ReplayError.notWon
            }
            let (pile, index) = try bringToHand(code(lowest), in: &game)
            do { try game.move(from: pile, index: index, to: .foundation(lowest.suit)) }
            catch { throw ReplayError.notWon }
        }
    }
}
