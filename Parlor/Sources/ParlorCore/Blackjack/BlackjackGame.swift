import Foundation

/// A hand's Blackjack total. Soft means an ace is counting as 11.
public struct BlackjackTotal: Equatable, Sendable {
    public let value: Int
    public let isSoft: Bool

    public init(_ cards: [Card]) {
        var total = 0
        var hasAce = false
        for card in cards {
            switch card.rank {
            case .ace:
                total += 1
                hasAce = true
            case .jack, .queen, .king:
                total += 10
            default:
                total += card.rank.rawValue
            }
        }
        // At most one ace can ever count as 11.
        if hasAce && total + 10 <= 21 {
            value = total + 10
            isSoft = true
        } else {
            value = total
            isSoft = false
        }
    }

    public var isBust: Bool { value > 21 }
}

/// One run of Blackjack: a single shoe, played from 1,000 chips.
///
/// A run ends when the shoe reaches its cut card (about 15–20 hands) or
/// when you can't cover the smallest bet. Your score is the chips you end
/// with. The shoe is never reshuffled mid-run, so every run has the same
/// shape and a clear finish.
///
/// Like `MinesGame`, a plain `Codable` value. Every action returns the
/// `Event`s it caused, in order, so the UI can play them back one by one:
/// deal a card, flip the hole card, slide chips.
public struct BlackjackGame: Codable, Sendable {

    // MARK: Types

    public struct Rules: Codable, Sendable, Equatable {
        /// Two decks with the cut card 16 from the end deals about 15–20 hands.
        public var decks = 2
        /// Dealer stands on soft 17 by default.
        public var dealerHitsSoft17 = false
        public var doubleAfterSplit = true
        /// Splitting three times makes four hands.
        public var maxHands = 4
        public var minimumBet = 10
        public var maximumBet = 500
        /// Bets go up in steps of this size, so 3:2 payouts are whole chips.
        public var betStep = 10
        public var startingChips = 1_000
        /// The run ends once this few cards are left after a round.
        public var cutCard = 16

        public init() {}

        public static let standard = Rules()
    }

    /// Why a run finished.
    public enum Ending: String, Codable, Sendable {
        /// The cut card came out: the shoe is done.
        case shoeFinished
        /// Fewer chips left than the smallest bet.
        case outOfChips
    }

    public enum Phase: String, Codable, Sendable {
        /// Waiting for a bet.
        case betting
        /// The player is deciding on `activeHand`.
        case playerTurn
        /// The round is over. `deal` starts the next one, unless `ending` is set.
        case settled
    }

    public enum Seat: Codable, Sendable, Equatable {
        case dealer
        case player(handID: Int)
    }

    public enum Action: String, CaseIterable, Sendable {
        case hit, stand, double, split
    }

    public enum Result: String, Codable, Sendable {
        /// Paid 3 to 2.
        case blackjack
        case win
        case push
        case lose
        case bust
    }

    /// Something that happened, for the UI to animate in order.
    public enum Event: Sendable, Equatable {
        case dealt(Card, to: Seat, faceUp: Bool)
        case split(handID: Int, newHandID: Int)
        case doubled(handID: Int)
        case revealedHoleCard(Card)
        /// `payout` is the chips returned, including the original bet.
        case settled(handID: Int, result: Result, payout: Int)
    }

    public enum Failure: Error, Equatable {
        case wrongPhase
        case betOutOfRange
        case notEnoughChips
        case notAllowed
        /// The run is over. Start a new `BlackjackGame`.
        case runOver
    }

    public struct Hand: Codable, Sendable, Identifiable, Equatable {
        public let id: Int
        public internal(set) var cards: [Card]
        public internal(set) var bet: Int
        public internal(set) var isDoubled = false
        /// Came from a split. A split hand's 21 is never a blackjack.
        public internal(set) var isSplit = false
        public internal(set) var isFinished = false
        public internal(set) var result: Result?
        public internal(set) var payout = 0

        public var total: BlackjackTotal { BlackjackTotal(cards) }
        public var isBlackjack: Bool { !isSplit && cards.count == 2 && total.value == 21 }
        var isSplitAces: Bool { isSplit && cards.first?.rank == .ace }
    }

    // MARK: State

    /// Identifies this run, so stats never record the same round or run twice.
    public let id: UUID
    public let rules: Rules
    public private(set) var shoe: Shoe
    /// Your chips, not counting any bet on the table.
    public private(set) var chips: Int
    public private(set) var phase: Phase = .betting
    public private(set) var dealerCards: [Card] = []
    public private(set) var isHoleCardRevealed = false
    public private(set) var hands: [Hand] = []
    /// The hand the player is acting on. Nil outside the player's turn.
    public private(set) var activeHandIndex: Int?
    /// The last opening bet, for an "Again" button.
    public private(set) var lastBet: Int?
    /// Counts rounds dealt in this run, starting at 1.
    public private(set) var roundNumber = 0
    private var nextHandID = 1

