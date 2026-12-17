/// Plays a board the way a careful human would, using only what is visible,
/// to check whether a layout can be cleared without ever guessing.
///
/// Rules, tried in order until one makes progress:
/// 1. **Single cell:** a number whose mines are all flagged makes its other
///    covered neighbours safe. A number with exactly as many covered
///    neighbours as missing mines makes all of them mines.
/// 2. **Subset:** if one number's covered neighbours are a subset of
///    another's, the difference holds the difference in their missing mines.
/// 3. **Total count:** when the remaining mines are zero, or equal to the
///    remaining covered cells, the rest is decided.
///
/// These cover the deductions most players make. Boards needing deeper
/// reasoning are rejected, so no-guess boards may come out a little easier
/// than random ones, which suits short phone sessions.
enum MinesSolver {

    static func canSolve(grid: GridGeometry, mines: Set<Position>, start: Position) -> Bool {
        var state = State(grid: grid, mines: mines)
        return state.solve(from: grid.index(of: start))
    }

    private struct Constraint {
        let unknown: Set<Int>
        let missing: Int
    }

    private struct State {
        enum Knowledge { case unknown, safe, mine }

        let grid: GridGeometry
        let isMine: [Bool]
        let adjacent: [Int]
        let neighbors: [[Int]]
        let mineCount: Int
        var knowledge: [Knowledge]
        var openedCount = 0
        var flaggedCount = 0

        init(grid: GridGeometry, mines: Set<Position>) {
            self.grid = grid
            let isMine = (0..<grid.count).map { mines.contains(grid.position(at: $0)) }
            let neighbors = (0..<grid.count).map { grid.neighborIndices(of: $0) }
            self.isMine = isMine
            self.neighbors = neighbors
            self.adjacent = neighbors.map { $0.filter { isMine[$0] }.count }
            self.mineCount = mines.count
            self.knowledge = Array(repeating: .unknown, count: grid.count)
        }

        mutating func solve(from start: Int) -> Bool {
            guard !isMine[start] else { return false }
            open(start)
            let safeTotal = grid.count - mineCount
            while openedCount < safeTotal {
                if applySingleCellRule() { continue }
                if applySubsetRule() { continue }
                if applyTotalCountRule() { continue }
                return false  // Stuck: the player would have to guess.
            }
            return true
        }

        // MARK: Actions

        mutating func open(_ index: Int) {
            var stack = [index]
            while let current = stack.popLast() {
                guard knowledge[current] == .unknown else { continue }
                // Deductions are sound, so this can only fail if a rule is wrong.
                assert(!isMine[current], "Solver tried to open a mine")
                knowledge[current] = .safe
                openedCount += 1
                if adjacent[current] == 0 {
                    stack.append(contentsOf: neighbors[current])
                }
            }
        }

        mutating func flag(_ index: Int) {
            guard knowledge[index] == .unknown else { return }
            assert(isMine[index], "Solver tried to flag a safe cell")
            knowledge[index] = .mine
            flaggedCount += 1
        }

        // MARK: Rules

        func constraints() -> [Constraint] {
            var result: [Constraint] = []
            for index in knowledge.indices where knowledge[index] == .safe && adjacent[index] > 0 {
                var unknown = Set<Int>()
                var flagged = 0
                for neighbor in neighbors[index] {
                    switch knowledge[neighbor] {
                    case .unknown: unknown.insert(neighbor)
                    case .mine: flagged += 1
                    case .safe: break
                    }
                }
                if !unknown.isEmpty {
                    result.append(Constraint(unknown: unknown, missing: adjacent[index] - flagged))
                }
            }
            return result
        }

        mutating func applySingleCellRule() -> Bool {
            var progressed = false
            for constraint in constraints() {
                if constraint.missing == 0 {
                    constraint.unknown.forEach { open($0) }
                    progressed = true
                } else if constraint.missing == constraint.unknown.count {
                    constraint.unknown.forEach { flag($0) }
                    progressed = true
                }
            }
            return progressed
        }

        mutating func applySubsetRule() -> Bool {
            let all = constraints()
            for small in all {
                for large in all where large.unknown.count > small.unknown.count
                    && small.unknown.isSubset(of: large.unknown) {
                    let rest = large.unknown.subtracting(small.unknown)
                    let restMines = large.missing - small.missing
                    if restMines == 0 {
                        rest.forEach { open($0) }
                        return true
                    }
                    if restMines == rest.count {
                        rest.forEach { flag($0) }
                        return true
                    }
                }
            }
            return false
        }

        mutating func applyTotalCountRule() -> Bool {
            let unknown = knowledge.indices.filter { knowledge[$0] == .unknown }
            guard !unknown.isEmpty else { return false }
            let remainingMines = mineCount - flaggedCount
            if remainingMines == 0 {
                unknown.forEach { open($0) }
                return true
            }
            if remainingMines == unknown.count {
                unknown.forEach { flag($0) }
                return true
            }
            return false
        }
    }
}
