import Foundation

/// A no-limit Texas Hold'em sit-and-go: you against four computer players.
///
/// Everyone starts with the same stack. The blinds go up every few hands,
/// and players who run out of chips are out, in the order they went. The
/// tournament ends when you're out or when you hold every chip. Your
/// result is the place you finished.
///
/// The player always sits in seat 0.
///
/// Like the other games, a `Codable` value whose actions return ordered
/// `Event`s. Opponents act inside those calls, so one call to `act` plays
/// on until it's your turn again or the hand is over.
public struct PokerTable: Codable, Sendable {

    // MARK: Types

    public struct Blinds: Codable, Sendable, Equatable {
        public let small: Int
        public let big: Int

        public init(_ small: Int, _ big: Int) {
            self.small = small
            self.big = big
        }
    }

    public struct Config: Codable, Sendable, Equatable {
        public var opponents = 4
        /// Every player's stack at the start.
        public var startingStack = 1_000
        /// The blinds go up after this many hands.
        public var handsPerLevel = 6
        /// The blinds at each level. The last level repeats until the end;
        /// by then a single blind is most of a stack, so the tournament
        /// always finishes.
        public var levels: [Blinds] = [
            Blinds(10, 20), Blinds(15, 30), Blinds(25, 50), Blinds(50, 100),
            Blinds(75, 150), Blinds(100, 200), Blinds(150, 300), Blinds(200, 400),
            Blinds(300, 600), Blinds(500, 1_000), Blinds(750, 1_500), Blinds(1_000, 2_000),
        ]

        public init() {}
        public static let standard = Config()

        public var players: Int { opponents + 1 }
    }

    public enum Phase: String, Codable, Sendable {
        /// Seated, no hand dealt yet.
        case waiting
        /// Your turn: read `options`, then call `act`.
        case playerTurn
        /// The hand is over. Call `startHand` for the next one.
        case handOver
        /// You're out, or you've won. Read `result`.
        case finished
    }

    public enum Street: String, Codable, Sendable {
        case preflop, flop, turn, river, showdown
    }

    public enum Action: Codable, Sendable, Equatable {
        case fold
        case check
        case call
        /// Bet or raise so this seat's total for the street is `to`.
        case raise(to: Int)
        case allIn
    }

    /// What the player may do right now.
    public struct Options: Sendable, Equatable {
        public let canCheck: Bool
        /// Chips needed to call. Less than the bet if calling puts you all in.
        public let callAmount: Int
        public let canRaise: Bool
        /// The smallest legal raise, as a street total.
        public let minimumRaiseTo: Int
        /// Raising to this puts you all in.
        public let maximumRaiseTo: Int
    }

    /// Whether `action` would put every chip the player has into the pot,
    /// however it's phrased: All in itself, a call for their whole stack,
    /// or a raise to the maximum.
    public func commitsAllChips(_ action: Action) -> Bool {
        guard let options else { return false }
        switch action {
        case .allIn: return true
        case .call: return options.callAmount > 0 && options.callAmount >= player.stack
        case .raise(let amount): return amount >= options.maximumRaiseTo
        case .fold, .check: return false
        }
    }

    public struct Seat: Codable, Sendable, Identifiable, Equatable {
        public let id: Int
        public internal(set) var name: String
        public let isPlayer: Bool
        /// How a computer opponent plays. Nil for the player.
        public internal(set) var style: PokerStyle?
        public internal(set) var stack: Int
        /// Opponents' cards are only public after a showdown event.
        public internal(set) var holeCards: [Card] = []
        public internal(set) var hasFolded = false
        public internal(set) var isAllIn = false
        /// Chips put in on the current street.
        public internal(set) var streetBet = 0
        /// Chips put in this hand, across all streets.
        public internal(set) var handTotal = 0
        /// The place this seat finished, once it's out (or has won).
        public internal(set) var place: Int?
        var needsToAct = false
        var canRaise = true

        public var isInHand: Bool { !holeCards.isEmpty && !hasFolded }
        /// Not knocked out. A seat that's all in mid-hand is still alive.
        public var isAlive: Bool { stack > 0 || place == nil }
        var canAct: Bool { isInHand && !isAllIn }
    }

