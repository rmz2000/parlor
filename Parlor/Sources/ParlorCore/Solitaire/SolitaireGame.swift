import Foundation

/// Klondike Solitaire.
///
/// Seven tableau columns, a stock to draw from (one or three at a time,
/// with unlimited passes), and four foundations built up by suit from ace
/// to king. "Opposite colour" means one solid suit (♠ ♣) and one outlined
/// suit (♡ ♢), matching how cards are drawn in Parlor.
///
/// A `Codable` value like the other games. Moves return ordered `Event`s
/// for the UI, and every move can be undone.
public struct SolitaireGame: Codable, Sendable {

    // MARK: Types

    public enum DrawMode: Int, Codable, Sendable, CaseIterable {
        case one = 1
        case three = 3
    }

    public enum Status: String, Codable, Sendable {
        case ready, playing, won
    }

    public enum Pile: Hashable, Codable, Sendable {
        case stock
        case waste
        case foundation(Suit)
        case tableau(Int)
    }

    /// A card in a tableau column, which may be face down.
    public struct Slot: Codable, Sendable, Equatable {
        public let card: Card
        public internal(set) var isFaceUp: Bool
    }

    public enum Event: Sendable, Equatable {
        case drew([Card])
        /// The waste was turned back over to make a new stock.
        case recycledWaste
        case moved([Card], from: Pile, to: Pile)
        /// A face-down card was turned up after the cards on it moved away.
        case flipped(Card, column: Int)
        case undid
        case won
    }

    public enum Failure: Error, Equatable {
        case illegalMove
        case nothingToUndo
        case gameOver
    }

    /// A suggested next step.
    public enum Hint: Sendable, Equatable {
        /// Move the card at `index` (and any cards on it) from `from` to `to`.
        case move(from: Pile, index: Int, to: Pile)
        case draw
    }

    /// A hint in words, like "7♠ to the 8♥" or "A♦ to the foundation".
    public func describe(_ hint: Hint) -> String {
        switch hint {
        case .draw:
            return stock.isEmpty ? "Turn the deck over" : "Draw a card"
        case .move(let from, let index, let to):
            let card: Card? = switch from {
            case .tableau(let column): tableau[column].indices.contains(index) ? tableau[column][index].card : nil
            case .waste: waste.last
            case .foundation(let suit): foundation(suit).last
            case .stock: nil
            }
            guard let card else { return "Draw a card" }
            let name = card.rank.label + card.suit.glyph + "\u{FE0E}"
            switch to {
            case .foundation:
                return "\(name) to the foundation"
            case .tableau(let column):
                guard let under = tableau[column].last?.card else { return "\(name) to the empty column" }
                return "\(name) to the \(under.rank.label)\(under.suit.glyph)\u{FE0E}"
            case .waste, .stock:
                return "Move the \(name)"
            }
        }
    }

    /// Everything on the table, so undo can restore it in one step.
    struct Layout: Codable, Sendable, Equatable {
        var stock: [Card] = []
        var waste: [Card] = []
        /// Indexed by `Suit.rawValue`.
        var foundations: [[Card]] = [[], [], [], []]
        var tableau: [[Slot]] = Array(repeating: [], count: 7)
    }

    // MARK: State

    public let seed: UInt64
    public let drawMode: DrawMode
    private(set) var layout: Layout
    public private(set) var status: Status = .ready
    /// Draws, moves and undos all count.
    public private(set) var moves = 0
    public private(set) var startedAt: Date?
    public private(set) var finishedAt: Date?
    /// When the clock was stopped, while the player is away from the game.
    public private(set) var pausedAt: Date?
    /// Time spent paused so far. Nil in saves from before games could pause.
    private var pausedTime: TimeInterval?
    private var history: [Layout] = []
    /// True when the solver proved this deal can be won.
    public internal(set) var verifiedWinnable = false
    /// Draws since anything else changed. Used to tell when hints are exhausted.
    private var drawsWithoutProgress = 0

    static let historyLimit = 200