    public init(rules: Rules = .standard, seed: UInt64 = .random(in: .min ... .max)) {
        self.init(rules: rules,
                  shoe: Shoe(decks: rules.decks, seed: seed, reshuffleAt: rules.cutCard))
    }

    init(rules: Rules, shoe: Shoe) {
        self.id = UUID()
        self.rules = rules
        self.shoe = shoe
        self.chips = rules.startingChips
    }

    // MARK: Reading

    public var activeHand: Hand? { activeHandIndex.map { hands[$0] } }

    /// What the player can see of the dealer's total: only the up card
    /// until the hole card is revealed.
    public var visibleDealerTotal: BlackjackTotal {
        BlackjackTotal(isHoleCardRevealed ? dealerCards : Array(dealerCards.prefix(1)))
    }

    /// Chips on the table this round.
    public var totalBet: Int { hands.reduce(0) { $0 + $1.bet } }

    /// Chips you have, counting bets still on the table.
    public var chipsIncludingBets: Int { chips + (phase == .playerTurn ? totalBet : 0) }

    /// Up or down against the starting chips. Bets on the table count as
    /// yours until the round settles.
    public var net: Int { chipsIncludingBets - rules.startingChips }

    /// Hands dealt so far in this run.
    public var handsPlayed: Int { roundNumber }

    /// Set once the run is over: after the last round has settled.
    public var ending: Ending? {
        guard phase != .playerTurn else { return nil }
        if chips < rules.minimumBet { return .outOfChips }
        if shoe.needsShuffle { return .shoeFinished }
        return nil
    }

    /// How much of the shoe is left before the cut card, from 1 (fresh)
    /// to 0 (the run ends after this round).
    public var shoeRemaining: Double {
        let playable = shoe.capacity - rules.cutCard
        return max(0, min(1, Double(shoe.count - rules.cutCard) / Double(playable)))
    }

    public func canAfford(_ bet: Int) -> Bool { bet <= chips }

    public var availableActions: [Action] {
        guard phase == .playerTurn else { return [] }
        var actions: [Action] = [.hit, .stand]
        if canDouble { actions.append(.double) }
        if canSplit { actions.append(.split) }
        return actions
    }

    public var canDouble: Bool {
        guard phase == .playerTurn, let hand = activeHand, hand.cards.count == 2 else { return false }
        if hand.isSplit && !rules.doubleAfterSplit { return false }
        return canAfford(hand.bet)
    }

    public var canSplit: Bool {
        guard phase == .playerTurn, let hand = activeHand, hand.cards.count == 2,
              hand.cards[0].rank == hand.cards[1].rank,
              hands.count < rules.maxHands,
              !hand.isSplitAces  // Aces can't be split again.
        else { return false }
        return canAfford(hand.bet)
    }

    // MARK: Actions

    /// Takes the bet and deals a new round. If either side has a natural
    /// blackjack, the round settles at once.
    @discardableResult
    public mutating func deal(bet: Int) throws(Failure) -> [Event] {
        guard phase != .playerTurn else { throw .wrongPhase }
        guard ending == nil else { throw .runOver }
        guard (rules.minimumBet...rules.maximumBet).contains(bet), bet % rules.betStep == 0 else {
            throw .betOutOfRange
        }
        guard canAfford(bet) else { throw .notEnoughChips }

        var events: [Event] = []
        chips -= bet
        lastBet = bet
        roundNumber += 1
        dealerCards = []
        isHoleCardRevealed = false
        hands = [Hand(id: makeHandID(), cards: [], bet: bet)]
        phase = .playerTurn

        events.append(dealToHand(0))
        events.append(dealToDealer(faceUp: true))
        events.append(dealToHand(0))
        events.append(dealToDealer(faceUp: false))

        // The dealer checks the hole card for blackjack (no insurance is
        // offered). Either natural ends the round straight away.
        if dealerHasBlackjack || hands[0].isBlackjack {
            hands[0].isFinished = true
            events += finishRound()
        } else {
            activeHandIndex = 0
        }
        return events
    }

    @discardableResult
    public mutating func hit() throws(Failure) -> [Event] {
        let index = try activeIndex()
        var events = [dealToHand(index)]
        let total = hands[index].total
        // 21 stands automatically: there's no decision left to make.
        if total.isBust || total.value == 21 {
            hands[index].isFinished = true
            events += advance()
        }
        return events
    }

    @discardableResult
    public mutating func stand() throws(Failure) -> [Event] {
        let index = try activeIndex()
        hands[index].isFinished = true
        return advance()
    }