    public enum Event: Sendable, Equatable {
        /// The blinds went up at the start of this hand.
        case blindsRaised(level: Int, blinds: Blinds)
        case handStarted(number: Int, button: Int)
        case postedBlind(seat: Int, amount: Int)
        /// Two cards each. Only yours are face up.
        case dealtHoleCards
        /// `streetTotal` is the seat's total bet on this street afterwards.
        case acted(seat: Int, action: Action, streetTotal: Int)
        case dealtBoard(Street, [Card])
        case showedDown(seat: Int, cards: [Card], hand: PokerHandValue)
        /// `hand` and `bestFive` are nil and empty when nobody else was left
        /// to contest the pot.
        case wonPot(seat: Int, amount: Int, hand: PokerHandValue?, bestFive: [Card])
        /// Chips nobody else could match, given back after a showdown.
        case returned(seat: Int, amount: Int)
        case handEnded
        /// This seat ran out of chips and finished in `place`.
        case eliminated(seat: Int, place: Int)
        /// The tournament is over for you: `place` 1 means you won.
        case tournamentEnded(place: Int)
    }

    /// Your side of one finished hand.
    public struct HandSummary: Codable, Sendable, Equatable {
        public let number: Int
        /// Chips you put in.
        public let putIn: Int
        /// Chips you won from pots.
        public let won: Int
        /// Chips nobody could match, given back to you.
        public let returned: Int
        /// Your hand, if you reached a showdown.
        public let shownHand: PokerHandValue?

        public var net: Int { won + returned - putIn }
    }

    /// How the tournament went for you.
    public struct Result: Codable, Sendable, Equatable {
        /// 1 is a win.
        public let place: Int
        public let players: Int
        public let handsPlayed: Int
        public let finalChips: Int
        /// Your largest stack between hands.
        public let peakChips: Int
    }

    public enum Failure: Error, Equatable {
        case wrongPhase
        case illegalAction
        /// The tournament is over. Start a new `PokerTable`.
        case tournamentOver
    }

    // MARK: State

    /// Identifies this sitting, so stats never record the same hand twice.
    public let id: UUID
    public let config: Config
    public private(set) var seats: [Seat]
    public private(set) var board: [Card] = []
    public private(set) var street: Street = .preflop
    public private(set) var phase: Phase = .waiting
    public private(set) var button: Int
    public private(set) var handNumber = 0
    /// The blind level in play, counting from 0.
    public private(set) var level = 0
    /// Your largest stack between hands.
    public private(set) var peakChips: Int
    /// The street's highest total bet, which others must match.
    public private(set) var currentBet = 0
    /// The size of the last full raise. The next raise must be at least this big.
    public private(set) var minimumRaise: Int
    public private(set) var toAct: Int?
    /// How the last finished hand went for you, for stats.
    public private(set) var lastHand: HandSummary?
    private var shoe: Shoe
    var generator: SeededGenerator

    // Test hooks: used only by tests to set up exact situations.
    /// When set, the next hand deals these cards in order instead of shuffling.
    var testingDeck: [Card]?
    /// When not empty, opponents take these actions in order instead of thinking.
    var testingOpponentActions: [Action] = []

    // MARK: Starting

    /// Seats you and four opponents with equal stacks.
    public init(config: Config = .standard, seed: UInt64 = .random(in: .min ... .max)) {
        precondition((1...7).contains(config.opponents), "Between 1 and 7 opponents")
        precondition(!config.levels.isEmpty && config.handsPerLevel > 0, "A tournament needs blinds")

        self.id = UUID()
        self.config = config
        minimumRaise = config.levels[0].big
        peakChips = config.startingStack
        generator = SeededGenerator(seed: seed)
        shoe = Shoe(decks: 1, seed: SeededGenerator.stableSeed("parlor.poker.\(seed)"))

        var roster = PokerPersona.roster
        generator.shuffle(&roster)
        var seats = [Seat(id: 0, name: "You", isPlayer: true, style: nil, stack: config.startingStack)]
        for index in 1...config.opponents {
            let persona = roster[index - 1]
            seats.append(Seat(id: index, name: persona.name, isPlayer: false,
                              style: persona.style, stack: config.startingStack))
        }
        self.seats = seats
        button = generator.nextInt(upperBound: seats.count)
    }

    // MARK: Reading

    public var player: Seat { seats[0] }

    /// The blinds for the current level.
    public var blinds: Blinds { Self.blinds(at: level, config: config) }

    /// The blinds the next hand will be played at.
    public var nextHandBlinds: Blinds { Self.blinds(at: Self.level(forHand: handNumber + 1, config: config), config: config) }

    static func level(forHand number: Int, config: Config) -> Int {
        max(0, number - 1) / config.handsPerLevel
    }

    static func blinds(at level: Int, config: Config) -> Blinds {
        config.levels[min(level, config.levels.count - 1)]
    }

    /// Players still in the tournament.
    public var playersLeft: Int { seats.filter(\.isAlive).count }

