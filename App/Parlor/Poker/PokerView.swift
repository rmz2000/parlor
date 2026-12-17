import ParlorCore
import SwiftUI

/// Poker: a five-player sit-and-go. Opponents in a row along the top, the
/// board and pot in the middle, your two cards and the betting words at
/// the bottom.
///
/// One line under the title keeps the tournament in view: the blinds, how
/// many players are left and who leads. After each hand, a line per winner
/// says who took what, and with which hand. When you're out, or the last
/// one standing, the table gives way to your place.
struct PokerView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var typeSize
    let names: Namespace.ID
    let onBack: () -> Void

    @State private var display: PokerDisplay?
    @State private var busy = false
    /// Plays a hand's steps back, so leaving can stop it.
    @State private var playback: Task<Void, Never>?
    @State private var raises = RaisePicker()
    /// An action that would put all your chips in, waiting for a second tap.
    @State private var confirming: PokerTable.Action?
    @State private var flash = false
    /// What the controls show, updated only after a hand's steps finish.
    @State private var controlsPhase: PokerTable.Phase = .waiting
    /// The tournament is over and your place is on screen.
    @State private var showingSummary = false
    /// Set when this tournament beat your best finish.
    @State private var isNewBest = false
    /// A short screen, like an iPhone SE: the table closes up to fit.
    @State private var compact = false

    private static let boardCard = CardMetrics(width: 54)
    private static let seatCard = CardMetrics(width: 32)

    private var table: PokerTable? { model.file.poker }

    var body: some View {
        GeometryReader { screen in
            content
                .onAppear { compact = screen.size.height < 700 }
        }
    }

    private var content: some View {
        VStack(alignment: .leading, spacing: 0) {
            header
                .padding(.top, compact ? 0 : Space.unit)
            if showingSummary, let table, let result = table.result {
                summary(result)
                    .transition(.handOff)
            } else if let table, let display {
                VStack(alignment: .leading, spacing: 0) {
                    if typeSize.isAccessibilitySize {
                        // Large text doesn't fit on one screen: the table
                        // scrolls, starting at your cards, and the controls
                        // stay where they are.
                        ScrollView {
                            VStack(alignment: .leading, spacing: 0) {
                                tableArea(table: table, display: display)
                                // At these sizes the bet sizes can be taller
                                // than the room for controls, so they scroll too.
                                if controlsPhase == .playerTurn, confirming == nil,
                                   let options = table.options, raises.isOpen, options.canRaise {
                                    raiseRow(table: table, options: options)
                                        .opacity(busy ? 0.4 : 1)
                                        .allowsHitTesting(!busy)
                                        .padding(.top, Space.unit * 3)
                                }
                            }
                        }
                        .defaultScrollAnchor(.bottom)
                        .scrollBounceBehavior(.basedOnSize)
                    } else {
                        tableArea(table: table, display: display)
                    }
                    controls(table: table)
                        .padding(.top, compact ? Space.unit : Space.unit * 3)
                }
                .transition(.handOff)
            } else {
                Spacer()
            }
        }
        .padding(.horizontal, Space.margin)
        .padding(.bottom, Space.unit)
        .inversionFlash(flash)
        .onAppear(perform: prepare)
    }

    // MARK: Zones

    @ViewBuilder
    private func tableArea(table: PokerTable, display: PokerDisplay) -> some View {
        tournamentLine(display: display)
            .padding(.top, compact ? Space.unit : Space.unit * 2)
        opponents(table: table, display: display)
            .padding(.top, compact ? Space.unit : Space.section / 2)
        Spacer(minLength: compact ? 4 : Space.unit * 2)
        board(display: display)
        Spacer(minLength: compact ? 4 : Space.unit * 2)
        you(table: table, display: display)
    }

    private var header: some View {
        HStack(alignment: .firstTextBaseline) {
            Text("Poker")
                .font(Typeface.title())
                .matchedGeometryEffect(id: GameKind.poker.id, in: names, isSource: false)
            Spacer()
            if !showingSummary, let display {
                let chips = display.stacks[0]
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

    /// "Blinds 15/30" on the left; "4 left · Ivy leads" on the right.
    private func tournamentLine(display: PokerDisplay) -> some View {
        let leader: String? = display.leader.map { $0 == 0 ? "You lead" : "\(display.names[$0]) leads" }
        return HStack(alignment: .firstTextBaseline) {
            Text("Blinds \(display.blinds.small)/\(display.blinds.big)")
                .contentTransition(.numericText())
            Spacer()
            Text(["\(display.playersLeft) left", leader].compactMap { $0 }.joined(separator: " · "))
                .contentTransition(.numericText())
        }
        .font(Typeface.number(13))
        .foregroundStyle(Ink.secondary)
        .animation(Motion.interface, value: display.blinds)
        .animation(Motion.interface, value: display.leader)
    }

    private func opponents(table: PokerTable, display: PokerDisplay) -> some View {
        HStack(alignment: .top, spacing: 0) {
            ForEach(1..<table.seats.count, id: \.self) { seat in
                seatView(seat, display: display)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    private func seatView(_ seat: Int, display: PokerDisplay) -> some View {
        let place = display.out[seat]
        let folded = display.folded.contains(seat) || place != nil
        let winner = display.winners.contains(seat)
        let leads = display.leader == seat
        return VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 4) {
                Text(display.names[seat])
                    .font(Typeface.caption())
                    .foregroundStyle(folded ? Ink.tertiary : Ink.primary)
                if display.button == seat && place == nil {
                    Circle().fill(Ink.primary).frame(width: 4, height: 4)
                        .accessibilityLabel("Dealer button")
                }
            }
            Text(place == nil ? ParlorFormat.chips(display.stacks[seat]) : "Out")
                .font(Typeface.number(13, medium: leads))
                .foregroundStyle(folded ? Ink.tertiary : leads ? Ink.primary : Ink.secondary)
                .contentTransition(.numericText(value: Double(display.stacks[seat])))
            seatCards(seat, display: display)
            Text(place.map(ParlorFormat.place) ?? display.handNames[seat] ?? display.labels[seat] ?? " ")
                .font(Typeface.caption())
                .foregroundStyle(winner ? Ink.primary : place != nil ? Ink.tertiary : Ink.secondary)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .accessibilityElement(children: .combine)
        .animation(Motion.interface, value: display)
    }

    @ViewBuilder
    private func seatCards(_ seat: Int, display: PokerDisplay) -> some View {
        let metrics = Self.seatCard
        HStack(spacing: 3) {
            if let cards = display.revealed[seat] {
                ForEach(cards) { card in
                    CardFace(card: card, metrics: metrics)
                        .opacity(dimmed(card, display) ? 0.35 : 1)
                }
            } else if display.holeCardsDealt && !display.folded.contains(seat) && display.out[seat] == nil {
                CardBack(metrics: metrics)
                CardBack(metrics: metrics)
            } else {
                Color.clear.frame(width: metrics.width, height: metrics.height)
            }
        }
        .frame(height: metrics.height)
    }

    private func board(display: PokerDisplay) -> some View {
        VStack(alignment: .leading, spacing: Space.unit + 2) {
            Text(display.pot > 0 ? "Pot \(ParlorFormat.chips(display.pot))" : " ")
                .font(Typeface.number(13))
                .foregroundStyle(Ink.secondary)
                .contentTransition(.numericText(value: Double(display.pot)))
                .animation(Motion.number, value: display.pot)
            HStack(spacing: 8) {
                ForEach(display.board) { card in
                    CardFace(card: card, metrics: Self.boardCard)
                        .opacity(dimmed(card, display) ? 0.35 : 1)
                        .transition(.asymmetric(insertion: .offset(x: 160, y: -200).combined(with: .opacity),
                                                removal: .opacity))
                }
            }
            .frame(height: Self.boardCard.height, alignment: .leading)
            .animation(Motion.card, value: display.board)
            winLines(display: display)
        }
    }

    /// Who took what: "Bo · Two pair · 160". A fixed height, so the board
    /// never moves when these appear.
    private func winLines(display: PokerDisplay) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            ForEach(display.winLines.prefix(3), id: \.seat) { line in
                Text(line.text)
                    .font(Typeface.caption())
                    .foregroundStyle(line.seat == 0 ? Ink.primary : Ink.secondary)
                    .transition(.opacity)
            }
        }
        .frame(height: compact ? 38 : 56, alignment: .top)
        .animation(Motion.interface, value: display.wins)
    }

    private func you(table: PokerTable, display: PokerDisplay) -> some View {
        let cards = display.holeCardsDealt ? table.player.holeCards : []
        return VStack(alignment: .leading, spacing: Space.unit + 2) {
            HStack(spacing: 8) {
                ForEach(cards) { card in
                    CardFace(card: card, metrics: .regular)
                        .opacity(display.folded.contains(0) || dimmed(card, display) ? 0.35 : 1)
                        .transition(.asymmetric(insertion: .offset(x: 160, y: -300).combined(with: .opacity),
                                                removal: .opacity))
                }
            }
            .frame(height: CardMetrics.regular.height, alignment: .leading)
            .animation(Motion.card, value: cards)
            HStack(spacing: 6) {
                Text("You")
                if display.button == 0 {
                    Circle().fill(Ink.primary).frame(width: 4, height: 4)
                        .accessibilityLabel("Dealer button")
                }
                // "· Pair · +220": the hand, then what it won or lost.
                let words = [display.handNames[0] ?? display.labels[0],
                             display.playerNet.flatMap { $0 == 0 ? nil : ParlorFormat.signedChips($0) }]
                    .compactMap { $0 }
                if !words.isEmpty {
                    Text("· " + words.joined(separator: " · "))
                        .foregroundStyle(display.winners.contains(0) || (display.playerNet ?? 0) > 0
                                         ? Ink.primary : Ink.secondary)
                        .contentTransition(.opacity)
                }
            }
            .font(Typeface.caption())
            .foregroundStyle(Ink.primary)
            .animation(Motion.interface, value: display.playerNet)
        }
    }

    /// At a showdown, every card outside the winning hands dims.
    private func dimmed(_ card: Card, _ display: PokerDisplay) -> Bool {
        !display.winningCards.isEmpty && !display.winningCards.contains(card.id)
    }

    // MARK: Controls

    @ViewBuilder
    private func controls(table: PokerTable) -> some View {
        VStack(alignment: .leading, spacing: Space.unit * 2) {
            if controlsPhase == .playerTurn, let action = confirming {
                ConfirmRow(message: "This puts in all \(ParlorFormat.chips(table.player.stack)) of your chips.",
                           confirm: "All in") {
                    confirming = nil
                    act(action, confirmed: true)
                } cancel: {
                    withAnimation(Motion.interface) { confirming = nil }
                }
            } else if controlsPhase == .playerTurn, let options = table.options {
                if raises.isOpen && options.canRaise && !typeSize.isAccessibilitySize {
                    raiseRow(table: table, options: options)
                        .opacity(busy ? 0.4 : 1)
                        .allowsHitTesting(!busy)
                }
                actionRow(options: options)
                .opacity(busy ? 0.4 : 1)
                .allowsHitTesting(!busy)
                // Back makes room for the raise amounts at large text sizes.
                if !(raises.isOpen && compact) {
                    Button("Back", action: leave)
                        .buttonStyle(WordButtonStyle(color: Ink.secondary))
                        .tapReach(.down)
                }
            } else {
                if controlsPhase != .finished, table.nextHandBlinds != table.blinds || table.handNumber == 0 {
                    let next = table.nextHandBlinds
                    Text(table.handNumber == 0
                         ? "Five players, 1,000 each. Blinds \(next.small)/\(next.big), rising every \(table.config.handsPerLevel) hands."
                         : "Blinds go up to \(next.small)/\(next.big) next hand.")
                        .font(Typeface.caption())
                        .foregroundStyle(Ink.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                        .opacity(busy ? 0.4 : 1)
                        .transition(.opacity)
                }
                HStack {
                    Button("Back", action: leave)
                        .buttonStyle(WordButtonStyle(color: Ink.secondary))
                    Spacer()
                    if controlsPhase != .playerTurn && controlsPhase != .finished && !busy {
                        Button("Deal", action: deal)
                            .buttonStyle(WordButtonStyle(font: Typeface.title()))
                    }
                }
                .tapReach(.down)
            }
        }
        // A steady height, so the table above doesn't shift as buttons
        // change. It grows only when large text needs more.
        .frame(minHeight: compact ? 84 : 150, alignment: .bottom)
        .animation(Motion.interface, value: busy)
    }

    /// Fold, Check or Call, and Bet or Raise: on one line, or on two when
    /// large text needs it.
    private func actionRow(options: PokerTable.Options) -> some View {
        let fold = Button("Fold") { act(.fold) }
            .buttonStyle(WordButtonStyle(color: Ink.secondary, font: Typeface.title()))
        let call = Button(options.canCheck ? "Check" : "Call \(ParlorFormat.chips(options.callAmount))") {
            act(options.canCheck ? .check : .call)
        }
        .buttonStyle(WordButtonStyle(font: Typeface.title()))
        // Lights up once a size is picked and a tap will place it.
        let raise = Button(options.canCheck ? "Bet" : "Raise") { tapRaise(options: options) }
            .buttonStyle(WordButtonStyle(color: raises.selected != nil ? Ink.primary : Ink.secondary,
                                         font: Typeface.title()))
        return ViewThatFits(in: .horizontal) {
            HStack {
                // Folding when checking is free only ever loses, so
                // it isn't offered then.
                if !options.canCheck {
                    fold
                    Spacer()
                }
                call
                Spacer()
                if options.canRaise { raise }
            }
            VStack(alignment: .leading, spacing: Space.unit * 2) {
                call
                HStack {
                    if !options.canCheck { fold }
                    Spacer()
                    if options.canRaise { raise }
                }
            }
        }
    }

    /// Raise sizes as words with their amounts. Tap one to pick it; Bet or
    /// Raise places it. All on one line, or fewer per line when large text
    /// needs it, so an amount is never cut off.
    private func raiseRow(table: PokerTable, options: PokerTable.Options) -> some View {
        let toCall = options.callAmount
        let potRaise = table.currentBet + table.pot + toCall
        let halfPot = table.currentBet + (table.pot + toCall) / 2
        let clamp = { (amount: Int) in min(max(amount, options.minimumRaiseTo), options.maximumRaiseTo) }
        var sizes = [RaiseSize(label: "Min", amount: options.minimumRaiseTo)]
        for size in [RaiseSize(label: "½ pot", amount: clamp(halfPot)), RaiseSize(label: "Pot", amount: clamp(potRaise))]
        where !sizes.contains(where: { $0.amount == size.amount }) && size.amount < options.maximumRaiseTo {
            sizes.append(size)
        }
        sizes.removeAll { $0.amount == options.maximumRaiseTo }
        sizes.append(RaiseSize(label: "All in", amount: options.maximumRaiseTo))

        return ViewThatFits(in: .horizontal) {
            raiseGrid(sizes, perRow: sizes.count, table: table, options: options)
            raiseGrid(sizes, perRow: 2, table: table, options: options)
            raiseGrid(sizes, perRow: 1, table: table, options: options)
        }
        .transition(.opacity.combined(with: .move(edge: .bottom)))
    }

    private func raiseGrid(_ sizes: [RaiseSize], perRow: Int,
                           table: PokerTable, options: PokerTable.Options) -> some View {
        Grid(alignment: .leading, horizontalSpacing: Space.unit * 3, verticalSpacing: Space.unit * 2) {
            ForEach(Array(stride(from: 0, to: sizes.count, by: perRow)), id: \.self) { start in
                GridRow {
                    ForEach(sizes[start..<min(start + perRow, sizes.count)]) { size in
                        raiseButton(size, table: table, options: options)
                    }
                }
            }
        }
    }

    private func raiseButton(_ size: RaiseSize, table: PokerTable, options: PokerTable.Options) -> some View {
        let selected = raises.selected == size.amount
        // The other sizes are what you raise to. All in is what you put in.
        let amount = size.amount == options.maximumRaiseTo ? table.player.stack : size.amount
        return Button {
            Haptics.shared.tick()
            Sounds.shared.play(.chips)
            withAnimation(Motion.interface) { raises.tapSize(size.amount) }
        } label: {
            VStack(alignment: .leading, spacing: 2) {
                Text(size.label).font(Typeface.caption())
                    .foregroundStyle(selected ? Ink.primary : Ink.secondary)
                Text(ParlorFormat.chips(amount)).font(Typeface.number(17, medium: selected))
            }
        }
        .buttonStyle(WordButtonStyle(color: selected ? Ink.primary : Ink.secondary))
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    // MARK: The result

    private func summary(_ result: PokerTable.Result) -> some View {
        let stats = model.file.stats.poker
        var rows: [RunSummary.Row] = [
            .init(label: "Chips", value: result.finalChips > 0
                  ? ParlorFormat.chips(result.finalChips)
                  : "0 · peak \(ParlorFormat.chips(result.peakChips))"),
            .init(label: "Hands", value: "\(result.handsPlayed)"),
        ]
        if stats.tournaments <= 1 && result.place != 1 {
            rows.append(.init(label: "Best finish", value: "First tournament"))
        } else if isNewBest {
            rows.append(.init(label: "Best finish",
                              value: result.place == 1 && stats.firstPlaces == 1 ? "First win" : "New best",
                              isEmphasized: true))
        } else if let best = stats.bestPlace {
            rows.append(.init(label: "Best finish", value: ParlorFormat.place(best)))
        }
        if stats.tournaments > 1 {
            rows.append(.init(label: "Won", value: "\(stats.firstPlaces) of \(stats.tournaments)"))
        }
        return ResultScreen(
            summary: RunSummary(
                caption: result.place == 1 ? "Tournament won" : "Knocked out",
                headline: ParlorFormat.place(result.place),
                subline: "of \(result.players)",
                sublineIsBright: result.place == 1,
                rows: rows
            ),
            onBack: onBack
        ) {
            AgainButton(action: newTournament)
        }
    }

    // MARK: Actions

    private func prepare() {
        if model.file.poker == nil {
            model.file.poker = PokerTable()
        }
        guard let table else { return }
        display = PokerDisplay(table)
        controlsPhase = table.phase
        showingSummary = table.phase == .finished
        if showingSummary {
            // In case the app closed between the last hand and the result.
            model.file.stats.recordPokerTournament(table)
        }
    }

    private func newTournament() {
        Haptics.shared.light()
        Sounds.shared.play(.tap)
        let table = PokerTable()
        model.file.poker = table
        model.save()
        isNewBest = false
        raises.close()
        display = PokerDisplay(table)
        controlsPhase = table.phase
        withAnimation(Motion.handOff(reduceMotion: reduceMotion)) { showingSummary = false }
    }

    /// Back works at any moment. A hand's outcome is known as soon as you
    /// act; only its animation takes time. Leaving during that stops the
    /// animation and does the bookkeeping it would have ended with.
    /// Recording twice counts once.
    private func leave() {
        if busy, let table {
            playback?.cancel()
            model.file.stats.recordPoker(table)
            model.file.stats.recordPokerTournament(table)
            model.save()
        }
        onBack()
    }

    private func deal() {
        run { table in try table.startHand() }
    }

    private func tapRaise(options: PokerTable.Options) {
        var next = raises
        guard let amount = next.tapRaise() else {
            Haptics.shared.tick()
            Sounds.shared.play(.tap)
            withAnimation(Motion.interface) { raises = next }
            return
        }
        act(amount == options.maximumRaiseTo ? .allIn : .raise(to: amount))
    }

    private func act(_ action: PokerTable.Action, confirmed: Bool = false) {
        if !confirmed, table?.commitsAllChips(action) == true {
            Haptics.shared.tick()
            Sounds.shared.play(.tap)
            withAnimation(Motion.interface) {
                raises.close()
                confirming = action
            }
            return
        }
        withAnimation(Motion.interface) { raises.close() }
        run { table in try table.act(action) }
    }

    private func run(_ action: (inout PokerTable) throws -> [PokerTable.Event]) {
        guard !busy, var next = model.file.poker else { return }
        let events: [PokerTable.Event]
        do {
            events = try action(&next)
        } catch {
            Haptics.shared.rigid()
            return
        }
        model.file.poker = next
        play(events, finalTable: next)
    }

    /// Replays the events with pauses, so opponents seem to think and the
    /// board comes down card by card.
    private func play(_ events: [PokerTable.Event], finalTable: PokerTable) {
        busy = true
        let scale: Double = reduceMotion ? 0.35 : 1
        playback = Task {
            for event in events {
                if Task.isCancelled { return }
                // Once you've folded, the rest of the hand plays faster.
                let pace = scale * (display?.folded.contains(0) == true ? 0.4 : 1)
                var pause = 0.0
                switch event {
                case .blindsRaised:
                    Haptics.shared.tick()
                    pause = 0.3
                case .acted(let seat, let action, _):
                    pause = seat == 0 ? 0.15 : 0.5
                    if seat != 0 { Haptics.shared.tick() }
                    switch action {
                    case .fold: Sounds.shared.play(.card, volume: 0.5)
                    case .check: Sounds.shared.play(.knock)
                    case .call, .raise, .allIn: Sounds.shared.play(.chips)
                    }
                case .postedBlind:
                    Sounds.shared.play(.chips, volume: 0.6)
                    pause = 0.15
                case .dealtHoleCards:
                    Haptics.shared.light()
                    Sounds.shared.play(.card)
                    pause = 0.35
                case .dealtBoard(let street, let cards):
                    // Start the new street, then lay the cards down one at a time.
                    withAnimation(Motion.interface) {
                        display?.apply(.dealtBoard(street, []))
                    }
                    for card in cards {
                        if Task.isCancelled { return }
                        withAnimation(Motion.card) { display?.board.append(card) }
                        Haptics.shared.light()
                        Sounds.shared.play(.card)
                        try? await Task.sleep(for: .seconds(0.2 * pace))
                    }
                    try? await Task.sleep(for: .seconds(0.2 * pace))
                    continue
                case .showedDown:
                    Sounds.shared.play(.flip)
                    pause = 0.45
                case .wonPot(let seat, _, _, _):
                    if seat == 0 { Haptics.shared.cascade(steps: 8) }
                    pause = 0.6
                case .eliminated(let seat, _):
                    if seat != 0 { Haptics.shared.rigid() }
                    pause = 0.5
                default:
                    break
                }
                withAnimation(Motion.interface) { display?.apply(event) }
                if pause > 0 { try? await Task.sleep(for: .seconds(pause * pace)) }
            }
            if Task.isCancelled { return }
            await finish(finalTable)
        }
    }

    private func finish(_ table: PokerTable) async {
        if let hand = table.lastHand, table.phase == .handOver || table.phase == .finished {
            withAnimation(Motion.interface) { display?.playerNet = hand.net }
            if table.phase == .handOver {
                if hand.net > 0 {
                    Haptics.shared.win()
                    Sounds.shared.play(.win)
                    flash = true
                    withAnimation(.easeOut(duration: reduceMotion ? 0.4 : 0.24)) { flash = false }
                } else if hand.net < 0 && hand.shownHand != nil {
                    Haptics.shared.loss()
                }
            }
            model.file.stats.recordPoker(table)
            model.save()
        }
        withAnimation(Motion.interface) {
            display = merged(display, with: table)
            controlsPhase = table.phase
        }
        if table.phase == .finished {
            await finishTournament(table)
        }
        busy = false
    }

    /// Records the result, lets the last hand sit for a moment, then shows your place.
    private func finishTournament(_ table: PokerTable) async {
        guard let result = table.result else { return }
        let bestBefore = model.file.stats.poker.bestPlace
        model.file.stats.recordPokerTournament(table)
        model.save()
        isNewBest = bestBefore.map { result.place < $0 } ?? (result.place == 1)
        if result.place == 1 {
            Haptics.shared.win()
            Sounds.shared.play(.win)
            flash = true
            withAnimation(.easeOut(duration: reduceMotion ? 0.4 : 0.3)) { flash = false }
        } else {
            Haptics.shared.loss()
        }
        try? await Task.sleep(for: Motion.resultPause(reduceMotion: reduceMotion))
        if Task.isCancelled { return }
        withAnimation(Motion.handOff(reduceMotion: reduceMotion)) {
            showingSummary = true
        }
    }

    /// Keeps the hand's words and showdown on screen but takes the numbers
    /// from the table, so the display can never drift from the real state.
    private func merged(_ display: PokerDisplay?, with table: PokerTable) -> PokerDisplay {
        var fresh = display ?? PokerDisplay(table)
        fresh.stacks = table.seats.map(\.stack)
        fresh.names = table.seats.map(\.name)
        fresh.blinds = table.blinds
        if table.phase == .playerTurn {
            fresh.pot = table.pot
            fresh.streetBets = table.seats.map(\.streetBet)
            fresh.contributed = table.seats.map(\.handTotal)
        }
        return fresh
    }
}

/// One raise choice: a word and its amount.
private struct RaiseSize: Identifiable {
    let label: String
    let amount: Int
    var id: Int { amount }
}
