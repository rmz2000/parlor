import ParlorCore

/// What the Poker screen shows, rebuilt one event at a time.
///
/// The rules package plays opponents' turns instantly and returns the
/// events. The screen starts from the table as it was before the action and
/// applies the events in order with pauses between them, so you watch each
/// opponent act, the board come down, and the pot move.
struct PokerDisplay: Equatable {
    /// What one seat took from this hand's pots.
    struct Win: Equatable {
        var amount: Int
        /// The hand it won with, like "Two pair". Nil when everyone else folded.
        var handName: String?
    }

    var names: [String]
    var stacks: [Int]
    var blinds: PokerTable.Blinds
    /// Seats that are out, with the place each finished.
    var out: [Int: Int]
    /// Chips each seat has put in this hand, so the leader counts them.
    var contributed: [Int]
    /// Pots won this hand, per seat, for the lines under the board.
    var wins: [Int: Win] = [:]
    /// Your result for the hand just finished.
    var playerNet: Int?
    var streetBets: [Int]
    var pot: Int
    var board: [Card] = []
    var button: Int
    var folded: Set<Int> = []
    var allIn: Set<Int> = []
    /// Each seat's latest action, as a word: "Call 20", "Fold", "All in".
    var labels: [Int: String] = [:]
    /// Cards shown at a showdown.
    var revealed: [Int: [Card]] = [:]
    var handNames: [Int: String] = [:]
    var winners: Set<Int> = []
    /// The cards that made the winning hands, which light up.
    var winningCards: Set<Int> = []
    var holeCardsDealt: Bool
    private var blindsPosted = 0

    init(_ table: PokerTable) {
        names = table.seats.map(\.name)
        stacks = table.seats.map(\.stack)
        blinds = table.blinds
        out = Dictionary(uniqueKeysWithValues: table.seats.compactMap { seat in
            seat.stack == 0 && seat.place != nil ? (seat.id, seat.place!) : nil
        })
        contributed = table.phase == .playerTurn ? table.seats.map(\.handTotal) : table.seats.map { _ in 0 }
        streetBets = table.seats.map(\.streetBet)
        pot = table.phase == .playerTurn ? table.pot : 0
        board = table.phase == .playerTurn ? table.board : []
        button = table.button
        holeCardsDealt = table.phase == .playerTurn
        if table.phase == .playerTurn {
            for seat in table.seats where seat.hasFolded {
                folded.insert(seat.id)
                labels[seat.id] = "Fold"
            }
            for seat in table.seats where seat.isAllIn {
                allIn.insert(seat.id)
                labels[seat.id] = "All in"
            }
        }
    }

    /// The highest bet on the current street.
    var currentBet: Int { streetBets.max() ?? 0 }

    /// Players not yet out.
    var playersLeft: Int { stacks.count - out.count }

    /// The seat with the most chips, counting what it has bet this hand.
    /// Nil when two or more share the lead.
    var leader: Int? {
        let totals = zip(stacks, contributed).map { $0 + $1 }
        guard let top = totals.max(), top > 0, totals.filter({ $0 == top }).count == 1 else { return nil }
        return totals.firstIndex(of: top)
    }

    /// "Bo · Two pair · 160", biggest first: who took what this hand.
    var winLines: [(seat: Int, text: String)] {
        wins.sorted { $0.value.amount > $1.value.amount }.map { seat, win in
            let name = seat == 0 ? "You" : names[seat]
            let parts = [name, win.handName, ParlorFormat.chips(win.amount)].compactMap { $0 }
            return (seat, parts.joined(separator: " · "))
        }
    }

    mutating func apply(_ event: PokerTable.Event) {
        switch event {
        case .blindsRaised(_, let newBlinds):
            blinds = newBlinds

        case .handStarted(_, let newButton):
            button = newButton
            board = []
            pot = 0
            streetBets = Array(repeating: 0, count: stacks.count)
            folded = []
            allIn = []
            labels = [:]
            revealed = [:]
            handNames = [:]
            winners = []
            winningCards = []
            holeCardsDealt = false
            blindsPosted = 0
            wins = [:]
            playerNet = nil
            contributed = Array(repeating: 0, count: stacks.count)

        case .postedBlind(let seat, let amount):
            move(amount, from: seat)
            streetBets[seat] += amount
            labels[seat] = blindsPosted == 0 ? "Small blind" : "Big blind"
            blindsPosted += 1
            if stacks[seat] == 0 { allIn.insert(seat) }

        case .dealtHoleCards:
            holeCardsDealt = true

        case .acted(let seat, let action, let streetTotal):
            let wasFacing = currentBet
            move(streetTotal - streetBets[seat], from: seat)
            streetBets[seat] = streetTotal
            switch action {
            case .fold:
                folded.insert(seat)
                labels[seat] = "Fold"
            case .check:
                labels[seat] = "Check"
            case .call:
                labels[seat] = "Call \(streetTotal)"
            case .raise(let to):
                labels[seat] = wasFacing == 0 ? "Bet \(to)" : "Raise \(to)"
            case .allIn:
                allIn.insert(seat)
                labels[seat] = "All in"
            }

        case .dealtBoard(_, let cards):
            board += cards
            streetBets = Array(repeating: 0, count: stacks.count)
            // Only lasting states stay up between streets.
            labels = labels.filter { folded.contains($0.key) || allIn.contains($0.key) }

        case .showedDown(let seat, let cards, let hand):
            revealed[seat] = cards
            handNames[seat] = hand.name

        case .wonPot(let seat, let amount, let hand, let bestFive):
            stacks[seat] += amount
            pot = max(0, pot - amount)
            winners.insert(seat)
            winningCards.formUnion(bestFive.map(\.id))
            var win = wins[seat] ?? Win(amount: 0, handName: hand?.name)
            win.amount += amount
            wins[seat] = win

        case .returned(let seat, let amount):
            stacks[seat] += amount
            pot = max(0, pot - amount)

        case .handEnded:
            contributed = Array(repeating: 0, count: stacks.count)

        case .eliminated(let seat, let place):
            out[seat] = place
            labels[seat] = nil

        case .tournamentEnded:
            break
        }
    }

    private mutating func move(_ amount: Int, from seat: Int) {
        stacks[seat] -= amount
        contributed[seat] += amount
        pot += amount
    }
}