    /// The seat with the most chips, or nil if two or more are tied for it.
    /// Counts chips already bet in a hand that's under way.
    public var leader: Int? {
        let totals = seats.map { $0.stack + (phase == .playerTurn ? $0.handTotal : 0) }
        guard let top = totals.max(), top > 0, totals.filter({ $0 == top }).count == 1 else { return nil }
        return totals.firstIndex(of: top)
    }

    /// Your result, once the tournament is over.
    public var result: Result? {
        guard phase == .finished, let place = seats[0].place else { return nil }
        return Result(place: place, players: seats.count, handsPlayed: handNumber,
                      finalChips: seats[0].stack, peakChips: peakChips)
    }

    /// Everything bet this hand, including the current street.
    public var pot: Int { seats.reduce(0) { $0 + $1.handTotal } }

    /// Your choices, when it's your turn.
    public var options: Options? {
        guard phase == .playerTurn else { return nil }
        return options(for: 0)
    }

    func options(for index: Int) -> Options {
        let seat = seats[index]
        let toCall = max(0, currentBet - seat.streetBet)
        let maxTo = seat.streetBet + seat.stack
        let someoneCanRespond = seats.contains { $0.id != index && $0.canAct }
        let canRaise = seat.canRaise && someoneCanRespond && maxTo > currentBet
        return Options(
            canCheck: toCall == 0,
            callAmount: min(toCall, seat.stack),
            canRaise: canRaise,
            minimumRaiseTo: min(currentBet + minimumRaise, maxTo),
            maximumRaiseTo: maxTo
        )
    }

    // MARK: Playing

    /// Deals the next hand: moves the button, posts blinds, deals two cards
    /// each, and lets opponents act until it's your turn.
    @discardableResult
    public mutating func startHand() throws(Failure) -> [Event] {
        guard phase != .finished else { throw .tournamentOver }
        guard phase == .waiting || phase == .handOver else { throw .wrongPhase }

        var events: [Event] = []
        handNumber += 1
        let newLevel = Self.level(forHand: handNumber, config: config)
        if newLevel != level {
            level = newLevel
            events.append(.blindsRaised(level: level, blinds: blinds))
        }
        for index in seats.indices {
            seats[index].holeCards = []
            seats[index].hasFolded = false
            seats[index].isAllIn = false
            seats[index].streetBet = 0
            seats[index].handTotal = 0
            seats[index].needsToAct = false
            seats[index].canRaise = true
        }
        board = []
        street = .preflop
        if let testingDeck {
            shoe = Shoe(arranged: testingDeck)
            self.testingDeck = nil
        } else {
            shoe.shuffle()
        }

        let dealtIn = { (seat: Seat) in seat.stack > 0 }
        button = nextSeat(after: button, where: dealtIn)!
        events.append(.handStarted(number: handNumber, button: button))

        // Decide who's in before the blinds: a blind can put a short
        // stack all in, and that player still gets cards.
        let order = seatOrder(startingAfter: button).filter { dealtIn(seats[$0]) }

        // Heads-up, the button posts the small blind.
        let headsUp = order.count == 2
        let smallBlindSeat = headsUp ? button : nextSeat(after: button, where: dealtIn)!
        let bigBlindSeat = nextSeat(after: smallBlindSeat, where: dealtIn)!
        for (seat, blind) in [(smallBlindSeat, blinds.small), (bigBlindSeat, blinds.big)] {
            let amount = min(blind, seats[seat].stack)
            put(amount, from: seat)
            events.append(.postedBlind(seat: seat, amount: amount))
        }
        currentBet = blinds.big
        minimumRaise = blinds.big

        // Two passes, one card at a time, starting left of the button.
        for _ in 0..<2 {
            for seat in order {
                seats[seat].holeCards.append(shoe.draw())
            }
        }
        events.append(.dealtHoleCards)

        openBetting()
        toAct = nextActor(after: bigBlindSeat)
        events += run()
        return events
    }

    /// Your action. Opponents then act until it's your turn again or the
    /// hand ends.
    @discardableResult
    public mutating func act(_ action: Action) throws(Failure) -> [Event] {
        guard phase == .playerTurn, toAct == 0 else { throw .wrongPhase }
        guard let event = apply(action, seat: 0) else { throw .illegalAction }
        toAct = nextActor(after: 0)
        return [event] + run()
    }

    // MARK: Hand flow