    // MARK: Dealing

    public init(drawMode: DrawMode = .one, seed: UInt64 = .random(in: .min ... .max)) {
        self.seed = seed
        self.drawMode = drawMode
        var shoe = Shoe(decks: 1, seed: seed)
        var layout = Layout()
        // Deal row by row: column i gets i + 1 cards, only the last face up.
        for row in 0..<7 {
            for column in row..<7 {
                layout.tableau[column].append(Slot(card: shoe.draw(), isFaceUp: column == row))
            }
        }
        layout.stock = shoe.draw(shoe.count)
        self.layout = layout
    }

    /// A deal the solver has proved can be won ("winnable deals only").
    ///
    /// Tries deals from `seed` until one is proved, within `attempts`.
    /// Most deals are proved quickly, so this is nearly always the first
    /// or second try; if none is proved, the last deal is returned with
    /// `verifiedWinnable` false. Can take a moment: run it off the main thread.
    public static func winnable(
        drawMode: DrawMode = .one,
        seed: UInt64 = .random(in: .min ... .max),
        attempts: Int = 25,
        budget: Int = SolitaireSolver.defaultBudget
    ) -> SolitaireGame {
        var generator = SeededGenerator(seed: seed)
        var game = SolitaireGame(drawMode: drawMode, seed: generator.next())
        for attempt in 0..<attempts {
            if attempt > 0 {
                game = SolitaireGame(drawMode: drawMode, seed: generator.next())
            }
            if SolitaireSolver.isWinnable(game, budget: budget) {
                game.verifiedWinnable = true
                return game
            }
        }
        return game
    }

    /// A game set up with an exact layout, for tests.
    init(layout: Layout, drawMode: DrawMode = .one) {
        self.seed = 0
        self.drawMode = drawMode
        self.layout = layout
    }

    // MARK: Reading

    /// Cards left to draw. The next card drawn is the last.
    public var stock: [Card] { layout.stock }
    /// Drawn cards. Only the last is playable.
    public var waste: [Card] { layout.waste }
    public var tableau: [[Slot]] { layout.tableau }

    public func foundation(_ suit: Suit) -> [Card] {
        layout.foundations[suit.rawValue]
    }

    public var canUndo: Bool { !history.isEmpty && status != .won }

    /// Seconds played, not counting time spent paused.
    public func elapsed(at now: Date) -> TimeInterval {
        guard let startedAt else { return 0 }
        let end = finishedAt ?? pausedAt ?? now
        return max(0, end.timeIntervalSince(startedAt) - (pausedTime ?? 0))
    }

    /// Stops the clock. Does nothing unless a game is under way and running.
    public mutating func pause(at now: Date = Date()) {
        guard status == .playing, pausedAt == nil else { return }
        pausedAt = now
    }

    /// Starts the clock again after `pause`.
    public mutating func resume(at now: Date = Date()) {
        guard let since = pausedAt else { return }
        pausedTime = (pausedTime ?? 0) + max(0, now.timeIntervalSince(since))
        pausedAt = nil
    }

    /// The cards that would move if picked up at `index` of `pile`: a run
    /// from a tableau column, or the top card of the waste or a foundation.
    public func cards(at pile: Pile, index: Int) -> [Card]? {
        switch pile {
        case .stock:
            return nil
        case .waste:
            return layout.waste.last.map { [$0] }
        case .foundation(let suit):
            return layout.foundations[suit.rawValue].last.map { [$0] }
        case .tableau(let column):
            let slots = layout.tableau[column]
            guard slots.indices.contains(index), slots[index].isFaceUp else { return nil }
            return slots[index...].map(\.card)
        }
    }

    /// Where these cards could legally go.
    public func destinations(from pile: Pile, index: Int) -> [Pile] {
        guard let moving = cards(at: pile, index: index) else { return [] }
        var result: [Pile] = []
        if moving.count == 1, pile != .foundation(moving[0].suit),
           canPlaceOnFoundation(moving[0]) {
            result.append(.foundation(moving[0].suit))
        }
        for column in 0..<7 where pile != .tableau(column) {
            if canPlaceOnTableau(moving[0], column: column) {
                result.append(.tableau(column))
            }
        }
        return result
    }

