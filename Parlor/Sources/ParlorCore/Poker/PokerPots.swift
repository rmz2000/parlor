/// A main pot or side pot, and the seats that can win it.
public struct PokerPot: Codable, Sendable, Equatable {
    public internal(set) var amount: Int
    /// Seats still in the hand that put in enough to win this pot.
    public let eligibleSeats: [Int]
}

enum PokerPots {

    /// Splits what each seat put in this hand into a main pot and side pots.
    ///
    /// Each pot is capped at the smallest contribution among the players
    /// still in it, so an all-in player can only win what they could match.
    /// Chips from folded players stay in the pots they reached. A pot with
    /// one eligible seat is an uncalled bet, which goes back to that seat.
    static func make(contributions: [Int: Int], folded: Set<Int>) -> [PokerPot] {
        var remaining = contributions.filter { $0.value > 0 }
        var pots: [PokerPot] = []

        while true {
            let live = remaining.filter { !folded.contains($0.key) && $0.value > 0 }
            guard let level = live.values.min() else { break }

            var amount = 0
            for (seat, chips) in remaining {
                let taken = min(chips, level)
                amount += taken
                remaining[seat] = chips - taken
            }
            let eligible = live.keys.sorted()
            if let last = pots.last, last.eligibleSeats == eligible {
                pots[pots.count - 1].amount += amount
            } else {
                pots.append(PokerPot(amount: amount, eligibleSeats: eligible))
            }
        }

        // Folded chips above every live player's total join the last pot.
        let leftover = remaining.values.reduce(0, +)
        if leftover > 0, !pots.isEmpty {
            pots[pots.count - 1].amount += leftover
        }
        return pots
    }
}