    /// Plays opponents' turns and deals streets until the player must act
    /// or the hand is over.
    private mutating func run() -> [Event] {
        var events: [Event] = []
        while true {
            if seats.filter(\.isInHand).count == 1 {
                return events + finishHand()
            }
            if !seats.contains(where: { $0.canAct && $0.needsToAct }) {
                if street == .river {
                    return events + finishHand()
                }
                events += dealNextStreet()
                continue
            }
            guard let index = toAct else {
                preconditionFailure("Someone needs to act but nobody is next")
            }
            if seats[index].isPlayer {
                phase = .playerTurn
                return events
            }
            let decision = decideOpponentAction(seat: index)
            guard let event = apply(decision, seat: index) else {
                preconditionFailure("Opponent chose an illegal action: \(decision)")
            }
            events.append(event)
            toAct = nextActor(after: index)
        }
    }

    /// Marks who still has to act on a new street. With fewer than two
    /// players able to bet, there's nothing to bet on and the board runs out.
    private mutating func openBetting() {
        let actors = seats.indices.filter { seats[$0].canAct }
        for index in actors {
            seats[index].needsToAct = true
            seats[index].canRaise = true
        }
        if actors.count == 1, seats[actors[0]].streetBet >= currentBet {
            seats[actors[0]].needsToAct = false
        }
    }

    private mutating func dealNextStreet() -> [Event] {
        for index in seats.indices {
            seats[index].streetBet = 0
        }
        currentBet = 0
        minimumRaise = blinds.big

        let newCards: [Card]
        switch street {
        case .preflop:
            street = .flop
            newCards = shoe.draw(3)
        case .flop:
            street = .turn
            newCards = [shoe.draw()]
        case .turn:
            street = .river
            newCards = [shoe.draw()]
        case .river, .showdown:
            preconditionFailure("No street after the river")
        }
        board += newCards

        openBetting()
        toAct = nextActor(after: button)
        return [.dealtBoard(street, newCards)]
    }

    /// Applies an action if it's legal. Returns its event, or nil if illegal.
    private mutating func apply(_ action: Action, seat index: Int) -> Event? {
        let options = options(for: index)
        var normalized = action

        // All-in becomes a call or a raise depending on the stack.
        if action == .allIn {
            if options.maximumRaiseTo > currentBet && options.canRaise {
                normalized = .raise(to: options.maximumRaiseTo)
            } else {
                normalized = .call
            }
        }

        switch normalized {
        case .fold:
            seats[index].hasFolded = true

        case .check:
            guard options.canCheck else { return nil }

        case .call:
            guard !options.canCheck else { return nil }
            put(options.callAmount, from: index)

        case .raise(let target):
            guard options.canRaise,
                  target > currentBet,
                  target >= options.minimumRaiseTo,
                  target <= options.maximumRaiseTo
            else { return nil }

            let raiseSize = target - currentBet
            let isFullRaise = raiseSize >= minimumRaise
            put(target - seats[index].streetBet, from: index)
            currentBet = target

            for other in seats.indices where other != index && seats[other].canAct {
                if isFullRaise {
                    // A full raise reopens the betting for everyone.
                    seats[other].needsToAct = true
                    seats[other].canRaise = true
                } else if seats[other].streetBet < target {
                    // A short all-in: players who already acted may only
                    // call or fold.
                    if !seats[other].needsToAct {
                        seats[other].canRaise = false
                    }
                    seats[other].needsToAct = true
                }
            }
            if isFullRaise {
                minimumRaise = raiseSize
            }

        case .allIn:
            preconditionFailure("Normalized above")
        }

        seats[index].needsToAct = false
        let reported: Action = seats[index].isAllIn ? .allIn : normalized
        return .acted(seat: index, action: reported, streetTotal: seats[index].streetBet)
    }

