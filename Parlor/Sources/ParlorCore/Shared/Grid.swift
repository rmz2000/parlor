/// A cell position on a rectangular board. Row 0 is the top.
public struct Position: Hashable, Codable, Sendable, CustomStringConvertible {
    public let row: Int
    public let column: Int

    public init(row: Int, column: Int) {
        self.row = row
        self.column = column
    }

    public var description: String { "(\(row), \(column))" }
}

/// The shape of a rectangular board: bounds checks, indexing and neighbours.
public struct GridGeometry: Hashable, Codable, Sendable {
    public let rows: Int
    public let columns: Int

    public init(rows: Int, columns: Int) {
        precondition(rows > 0 && columns > 0, "A grid needs at least one row and one column")
        self.rows = rows
        self.columns = columns
    }

    public var count: Int { rows * columns }

    public func contains(_ position: Position) -> Bool {
        (0..<rows).contains(position.row) && (0..<columns).contains(position.column)
    }

    public func index(of position: Position) -> Int {
        position.row * columns + position.column
    }

    public func position(at index: Int) -> Position {
        Position(row: index / columns, column: index % columns)
    }

    /// Every position, row by row from the top left.
    public var allPositions: [Position] {
        (0..<count).map(position(at:))
    }

    /// The up-to-eight surrounding positions that are on the board.
    public func neighbors(of position: Position) -> [Position] {
        var result: [Position] = []
        result.reserveCapacity(8)
        for dr in -1...1 {
            for dc in -1...1 where dr != 0 || dc != 0 {
                let candidate = Position(row: position.row + dr, column: position.column + dc)
                if contains(candidate) {
                    result.append(candidate)
                }
            }
        }
        return result
    }

    /// Neighbour indices, for code that works on flat arrays.
    func neighborIndices(of index: Int) -> [Int] {
        neighbors(of: position(at: index)).map(self.index(of:))
    }
}
