/// How a computer opponent plays. Each is a mix of three tendencies.
public enum PokerStyle: String, Codable, Sendable, CaseIterable {
    /// Tight and passive: plays few hands, rarely raises.
    case rock
    /// Tight and aggressive: plays good hands hard.
    case shark
    /// Loose and aggressive: plays many hands, raises and bluffs often.
    case maniac
    /// Loose and passive: calls too much, rarely raises.
    case caller

    /// 0–1. Higher continues with weaker hands.
    var looseness: Double {
        switch self {
        case .rock: 0.1
        case .shark: 0.35
        case .maniac: 0.8
        case .caller: 0.85
        }
    }

    /// 0–1. Higher raises more often and with weaker hands.
    var aggression: Double {
        switch self {
        case .rock: 0.2
        case .shark: 0.75
        case .maniac: 0.95
        case .caller: 0.1
        }
    }

    /// 0–1. Chance-weighting for betting or continuing without a hand.
    var bluffing: Double {
        switch self {
        case .rock: 0.02
        case .shark: 0.12
        case .maniac: 0.3
        case .caller: 0.05
        }
    }
}

/// A named opponent. Names are short and plain to suit the design.
public struct PokerPersona: Codable, Sendable, Equatable {
    public let name: String
    public let style: PokerStyle

    public static let roster: [PokerPersona] = [
        PokerPersona(name: "Ada", style: .shark),
        PokerPersona(name: "Bo", style: .caller),
        PokerPersona(name: "Cy", style: .maniac),
        PokerPersona(name: "Di", style: .rock),
        PokerPersona(name: "Eli", style: .shark),
        PokerPersona(name: "Fay", style: .caller),
        PokerPersona(name: "Gus", style: .rock),
        PokerPersona(name: "Ivy", style: .maniac),
        PokerPersona(name: "Jo", style: .shark),
        PokerPersona(name: "Kit", style: .caller),
    ]
}

extension PokerTable {

    /// Samples per equity estimate. Enough to steady decisions, small
    /// enough to stay instant on a phone.
    static let equitySamples = 200

    /// Picks a legal action for a computer opponent.
    ///
    /// Opponents only use what a real player could see: their own cards,
    /// the board, the pot and the bets. They estimate their chance of
    /// winning by dealing out random hands for the others, then weigh it
    /// against the price of calling, adjusted by their style.
    mutating func decideOpponentAction(seat index: Int) -> Action {
        if !testingOpponentActions.isEmpty {
            return testingOpponentActions.removeFirst()
        }
        let seat = seats[index]
        let style = seat.style ?? .shark
        let options = options(for: index)
        let opponents = seats.filter(\.isInHand).count - 1

        var generator = self.generator
        defer { self.generator = generator }

        let equity = Self.estimateEquity(hole: seat.holeCards, board: board,
                                         opponents: opponents, samples: Self.equitySamples,
                                         generator: &generator)
        // 1.0 means an average hand for this many players.
        let strength = equity * Double(opponents + 1)
        let roll = generator.nextUnitDouble()

        if options.canCheck {
            let wantsToBet = strength > 1.5 - 0.4 * style.aggression || roll < style.bluffing * 0.6
            if options.canRaise && wantsToBet {
                return .raise(to: raiseTarget(for: index, options: options, style: style))
            }
            return .check
        }

        let potOdds = Double(options.callAmount) / Double(pot + options.callAmount)
        let willingness = equity * (1 + style.looseness * 0.6)
        if willingness < potOdds && roll >= style.bluffing * 0.4 {
            return .fold
        }
        let wantsToRaise = strength > 2.0 - 0.6 * style.aggression
            && roll < 0.3 + 0.6 * style.aggression
        if options.canRaise && wantsToRaise {
            return .raise(to: raiseTarget(for: index, options: options, style: style))
        }
        return .call
    }

    /// A bet or raise size: about three big blinds to open, half to most of
    /// the pot after the flop. Big enough relative to the stack, it's all in.
    private func raiseTarget(for index: Int, options: Options, style: PokerStyle) -> Int {
        let unit = blinds.small
        var target: Int
        if street == .preflop {
            let callers = seats.filter { $0.isInHand && $0.streetBet == currentBet }.count
            target = currentBet <= blinds.big
                ? blinds.big * 3 + max(0, callers - 1) * blinds.big
                : currentBet * 3
        } else {
            let fraction = 0.5 + 0.3 * style.aggression
            target = currentBet == 0
                ? Int(Double(pot) * fraction)
                : currentBet * 2 + Int(Double(pot) * 0.5)
        }
        target = (target + unit - 1) / unit * unit
        target = min(max(target, options.minimumRaiseTo), options.maximumRaiseTo)
        if Double(target) >= Double(options.maximumRaiseTo) * 0.8 {
            target = options.maximumRaiseTo
        }
        return target
    }

    /// The chance these hole cards win at showdown against `opponents`
    /// random hands, with ties counted as shares.
    static func estimateEquity(
        hole: [Card],
        board: [Card],
        opponents: Int,
        samples: Int,
        generator: inout SeededGenerator
    ) -> Double {
        guard opponents > 0 else { return 1 }
        let known = Set((hole + board).map(\.face))
        var deck = Card.standardDeck().filter { !known.contains($0.face) }
        let needed = opponents * 2 + (5 - board.count)
        var wins = 0.0

        // Pack the known cards once; each sample copies and adds to them.
        var knownBoard = HandAccumulator()
        for card in board { knownBoard.add(card) }
        var knownMine = knownBoard
        for card in hole { knownMine.add(card) }

        for _ in 0..<samples {
            // Partial shuffle: only the cards this sample needs.
            for i in 0..<needed {
                deck.swapAt(i, i + generator.nextInt(upperBound: deck.count - i))
            }
            var fullBoard = knownBoard
            var mineHand = knownMine
            for i in (opponents * 2)..<needed {
                fullBoard.add(deck[i])
                mineHand.add(deck[i])
            }
            let mine = mineHand.value

            var bestOther = PokerHandValue(score: 0)
            var ties = 0
            for o in 0..<opponents {
                var theirHand = fullBoard
                theirHand.add(deck[o * 2])
                theirHand.add(deck[o * 2 + 1])
                let theirs = theirHand.value
                if theirs > bestOther {
                    bestOther = theirs
                    ties = theirs == mine ? 1 : 0
                } else if theirs == bestOther && theirs == mine {
                    ties += 1
                }
            }
            if mine > bestOther {
                wins += 1
            } else if mine == bestOther {
                wins += 1 / Double(ties + 1)
            }
        }
        return wins / Double(samples)
    }
}

extension SeededGenerator {
    /// A uniform value in 0..<1.
    mutating func nextUnitDouble() -> Double {
        Double(next() >> 11) / Double(UInt64(1) << 53)
    }
}