    /// Shows down if needed, splits every pot, and ends the hand.
    private mutating func finishHand() -> [Event] {
        var events: [Event] = []
        toAct = nil
        let live = seats.indices.filter { seats[$0].isInHand }

        if live.count == 1 {
            // Everyone else folded. Any part of the winner's bet nobody
            // matched goes back to them; the rest is what they won.
            let winner = live[0]
            let matched = seats.indices.filter { $0 != winner }.map { seats[$0].handTotal }.max() ?? 0
            let uncalled = max(0, seats[winner].handTotal - matched)
            let amount = pot - uncalled
            seats[winner].stack += pot
            if uncalled > 0 {
                events.append(.returned(seat: winner, amount: uncalled))
            }
            events.append(.wonPot(seat: winner, amount: amount, hand: nil, bestFive: []))
        } else {
            street = .showdown
            var best: [Int: (value: PokerHandValue, cards: [Card])] = [:]
            for seat in seatOrder(startingAfter: button) where seats[seat].isInHand {
                let result = PokerEvaluator.bestFive(seats[seat].holeCards + board)
                best[seat] = result
                events.append(.showedDown(seat: seat, cards: seats[seat].holeCards, hand: result.value))
            }

            let contributions = Dictionary(uniqueKeysWithValues: seats.map { ($0.id, $0.handTotal) })
            let folded = Set(seats.filter(\.hasFolded).map(\.id))
            for pot in PokerPots.make(contributions: contributions, folded: folded) {
                if pot.eligibleSeats.count == 1 {
                    // An uncalled bet, or chips nobody else could match.
                    let seat = pot.eligibleSeats[0]
                    seats[seat].stack += pot.amount
                    events.append(.returned(seat: seat, amount: pot.amount))
                    continue
                }
                let top = pot.eligibleSeats.map { best[$0]!.value }.max()!
                // Odd chips go to the winners closest to the button's left.
                let winners = seatOrder(startingAfter: button)
                    .filter { pot.eligibleSeats.contains($0) && best[$0]!.value == top }
                let share = pot.amount / winners.count
                let oddChips = pot.amount % winners.count
                for (position, seat) in winners.enumerated() {
                    let amount = share + (position < oddChips ? 1 : 0)
                    seats[seat].stack += amount
                    events.append(.wonPot(seat: seat, amount: amount,
                                          hand: best[seat]!.value, bestFive: best[seat]!.cards))
                }
            }
        }

        let playerWon = events.reduce(0) { total, event in
            if case .wonPot(seat: 0, let amount, _, _) = event { return total + amount }
            return total
        }
        let playerReturned = events.reduce(0) { total, event in
            if case .returned(seat: 0, let amount) = event { return total + amount }
            return total
        }
        let playerShown = events.lazy.compactMap { event -> PokerHandValue? in
            if case .showedDown(seat: 0, _, let hand) = event { return hand }
            return nil
        }.first
        lastHand = HandSummary(number: handNumber, putIn: seats[0].handTotal,
                               won: playerWon, returned: playerReturned, shownHand: playerShown)
        peakChips = max(peakChips, seats[0].stack)

        phase = .handOver
        events.append(.handEnded)
        events += settleEliminations()
        return events
    }

    /// Gives a place to everyone who ran out of chips this hand, and ends
    /// the tournament if you're out or nobody else is left.
    private mutating func settleEliminations() -> [Event] {
        var events: [Event] = []
        // Whoever started the hand with more chips finishes higher; a tie
        // goes to the seat first after the button.
        let order = seatOrder(startingAfter: button)
        let busted = seats.indices
            .filter { seats[$0].stack == 0 && seats[$0].place == nil }
            .sorted { a, b in
                seats[a].handTotal != seats[b].handTotal
                    ? seats[a].handTotal > seats[b].handTotal
                    : order.firstIndex(of: a)! < order.firstIndex(of: b)!
            }
        let alive = seats.filter { $0.stack > 0 }.count
        for (offset, seat) in busted.enumerated() {
            let place = alive + offset + 1
            seats[seat].place = place
            events.append(.eliminated(seat: seat, place: place))
        }

        if alive == 1, let winner = seats.indices.first(where: { seats[$0].stack > 0 }) {
            seats[winner].place = 1
        }
        if let place = seats[0].place {
            phase = .finished
            events.append(.tournamentEnded(place: place))
        }
        return events
    }

    // MARK: Seats

    /// Test hook: makes `seat` the button for the next hand.
    mutating func setButtonForNextHand(_ seat: Int) {
        button = (seat - 1 + seats.count) % seats.count
    }

    /// Test hook: sets a seat's stack between hands.
    mutating func setStack(_ amount: Int, seat: Int) {
        seats[seat].stack = amount
    }

    private mutating func put(_ amount: Int, from index: Int) {
        precondition(amount >= 0 && amount <= seats[index].stack, "Can't bet more than the stack")
        seats[index].stack -= amount
        seats[index].streetBet += amount
        seats[index].handTotal += amount
        if seats[index].stack == 0 {
            seats[index].isAllIn = true
        }
    }

    /// Seat indices clockwise, starting with the one after `start`.
    func seatOrder(startingAfter start: Int) -> [Int] {
        (1...seats.count).map { (start + $0) % seats.count }
    }

    private func nextSeat(after start: Int, where condition: (Seat) -> Bool) -> Int? {
        seatOrder(startingAfter: start).first { condition(seats[$0]) }
    }

    private func nextActor(after start: Int) -> Int? {
        nextSeat(after: start) { $0.canAct && $0.needsToAct }
    }
}