    // MARK: Actions

    /// Draws from the stock, or turns the waste over when the stock is empty.
    @discardableResult
    public mutating func draw(at now: Date = Date()) throws(Failure) -> [Event] {
        guard status != .won else { throw .gameOver }
        guard !layout.stock.isEmpty || !layout.waste.isEmpty else { throw .illegalMove }
        begin(at: now)
        record()
        drawsWithoutProgress += 1

        if layout.stock.isEmpty {
            layout.stock = layout.waste.reversed()
            layout.waste = []
            return [.recycledWaste]
        }
        var drawn: [Card] = []
        for _ in 0..<min(drawMode.rawValue, layout.stock.count) {
            drawn.append(layout.stock.removeLast())
        }
        layout.waste += drawn
        return [.drew(drawn)]
    }

    /// Moves the card at `index` of `pile` (with any cards on it) to `destination`.
    @discardableResult
    public mutating func move(
        from pile: Pile, index: Int = 0, to destination: Pile, at now: Date = Date()
    ) throws(Failure) -> [Event] {
        guard status != .won else { throw .gameOver }
        guard destinations(from: pile, index: index).contains(destination),
              let moving = cards(at: pile, index: index)
        else { throw .illegalMove }

        begin(at: now)
        record()
        drawsWithoutProgress = 0

        // Take the cards off their pile.
        switch pile {
        case .waste: layout.waste.removeLast()
        case .foundation(let suit): layout.foundations[suit.rawValue].removeLast()
        case .tableau(let column): layout.tableau[column].removeLast(moving.count)
        case .stock: preconditionFailure("Cards never move from the stock directly")
        }

        // Put them down.
        switch destination {
        case .foundation(let suit): layout.foundations[suit.rawValue].append(moving[0])
        case .tableau(let column): layout.tableau[column] += moving.map { Slot(card: $0, isFaceUp: true) }
        case .stock, .waste: preconditionFailure("Cards never move onto the stock or waste")
        }

        var events: [Event] = [.moved(moving, from: pile, to: destination)]

        // Turn up the card underneath.
        if case .tableau(let column) = pile, let last = layout.tableau[column].indices.last,
           !layout.tableau[column][last].isFaceUp {
            layout.tableau[column][last].isFaceUp = true
            events.append(.flipped(layout.tableau[column][last].card, column: column))
        }

        if layout.foundations.allSatisfy({ $0.count == 13 }) {
            status = .won
            finishedAt = now
            events.append(.won)
        }
        return events
    }

    /// One-tap play: sends the cards to the best place, a foundation first,
    /// then a column with cards, then an empty column.
    @discardableResult
    public mutating func tap(_ pile: Pile, index: Int = 0, at now: Date = Date()) throws(Failure) -> [Event] {
        if pile == .stock {
            return try draw(at: now)
        }
        let options = destinations(from: pile, index: index)
        let foundation = options.first { if case .foundation = $0 { true } else { false } }
        let column = options.first { if case .tableau(let c) = $0 { !layout.tableau[c].isEmpty } else { false } }
        let empty = options.first { if case .tableau = $0 { true } else { false } }
        guard let destination = foundation ?? column ?? empty else { throw .illegalMove }
        return try move(from: pile, index: index, to: destination, at: now)
    }

    @discardableResult
    public mutating func undo() throws(Failure) -> [Event] {
        guard canUndo, let previous = history.popLast() else { throw .nothingToUndo }
        layout = previous
        moves += 1
        drawsWithoutProgress = 0
        return [.undid]
    }

    // MARK: Finishing

    /// True once every card is face up and the stock and waste are empty:
    /// the rest is just putting cards away.
    public var canAutoComplete: Bool {
        status != .won && layout.stock.isEmpty && layout.waste.isEmpty
            && layout.tableau.allSatisfy { $0.allSatisfy(\.isFaceUp) }
    }

