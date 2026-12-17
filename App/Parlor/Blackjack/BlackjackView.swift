import ParlorCore
import SwiftUI

/// Blackjack: no felt and no table edge. The dealer above, you below, one
/// caption each, and the actions along the bottom edge.
///
/// A run is one shoe from 1,000 chips. A line under the title keeps count:
/// the hand, roughly how many are left, and how far up or down you are,
/// over a hairline that shortens as the shoe runs down. When the shoe is
/// done, or the chips are, the table gives way to the result.
///
/// The rules package changes the game instantly and returns the steps it
/// took. This screen plays those steps back one at a time, so cards are
/// dealt, the hole card turns over and chips move in order.
struct BlackjackView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var typeSize
    let names: Namespace.ID
    let onBack: () -> Void

    @AppStorage("blackjackBet") private var bet = 10

    /// Cards that have been dealt on screen so far.
    @State private var shown: Set<Int> = []
    @State private var holeFaceUp = false
    @State private var resultsShown = false
    /// True while steps are playing back; actions wait.
    @State private var busy = false
    /// Plays a round's steps back, so leaving can stop it.
    @State private var playback: Task<Void, Never>?
    /// The chip count shown while a round plays out, before payouts land.
    @State private var chipsOverride: Int?
    @State private var flash = false
    /// The phase the controls show. Follows the game only once a round's
    /// steps have finished playing, so buttons never change mid-deal.
    @State private var controlsPhase: BlackjackGame.Phase = .betting
    /// The run is over and its result is on screen.
    @State private var showingSummary = false
    /// Set when this run made a new best shoe.
    @State private var isNewBest = false
    /// How wide the table is, so hands know how much room they have.
    @State private var tableWidth: CGFloat = 354

    private static let betOptions = [10, 50, 100, 250, 500]
    /// Cards a round uses on average, for "about 9 more".
    private static let cardsPerHand = 5.4

    private var game: BlackjackGame { model.file.blackjack ?? BlackjackGame(seed: 0) }
    private var chips: Int { chipsOverride ?? game.chips }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header
                .padding(.top, Space.unit)
            if showingSummary {
                summary
                    .transition(.handOff)
            } else {
                table
                    .transition(.handOff)
            }
        }
        .padding(.horizontal, Space.margin)
        .padding(.bottom, Space.unit)
        .inversionFlash(flash)
        .onAppear(perform: prepare)
    }

    // MARK: Zones

    private var header: some View {
        HStack(alignment: .firstTextBaseline) {
            Text("Blackjack")
                .font(Typeface.title())
                .matchedGeometryEffect(id: GameKind.blackjack.id, in: names, isSource: false)
            Spacer()
            if !showingSummary {
                Text(ParlorFormat.chips(chips))
                    .font(Typeface.score())
                    .contentTransition(.numericText(value: Double(chips)))
                    .animation(Motion.number, value: chips)
                    .accessibilityLabel("\(chips) chips")
                    .transition(.opacity)
            }
        }
        .foregroundStyle(Ink.primary)
    }

    private var table: some View {
        VStack(alignment: .leading, spacing: 0) {
            if typeSize.isAccessibilitySize {
                // Large text doesn't fit on one screen: the cards scroll,
                // and the controls stay where they are.
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) { cardArea }
                }
                .scrollBounceBehavior(.basedOnSize)
            } else {
                cardArea
            }
            controls
                .padding(.top, Space.unit * 2)
        }
    }

    @ViewBuilder private var cardArea: some View {
            runLine
                // Measured here, and in whole points. The player's row is framed
                // to this width, so measuring the whole table would measure our
                // own answer: it comes back a rounding error wider each time, and
                // layout never settles.
                .onGeometryChange(for: CGFloat.self) { $0.size.width.rounded(.down) } action: { tableWidth = $0 }
                .padding(.top, Space.unit * 2)
            Spacer(minLength: Space.unit * 2)
            dealer
            Spacer(minLength: Space.section)
            player
            Spacer(minLength: Space.unit * 2)
            status
    }

    /// "Hand 7 · about 9 more" and how far up or down the run is, over a
    /// hairline that shortens as the shoe runs down.
    private var runLine: some View {
        // Bets on the table still count as yours, and winnings only count
        // once they land, so the number moves when the round's result shows.
        let net = (chipsOverride.map { $0 + game.totalBet } ?? game.chipsIncludingBets)
            - game.rules.startingChips
        return VStack(alignment: .leading, spacing: Space.unit) {
            HStack(alignment: .firstTextBaseline) {
                Text(handsText)
                    .contentTransition(.numericText())
                Spacer()
                if game.handsPlayed > 0 {
                    Text(ParlorFormat.signedChips(net))
                        .foregroundStyle(net > 0 ? Ink.primary : Ink.secondary)
                        .contentTransition(.numericText(value: Double(net)))
                        .accessibilityLabel(net == 0 ? "Even" : "\(net > 0 ? "Up" : "Down") \(abs(net)) chips")
                }
            }
            .font(Typeface.number(13))
            .foregroundStyle(Ink.secondary)
            .animation(Motion.number, value: net)
            ShoeMeter(remaining: game.shoeRemaining)
                .animation(Motion.interface, value: game.shoeRemaining)
                .accessibilityHidden(true)
        }
    }

    private var handsText: String {
        let left = Double(max(0, game.shoe.count - game.rules.cutCard)) / Self.cardsPerHand
        let about = max(1, Int(left.rounded()))
        if game.handsPlayed == 0 { return "New shoe · about \(about) hands" }
        if game.ending != nil && !busy { return "Hand \(game.handsPlayed) · Shoe done" }
        let more = about <= 2 ? "Final hands" : "about \(about) more"
        return "Hand \(game.handsPlayed) · \(more)"
    }

    private var dealer: some View {
        let cards = game.dealerCards.filter { shown.contains($0.id) }
        let hole = game.dealerCards.count > 1 && !holeFaceUp ? game.dealerCards[1].id : nil
        let counted = cards.filter { $0.id != hole }
        let total = BlackjackTotal(counted)
        let caption = counted.isEmpty ? "Dealer"
            : resultsShown && total.isBust ? "Dealer · \(total.value) · Bust"
            : "Dealer · \(totalText(counted))"
        return VStack(alignment: .leading, spacing: Space.unit + 2) {
            Text(caption)
                .font(Typeface.caption())
                .foregroundStyle(Ink.secondary)
                .contentTransition(.numericText())
            HandOfCards(cards: cards, faceDownID: hole, metrics: .regular, available: tableWidth)
        }
    }

    private var player: some View {
        let metrics: CardMetrics = game.hands.count > 2 ? .compact : .regular
        let spacing = game.hands.count > 2 ? Space.unit * 2 : Space.margin
        let count = CGFloat(max(game.hands.count, 1))
        let share = (tableWidth - spacing * (count - 1)) / count
        // Split hands with a lot of cards can need more than the table has,
        // even closed up. Then the whole row shrinks to fit.
        let needed = game.hands.reduce(spacing * (count - 1)) { width, hand in
            width + metrics.handWidth(for: hand.cards.count, in: share)
        }
        let fit = min(1, tableWidth / max(needed, 1))
        return HStack(alignment: .top, spacing: spacing) {
            if game.hands.isEmpty {
                VStack(alignment: .leading, spacing: Space.unit + 2) {
                    HandOfCards(cards: [], metrics: metrics)
                    Text("You").font(Typeface.caption()).foregroundStyle(Ink.secondary)
                    Text(" ").font(Typeface.caption())
                }
            }
            ForEach(Array(game.hands.enumerated()), id: \.element.id) { index, hand in
                handView(hand, index: index, metrics: metrics, available: share)
            }
        }
        .fixedSize(horizontal: true, vertical: false)
        .scaleEffect(fit, anchor: .topLeading)
        .frame(width: tableWidth, alignment: .leading)
    }

    private func handView(_ hand: BlackjackGame.Hand, index: Int, metrics: CardMetrics,
                          available: CGFloat) -> some View {
        let cards = hand.cards.filter { shown.contains($0.id) }
        let isActive = game.phase == .playerTurn && game.activeHandIndex == index && game.hands.count > 1
        let label = game.hands.count > 1 ? "" : "You · "
        let total = cards.isEmpty ? "" : totalText(cards)
        return VStack(alignment: .leading, spacing: Space.unit + 2) {
            HandOfCards(cards: cards, metrics: metrics, available: available)
            Text(label + total + (hand.isDoubled ? " · ×2" : ""))
                .font(Typeface.caption())
                .foregroundStyle(isActive || game.hands.count == 1 ? Ink.primary : Ink.secondary)
                .contentTransition(.numericText())
            // Always takes its line, so nothing moves when results appear.
            let result = resultsShown ? hand.result : nil
            Text(result.map(resultText) ?? " ")
                .font(Typeface.caption())
                .foregroundStyle(result == .bust ? Ink.signal : Ink.primary)
                .animation(Motion.interface, value: resultsShown)
        }
    }

    /// The bet while a round is on, then what the round won or lost.
    private var status: some View {
        Group {
            if resultsShown && !game.hands.isEmpty {
                let net = game.hands.reduce(0) { $0 + $1.payout } - game.totalBet
                Text("\(ParlorFormat.signedChips(net)) this hand")
            } else if controlsPhase == .playerTurn, game.totalBet > 0 {
                Text("Bet \(ParlorFormat.chips(game.totalBet))")
                    .contentTransition(.numericText(value: Double(game.totalBet)))
            } else {
                Text(" ")
            }
        }
        .font(Typeface.number(13))
        .foregroundStyle(Ink.secondary)
        .animation(Motion.number, value: game.totalBet)
    }

    @ViewBuilder private var controls: some View {
        VStack(alignment: .leading, spacing: Space.unit * 2) {
            Group {
                if controlsPhase == .playerTurn {
                    actionRow.tapReach(.up)
                } else {
                    betRow.tapReach(.up)
                }
            }
            .opacity(busy ? 0.4 : 1)
            .allowsHitTesting(!busy)
            // Back is outside the dimmed part: it works while cards move.
            HStack {
                Button("Back", action: leave)
                    .buttonStyle(WordButtonStyle(color: Ink.secondary))
                Spacer()
                if controlsPhase != .playerTurn && !busy && game.ending == nil && game.canAfford(bet) {
                    Button("Deal", action: deal)
                        .buttonStyle(WordButtonStyle(font: Typeface.title()))
                }
            }
            .tapReach(.down)
        }
        .animation(Motion.interface, value: busy)
    }

    /// Hit on the left and Stand on the right, under the thumbs; Double and
    /// Split between them only when allowed.
    private var actionRow: some View {
        let actions = game.availableActions
        let hit = Button("Hit") { run { try $0.hit() } }
            .buttonStyle(WordButtonStyle(font: Typeface.title()))
        let stand = Button("Stand") { run { try $0.stand() } }
            .buttonStyle(WordButtonStyle(font: Typeface.title()))
        let double = Button("Double") { run { try $0.double() } }
            .buttonStyle(WordButtonStyle(color: Ink.secondary))
        let split = Button("Split") { run { try $0.split() } }
            .buttonStyle(WordButtonStyle(color: Ink.secondary))
        return ViewThatFits(in: .horizontal) {
            HStack {
                hit
                Spacer()
                if actions.contains(.double) { double }
                if actions.contains(.split) { split.padding(.leading, Space.unit * 2) }
                Spacer()
                stand
            }
            VStack(alignment: .leading, spacing: Space.unit * 2) {
                HStack {
                    hit
                    Spacer()
                    stand
                }
                if actions.contains(.double) { double }
                if actions.contains(.split) { split }
            }
        }
    }

    /// The amounts on one line, or on two or three when large text needs
    /// it. A number is never broken across lines.
    private var betRow: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: Space.unit * 3) {
                betLabel
                ForEach(Self.betOptions, id: \.self) { betButton($0) }
                Spacer(minLength: 0)
            }
            betRows(perRow: 3)
            betRows(perRow: 2)
        }
    }

    private func betRows(perRow: Int) -> some View {
        let options = Self.betOptions
        return VStack(alignment: .leading, spacing: Space.unit * 2) {
            betLabel
            Grid(alignment: .leading, horizontalSpacing: Space.unit * 3, verticalSpacing: Space.unit * 2) {
                ForEach(Array(stride(from: 0, to: options.count, by: perRow)), id: \.self) { start in
                    GridRow {
                        ForEach(options[start..<min(start + perRow, options.count)], id: \.self) { betButton($0) }
                    }
                }
            }
        }
    }

    private var betLabel: some View {
        Text("Bet").font(Typeface.caption()).foregroundStyle(Ink.tertiary)
    }

    private func betButton(_ amount: Int) -> some View {
        let affordable = game.canAfford(amount)
        return Button(ParlorFormat.chips(amount)) {
            Haptics.shared.tick()
            Sounds.shared.play(.chips)
            bet = amount
        }
        .buttonStyle(WordButtonStyle(
            color: !affordable ? Ink.tertiary : amount == bet ? Ink.primary : Ink.secondary,
            font: Typeface.number(17, medium: amount == bet)))
        .disabled(!affordable)
    }

    // MARK: The result

    private var summary: some View {
        let run = game
        let stats = model.file.stats.blackjack
        var rows: [RunSummary.Row] = [
            .init(label: "Hands", value: "\(run.handsPlayed)"),
        ]
        if stats.shoes <= 1 {
            rows.append(.init(label: "Best shoe", value: "First shoe"))
        } else if isNewBest {
            rows.append(.init(label: "Best shoe", value: "New best", isEmphasized: true))
        } else if let best = stats.bestShoe {
            rows.append(.init(label: "Best shoe", value: ParlorFormat.chips(best)))
        }
        if let average = stats.averageShoe, stats.shoes > 1 {
            rows.append(.init(label: "Average of \(stats.shoes)", value: ParlorFormat.chips(average)))
        }
        return ResultScreen(
            summary: RunSummary(
                caption: run.ending == .outOfChips ? "Out of chips" : "Shoe finished",
                headline: ParlorFormat.chips(run.chips),
                subline: run.net == 0
                    ? "Even on \(ParlorFormat.chips(run.rules.startingChips))"
                    : "\(ParlorFormat.signedChips(run.net)) on \(ParlorFormat.chips(run.rules.startingChips))",
                sublineIsBright: run.net > 0,
                rows: rows
            ),
            onBack: onBack
        ) {
            AgainButton(action: newRun)
        }
    }

    // MARK: Playing

    private func prepare() {
        if model.file.blackjack == nil {
            model.file.blackjack = BlackjackGame()
        }
        // Coming back to a round in progress: everything already dealt is on the table.
        shown = Set(game.dealerCards.map(\.id) + game.hands.flatMap { $0.cards.map(\.id) })
        holeFaceUp = game.isHoleCardRevealed
        resultsShown = game.phase == .settled
        controlsPhase = game.phase
        showingSummary = game.ending != nil
        if showingSummary {
            // In case the app closed between the last hand and the result.
            model.file.stats.recordBlackjackRun(game)
        }
        fitBetToChips()
    }

    /// A round is decided as soon as it's played; only its animation takes
    /// time. Leaving during that stops the animation and does the
    /// bookkeeping it would have ended with. Recording twice counts once.
    private func leave() {
        if busy {
            playback?.cancel()
            model.file.stats.recordBlackjack(game)
            model.file.stats.recordBlackjackRun(game)
            fitBetToChips()
            model.save()
        }
        onBack()
    }

    private func deal() {
        withAnimation(Motion.interface) {
            shown = []
            holeFaceUp = false
            resultsShown = false
        }
        let amount = bet
        run { try $0.deal(bet: amount) }
    }

    private func newRun() {
        Haptics.shared.light()
        Sounds.shared.play(.tap)
        model.file.blackjack = BlackjackGame()
        model.save()
        isNewBest = false
        shown = []
        holeFaceUp = false
        resultsShown = false
        controlsPhase = .betting
        chipsOverride = nil
        withAnimation(Motion.handOff(reduceMotion: reduceMotion)) { showingSummary = false }
        fitBetToChips()
    }

    /// Applies an action to a copy of the game, stores it, and plays the
    /// resulting steps.
    private func run(_ action: (inout BlackjackGame) throws -> [BlackjackGame.Event]) {
        guard !busy, var next = model.file.blackjack else { return }
        let events: [BlackjackGame.Event]
        do {
            events = try action(&next)
        } catch {
            Haptics.shared.rigid()
            return
        }
        // Show bets leaving at once, and winnings only when the round settles.
        let payouts = events.reduce(0) { total, event in
            if case .settled(_, _, let payout) = event { return total + payout }
            return total
        }
        chipsOverride = next.chips - payouts
        model.file.blackjack = next
        play(events)
    }

    private func play(_ events: [BlackjackGame.Event]) {
        busy = true
        let step: Duration = reduceMotion ? .milliseconds(80) : .milliseconds(240)
        playback = Task {
            for event in events {
                if Task.isCancelled { return }
                switch event {
                case .dealt(let card, _, _):
                    withAnimation(Motion.card) { _ = shown.insert(card.id) }
                    Haptics.shared.light()
                    Sounds.shared.play(.card)
                    try? await Task.sleep(for: step)
                case .split:
                    Haptics.shared.rigid()
                    Sounds.shared.play(.chips)
                    try? await Task.sleep(for: step)
                case .doubled:
                    Haptics.shared.rigid()
                    Sounds.shared.play(.chips)
                case .revealedHoleCard:
                    withAnimation(Motion.card) { holeFaceUp = true }
                    Haptics.shared.rigid()
                    Sounds.shared.play(.flip)
                    try? await Task.sleep(for: step * 1.5)
                case .settled:
                    break
                }
            }
            if Task.isCancelled { return }
            if game.phase == .settled {
                finishRound()
            } else {
                withAnimation(Motion.number) { chipsOverride = nil }
            }
            withAnimation(Motion.interface) { controlsPhase = game.phase }
            if game.ending != nil {
                await finishRun()
            }
            busy = false
        }
    }

    private func finishRound() {
        let net = game.hands.reduce(0) { $0 + $1.payout } - game.totalBet
        withAnimation(Motion.number) {
            chipsOverride = nil
            resultsShown = true
        }
        if net > 0 {
            Haptics.shared.win()
            Sounds.shared.play(.win)
            flash = true
            withAnimation(.easeOut(duration: reduceMotion ? 0.4 : 0.24)) { flash = false }
        } else if net < 0 {
            Haptics.shared.loss()
        } else {
            Haptics.shared.tick()
        }
        model.file.stats.recordBlackjack(game)
        fitBetToChips()
        model.save()
    }

    /// Records the run, lets the last hand sit for a moment, then shows the result.
    private func finishRun() async {
        let bestBefore = model.file.stats.blackjack.bestShoe
        model.file.stats.recordBlackjackRun(game)
        model.save()
        isNewBest = bestBefore.map { game.chips > $0 } ?? false
        try? await Task.sleep(for: Motion.resultPause(reduceMotion: reduceMotion))
        if Task.isCancelled { return }
        withAnimation(Motion.handOff(reduceMotion: reduceMotion)) {
            showingSummary = true
        }
        if game.net > 0 || isNewBest {
            Haptics.shared.win()
        } else {
            Haptics.shared.tick()
        }
    }

    /// Keeps the chosen bet affordable after a loss.
    private func fitBetToChips() {
        let balance = game.chips
        if bet > balance, let largest = Self.betOptions.last(where: { $0 <= balance }) {
            bet = largest
        }
    }

    // MARK: Words

    /// "17", or "Soft 17" when an ace counts as 11 in a hand of two or more.
    private func totalText(_ cards: [Card]) -> String {
        let total = BlackjackTotal(cards)
        return total.isSoft && total.value < 21 && cards.count > 1 ? "Soft \(total.value)" : "\(total.value)"
    }

    private func resultText(_ result: BlackjackGame.Result) -> String {
        switch result {
        case .blackjack: "Blackjack."
        case .win: "You win."
        case .push: "Push."
        case .lose: "Dealer wins."
        case .bust: "Bust."
        }
    }
}

/// A hairline that shortens from the right as the shoe runs down to the cut card.
private struct ShoeMeter: View {
    let remaining: Double
    @Environment(\.displayScale) private var scale

    var body: some View {
        GeometryReader { proxy in
            ZStack(alignment: .leading) {
                Rectangle().fill(Ink.line)
                Rectangle().fill(Ink.secondary)
                    .frame(width: proxy.size.width * remaining)
            }
        }
        .frame(height: max(1, 2 / scale))
    }
}