    /// Doubles the bet, takes exactly one more card, and stands.
    @discardableResult
    public mutating func double() throws(Failure) -> [Event] {
        let index = try activeIndex()
        guard canDouble else { throw .notAllowed }
        chips -= hands[index].bet
        hands[index].bet *= 2
        hands[index].isDoubled = true
        var events: [Event] = [.doubled(handID: hands[index].id), dealToHand(index)]
        hands[index].isFinished = true
        events += advance()
        return events
    }

    /// Splits a pair into two hands with equal bets. The current hand gets
    /// its second card now and the new hand when play reaches it. Split
    /// aces get one card each and stand.
    @discardableResult
    public mutating func split() throws(Failure) -> [Event] {
        let index = try activeIndex()
        guard canSplit else { throw .notAllowed }

        let bet = hands[index].bet
        chips -= bet
        let moved = hands[index].cards.removeLast()
        hands[index].isSplit = true
        let newHand = Hand(id: makeHandID(), cards: [moved], bet: bet, isSplit: true)
        hands.insert(newHand, at: index + 1)

        var events: [Event] = [.split(handID: hands[index].id, newHandID: newHand.id)]

        if moved.rank == .ace {
            events.append(dealToHand(index))
            events.append(dealToHand(index + 1))
            hands[index].isFinished = true
            hands[index + 1].isFinished = true
            events += advance()
        } else {
            events.append(dealToHand(index))
            if hands[index].total.value == 21 {
                hands[index].isFinished = true
                events += advance()
            }
        }
        return events
    }

    // MARK: Round flow

    private func activeIndex() throws(Failure) -> Int {
        guard phase == .playerTurn, let activeHandIndex else { throw .wrongPhase }
        return activeHandIndex
    }

    /// Moves to the next unfinished hand, or to the dealer when none are left.
    private mutating func advance() -> [Event] {
        guard let next = hands.indices.first(where: { !hands[$0].isFinished }) else {
            return finishRound()
        }
        activeHandIndex = next
        var events: [Event] = []
        // A hand created by a split gets its second card when play reaches it.
        if hands[next].cards.count == 1 {
            events.append(dealToHand(next))
            if hands[next].total.value == 21 {
                hands[next].isFinished = true
                events += advance()
            }
        }
        return events
    }

    private var dealerHasBlackjack: Bool {
        dealerCards.count == 2 && BlackjackTotal(dealerCards).value == 21
    }

    /// Reveals the hole card, lets the dealer draw if any hand still needs
    /// beating, and pays out every hand.
    private mutating func finishRound() -> [Event] {
        activeHandIndex = nil
        isHoleCardRevealed = true
        var events: [Event] = [.revealedHoleCard(dealerCards[1])]

        let dealerNatural = dealerHasBlackjack
        let anyHandLive = hands.contains { !$0.total.isBust && !$0.isBlackjack }
        if !dealerNatural && anyHandLive {
            while true {
                let total = BlackjackTotal(dealerCards)
                let mustHit = total.value < 17
                    || (total.value == 17 && total.isSoft && rules.dealerHitsSoft17)
                guard mustHit else { break }
                events.append(dealToDealer(faceUp: true))
            }
        }

        let dealer = BlackjackTotal(dealerCards)
        for index in hands.indices {
            let hand = hands[index]
            let result: Result
            let payout: Int
            if hand.total.isBust {
                (result, payout) = (.bust, 0)
            } else if hand.isBlackjack {
                (result, payout) = dealerNatural ? (.push, hand.bet) : (.blackjack, hand.bet + hand.bet * 3 / 2)
            } else if dealerNatural {
                (result, payout) = (.lose, 0)
            } else if dealer.isBust || hand.total.value > dealer.value {
                (result, payout) = (.win, hand.bet * 2)
            } else if hand.total.value == dealer.value {
                (result, payout) = (.push, hand.bet)
            } else {
                (result, payout) = (.lose, 0)
            }
            hands[index].result = result
            hands[index].payout = payout
            hands[index].isFinished = true
            chips += payout
            events.append(.settled(handID: hand.id, result: result, payout: payout))
        }

        phase = .settled
        return events
    }

    // MARK: Dealing

    private mutating func dealToHand(_ index: Int) -> Event {
        let card = shoe.draw()
        hands[index].cards.append(card)
        return .dealt(card, to: .player(handID: hands[index].id), faceUp: true)
    }

    private mutating func dealToDealer(faceUp: Bool) -> Event {
        let card = shoe.draw()
        dealerCards.append(card)
        return .dealt(card, to: .dealer, faceUp: faceUp)
    }

    private mutating func makeHandID() -> Int {
        defer { nextHandID += 1 }
        return nextHandID
    }
}