    /// Puts every remaining card on the foundations, lowest first: the
    /// finishing cascade. Animate one `.moved` event at a time.
    @discardableResult
    public mutating func autoComplete(at now: Date = Date()) throws(Failure) -> [Event] {
        guard canAutoComplete else { throw .illegalMove }
        var events: [Event] = []
        while status != .won {
            // With everything face up, the lowest card left is always on top
            // of its column and always fits its foundation.
            let column = (0..<7)
                .filter { !layout.tableau[$0].isEmpty }
                .min { Self.lowRank(layout.tableau[$0].last!.card) < Self.lowRank(layout.tableau[$1].last!.card) }!
            let card = layout.tableau[column].last!.card
            events += try move(from: .tableau(column), index: layout.tableau[column].count - 1,
                               to: .foundation(card.suit), at: now)
        }
        return events
    }

    // MARK: Hints

    /// A useful next step, or nil when nothing helps any more (the game is
    /// stuck). Priorities: put a card away, uncover a face-down card, play
    /// from the waste, then draw.
    public func hint() -> Hint? {
        guard status != .won else { return nil }

        // 1. Anything that can go up to a foundation.
        for column in 0..<7 {
            if let top = layout.tableau[column].indices.last,
               destinations(from: .tableau(column), index: top).contains(where: isFoundation) {
                return .move(from: .tableau(column), index: top,
                             to: .foundation(layout.tableau[column][top].card.suit))
            }
        }
        if let card = layout.waste.last, canPlaceOnFoundation(card) {
            return .move(from: .waste, index: 0, to: .foundation(card.suit))
        }

        // 2. A run whose move uncovers a face-down card.
        for column in 0..<7 {
            guard let first = layout.tableau[column].firstIndex(where: \.isFaceUp), first > 0 else { continue }
            if let target = destinations(from: .tableau(column), index: first).first(where: { !isFoundation($0) }) {
                return .move(from: .tableau(column), index: first, to: target)
            }
        }

        // 3. The waste card onto a column.
        if !layout.waste.isEmpty,
           let target = destinations(from: .waste, index: 0).first(where: { !isFoundation($0) }) {
            return .move(from: .waste, index: 0, to: target)
        }

        // 4. Draw, unless a full pass of drawing has changed nothing.
        let deckSize = layout.stock.count + layout.waste.count
        guard deckSize > 0 else { return nil }
        let drawsPerPass = (deckSize + drawMode.rawValue - 1) / drawMode.rawValue + 1
        return drawsWithoutProgress <= drawsPerPass ? .draw : nil
    }

    // MARK: Rules

    private func canPlaceOnFoundation(_ card: Card) -> Bool {
        let pile = layout.foundations[card.suit.rawValue]
        return Self.lowRank(card) == (pile.last.map { Self.lowRank($0) + 1 } ?? 1)
    }

    private func canPlaceOnTableau(_ card: Card, column: Int) -> Bool {
        guard let top = layout.tableau[column].last else {
            return card.rank == .king
        }
        return top.isFaceUp
            && top.card.suit.isOutlined != card.suit.isOutlined
            && Self.lowRank(top.card) == Self.lowRank(card) + 1
    }

    /// Ranks with the ace low (1), as Solitaire counts them. The card
    /// engine ranks the ace high (14), as Poker does.
    static func lowRank(_ card: Card) -> Int {
        card.rank == .ace ? 1 : card.rank.rawValue
    }

    private func isFoundation(_ pile: Pile) -> Bool {
        if case .foundation = pile { true } else { false }
    }

    private mutating func begin(at now: Date) {
        resume(at: now)  // A move means the player is back.
        if status == .ready {
            status = .playing
            startedAt = now
        }
        moves += 1
    }

    private mutating func record() {
        history.append(layout)
        if history.count > Self.historyLimit {
            history.removeFirst(history.count - Self.historyLimit)
        }
    }
}
