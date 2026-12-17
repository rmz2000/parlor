import ParlorCore
import SwiftUI

/// Solitaire: foundations and the deck along the top, seven columns below,
/// and every control at the bottom. Tap a card to send it to its best
/// place; cards fly between piles because each one keeps its identity.
///
/// A solved game gives way to its result: the time, the moves, and how
/// they compare with your best. There's no losing screen: a game you
/// can't finish stays open until you deal again.
struct SolitaireView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    let names: Namespace.ID
    let onBack: () -> Void

    @Namespace private var cardSpace
    @AppStorage("solitaireDrawThree") private var drawThree = false

    @State private var dealing = false
    @State private var finishing = false
    /// What to do once the player agrees to discard the game in progress.
    @State private var pendingDeal: PendingDeal?

    private enum PendingDeal: Equatable {
        case new
        case draw(three: Bool)
    }

    /// A game with moves in it that isn't finished: dealing again loses it.
    private var hasProgress: Bool {
        guard let game else { return false }
        return game.status == .playing && game.moves > 0
    }
    @State private var flash = false
    @State private var note: String?
    /// The card that shakes after an illegal tap.
    @State private var shakingID: Int?
    @State private var shakeOffset: CGFloat = 0
    /// The card (or the stock) a hint points at.
    @State private var hintedID: Int?
    @State private var hintedStock = false
    /// Where the hinted card goes: the card it lands on, or the empty pile.
    @State private var hintedTargetID: Int?
    @State private var hintedTargetPile: SolitaireGame.Pile?
    /// The game is solved and its result is on screen.
    @State private var showingSummary = false
    /// How the time compared with the best before this win.
    @State private var best: PersonalBest?
    /// Set when this win took fewer moves than any before it.
    @State private var fewestMoves = false

    private static let gap: CGFloat = 5
    /// The cards get more of the screen's width than the text around them.
    private static let tableMargin: CGFloat = 12

    private var game: SolitaireGame? { model.file.solitaire }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header
                .padding(.top, Space.unit)
            if showingSummary, let game {
                result(game)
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
        // The clock only runs while you're looking at the game.
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { model.file.solitaire?.resume() }
        }
        .onDisappear { model.file.solitaire?.pause() }
    }

    // MARK: Zones

    private var table: some View {
        VStack(alignment: .leading, spacing: 0) {
            GeometryReader { proxy in
                let width = floor((proxy.size.width - Self.gap * 6) / 7)
                let metrics = CardMetrics(width: width)
                VStack(alignment: .leading, spacing: Space.unit * 3) {
                    if let game {
                        topRow(game, metrics: metrics)
                        tableau(game, metrics: metrics,
                                height: proxy.size.height - metrics.height - Space.unit * 3)
                    } else {
                        Color.clear
                    }
                }
            }
            .padding(.horizontal, Self.tableMargin - Space.margin)
            .padding(.top, Space.margin)
            status
                .padding(.top, Space.unit)
            controls
                .padding(.top, Space.unit * 2)
        }
    }

    private var header: some View {
        HStack(alignment: .firstTextBaseline) {
            Text("Solitaire")
                .font(Typeface.title())
                .matchedGeometryEffect(id: GameKind.solitaire.id, in: names, isSource: false)
            Spacer()
            if !showingSummary {
                TimelineView(.periodic(from: .now, by: 1)) { context in
                    let seconds = game?.elapsed(at: context.date) ?? 0
                    Text(ParlorFormat.duration(seconds))
                        .font(Typeface.score())
                        .contentTransition(.numericText())
                        .animation(Motion.number, value: Int(seconds))
                }
                .transition(.opacity)
            }
        }
        .foregroundStyle(Ink.primary)
    }

    /// Foundations in the first four columns, then the waste and the stock
    /// on the right, under the thumb.
    private func topRow(_ game: SolitaireGame, metrics: CardMetrics) -> some View {
        HStack(alignment: .top, spacing: Self.gap) {
            ForEach(Suit.allCases, id: \.self) { suit in
                foundation(suit, game: game, metrics: metrics)
            }
            Color.clear.frame(width: metrics.width, height: metrics.height)
            waste(game, metrics: metrics)
            stock(game, metrics: metrics)
        }
    }

    private func foundation(_ suit: Suit, game: SolitaireGame, metrics: CardMetrics) -> some View {
        let pile = game.foundation(suit)
        return ZStack {
            emptySlot(metrics: metrics, glyph: suit.glyph)
                .overlay { hintRing(shown: hintedTargetPile == .foundation(suit), dashed: true) }
            ForEach(Array(pile.suffix(2).enumerated()), id: \.element.id) { _, card in
                cardView(card, faceUp: true, metrics: metrics)
            }
        }
        .frame(width: metrics.width, height: metrics.height)
        .contentShape(Rectangle())
        .onTapGesture { perform(card: pile.last?.id) { try $0.tap(.foundation(suit)) } }
        .accessibilityLabel(pile.last.map { "\($0.accessibilityName) on the \(suit.name) foundation" }
                            ?? "Empty \(suit.name) foundation")
    }

    /// The waste: one card, or a fan of three when drawing three. The fan
    /// borrows the empty column to its left, so each card shows its rank,
    /// and only the one you can play is fully lit.
    private func waste(_ game: SolitaireGame, metrics: CardMetrics) -> some View {
        let three = game.drawMode == .three
        let shown = Array(game.waste.suffix(three ? 3 : 2))
        let fan = three ? (metrics.width + Self.gap) / 2 : 0
        return ZStack(alignment: .trailing) {
            ForEach(Array(shown.enumerated()), id: \.element.id) { index, card in
                let playable = index == shown.count - 1
                cardView(card, faceUp: true, metrics: metrics, showsCentre: playable)
                    .overlay {
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .fill(Ink.ground.opacity(three && !playable ? 0.5 : 0))
                            .allowsHitTesting(false)
                    }
                    .cardEdge()
                    .offset(x: -fan * CGFloat(shown.count - 1 - index))
            }
        }
        .frame(width: metrics.width, height: metrics.height, alignment: .trailing)
        .contentShape(Rectangle())
        .onTapGesture { perform(card: game.waste.last?.id) { try $0.tap(.waste) } }
    }

    private func stock(_ game: SolitaireGame, metrics: CardMetrics) -> some View {
        ZStack {
            emptySlot(metrics: metrics, glyph: game.waste.isEmpty ? "" : "↺")
            if let top = game.stock.last {
                cardView(top, faceUp: false, metrics: metrics)
                    .overlay { hintRing(shown: hintedStock) }
            }
        }
        .frame(width: metrics.width, height: metrics.height)
        .contentShape(Rectangle())
        .onTapGesture { perform(card: nil) { try $0.draw() } }
        .accessibilityLabel(game.stock.isEmpty ? "Turn the waste over" : "Draw, \(game.stock.count) left")
        .accessibilityAddTraits(.isButton)
    }

    private func tableau(_ game: SolitaireGame, metrics: CardMetrics, height: CGFloat) -> some View {
        HStack(alignment: .top, spacing: Self.gap) {
            ForEach(0..<7, id: \.self) { column in
                let slots = game.tableau[column]
                let offsets = Self.offsets(for: slots, metrics: metrics, height: height)
                ZStack(alignment: .top) {
                    emptySlot(metrics: metrics, glyph: "")
                        .overlay { hintRing(shown: hintedTargetPile == .tableau(column), dashed: true) }
                    ForEach(Array(slots.enumerated()), id: \.element.card.id) { index, slot in
                        cardView(slot.card, faceUp: slot.isFaceUp, metrics: metrics,
                                 showsCentre: index == slots.count - 1)
                            .offset(y: offsets[index])
                            .onTapGesture {
                                guard slot.isFaceUp else { return }
                                perform(card: slot.card.id) { try $0.tap(.tableau(column), index: index) }
                            }
                    }
                }
                .frame(width: metrics.width, height: height, alignment: .top)
            }
        }
    }

    /// Face-down cards overlap tightly, face-up ones show their corner.
    /// Long columns squeeze so they always fit.
    private static func offsets(for slots: [SolitaireGame.Slot], metrics: CardMetrics, height: CGFloat) -> [CGFloat] {
        let down: CGFloat = metrics.height * 0.13
        var up: CGFloat = metrics.height * 0.44
        let downs = CGFloat(slots.filter { !$0.isFaceUp }.count)
        let ups = CGFloat(max(slots.filter(\.isFaceUp).count - 1, 0))
        if ups > 0 {
            let room = height - metrics.height - downs * down
            up = max(metrics.height * 0.16, min(up, room / ups))
        }
        var y: CGFloat = 0
        return slots.map { slot in
            defer { y += slot.isFaceUp ? up : down }
            return y
        }
    }

    private func cardView(_ card: Card, faceUp: Bool, metrics: CardMetrics, showsCentre: Bool = true) -> some View {
        FlippingCard(card: card, angle: faceUp ? 0 : 180, metrics: metrics, showsCentre: showsCentre)
            .matchedGeometryEffect(id: card.id, in: cardSpace)
            .overlay { hintRing(shown: hintedID == card.id) }
            .overlay { hintRing(shown: hintedTargetID == card.id, dashed: true) }
            .offset(x: shakingID == card.id ? shakeOffset : 0)
    }

    /// What a hint points at: a ring just outside the card.
    private func hintRing(shown: Bool, dashed: Bool = false) -> some View {
        RoundedRectangle(cornerRadius: 9, style: .continuous)
            .strokeBorder(Ink.primary, style: StrokeStyle(lineWidth: 2, dash: dashed ? [5, 4] : []))
            .padding(-4)
            .opacity(shown ? 1 : 0)
            .animation(Motion.interface, value: shown)
            .allowsHitTesting(false)
    }

    private func emptySlot(metrics: CardMetrics, glyph: String) -> some View {
        RoundedRectangle(cornerRadius: 6, style: .continuous)
            .strokeBorder(Ink.line, lineWidth: 1)
            .overlay {
                Text(glyph + "\u{FE0E}")
                    .font(.system(size: metrics.width * 0.36))
                    .foregroundStyle(Ink.tertiary)
            }
            .frame(width: metrics.width, height: metrics.height)
    }

    private var status: some View {
        HStack {
            if dealing {
                Text("Dealing")
            } else if let note {
                Text(note).foregroundStyle(Ink.primary)
            } else if let game {
                let moves = game.moves == 1 ? "1 move" : "\(game.moves) moves"
                Text(game.status == .won ? "You win. · \(moves)" : moves)
                    .contentTransition(.numericText())
            }
            Spacer()
        }
        .font(Typeface.number(13))
        .foregroundStyle(Ink.secondary)
        .animation(Motion.number, value: game?.moves)
    }

    /// Draw 1 and Draw 3. Every deal is one the solver has proved can be won.
    private var modes: some View {
        HStack(spacing: Space.unit * 3) {
            Button("Draw 1") { choose(drawThree: false) }
                .buttonStyle(WordButtonStyle(color: drawThree ? Ink.secondary : Ink.primary))
            Button("Draw 3") { choose(drawThree: true) }
                .buttonStyle(WordButtonStyle(color: drawThree ? Ink.primary : Ink.secondary))
            Spacer()
        }
        .tapReach(.up)
    }

    @ViewBuilder private var controls: some View {
        if let pending = pendingDeal {
            ConfirmRow(message: message(for: pending), confirm: pending == .new ? "New game" : "Switch") {
                pendingDeal = nil
                if case .draw(let three) = pending { drawThree = three }
                newDeal()
            } cancel: {
                withAnimation(Motion.interface) { pendingDeal = nil }
            }
        } else {
            playControls
        }
    }

    private func message(for pending: PendingDeal) -> String {
        switch pending {
        case .new: "Starting a new game will discard this one."
        case .draw(let three): "Switching to Draw \(three ? 3 : 1) will discard this game."
        }
    }

    private var playControls: some View {
        VStack(alignment: .leading, spacing: Space.unit * 2) {
            modes
            HStack {
                Button("Back", action: onBack)
                    .buttonStyle(WordButtonStyle(color: Ink.secondary))
                Spacer()
                Button("Undo", action: undo)
                    .buttonStyle(WordButtonStyle(color: game?.canUndo == true ? Ink.secondary : Ink.tertiary))
                    .disabled(game?.canUndo != true)
                Spacer()
                Button("Hint", action: hint)
                    .buttonStyle(WordButtonStyle(color: Ink.secondary))
                    .disabled(game?.status == .won)
                Spacer()
                if game?.canAutoComplete == true {
                    Button("Finish", action: finish)
                        .buttonStyle(WordButtonStyle(font: Typeface.title()))
                } else {
                    Button("New") {
                        if hasProgress {
                            withAnimation(Motion.interface) { pendingDeal = .new }
                        } else {
                            newDeal()
                        }
                    }
                        .buttonStyle(WordButtonStyle(font: Typeface.title()))
                }
            }
            .tapReach(.down)
        }
        .opacity(dealing || finishing ? 0.4 : 1)
        .allowsHitTesting(!dealing && !finishing)
    }

    // MARK: The result

    private func result(_ game: SolitaireGame) -> some View {
        let stats = model.file.stats.solitaire(game.drawMode)
        let time = game.elapsed(at: game.finishedAt ?? Date())
        let comparison = best ?? .first
        var rows: [RunSummary.Row] = [
            .init(label: "Moves",
                  value: fewestMoves ? "\(game.moves) · fewest yet" : "\(game.moves)",
                  isEmphasized: fewestMoves),
        ]
        if !fewestMoves, let fewest = stats.fewestMoves, fewest < game.moves {
            rows.append(.init(label: "Fewest moves", value: "\(fewest)"))
        }
        rows.append(.init(label: "Won", value: "\(stats.won) of \(stats.played)"))
        let deal = game.drawMode == .three ? "Draw 3" : "Draw 1"

        return ResultScreen(
            summary: RunSummary(
                caption: "Solved · \(deal)",
                headline: ParlorFormat.duration(time),
                subline: comparison.words(first: "First win") { ParlorFormat.duration($0) },
                sublineIsBright: comparison.isBright || comparison == .first,
                rows: rows
            ),
            onBack: onBack
        ) {
            modes
        } primary: {
            AgainButton(action: newDeal)
                .opacity(dealing ? 0.4 : 1)
                .disabled(dealing)
        }
    }

    /// Coming back to a solved game shows its result again.
    private func prepare() {
        guard let game else {
            newDeal()
            return
        }
        model.file.solitaire?.resume()
        if game.status == .won {
            // In case the app closed between the win and saving it.
            // Recording the same game twice counts it once.
            model.file.stats.recordSolitaire(game)
            let stats = model.file.stats.solitaire(game.drawMode)
            best = .time(game.elapsed(at: game.finishedAt ?? Date()), previousBest: stats.bestTime)
            fewestMoves = false
            showingSummary = true
        }
    }

    // MARK: Playing

    /// Applies a move. Legal moves animate the cards to their new piles;
    /// an illegal one shakes the card that was tapped.
    private func perform(card: Int?, _ action: (inout SolitaireGame) throws -> [SolitaireGame.Event]) {
        guard !dealing, !finishing, var next = model.file.solitaire, next.status != .won else { return }
        withAnimation(Motion.interface) {
            hintedID = nil
            hintedStock = false
            hintedTargetID = nil
            hintedTargetPile = nil
        }
        note = nil
        do {
            let events = try action(&next)
            withAnimation(Motion.card) { model.file.solitaire = next }
            if events.contains(.won) {
                celebrate()
            } else if events.contains(where: { if case .flipped = $0 { true } else { false } }) {
                Haptics.shared.rigid()
                Sounds.shared.play(.flip)
            } else {
                Haptics.shared.light()
                Sounds.shared.play(.card)
            }
        } catch {
            shake(card)
        }
    }

    private func shake(_ id: Int?) {
        Haptics.shared.rigid()
        Sounds.shared.play(.nope)
        guard let id else { return }
        shakingID = id
        shakeOffset = 7
        withAnimation(.spring(duration: 0.35, bounce: 0.75)) { shakeOffset = 0 }
    }

    private func undo() {
        perform(card: nil) { try $0.undo() }
    }

    private func hint() {
        guard let game else { return }
        Haptics.shared.tick()
        Sounds.shared.play(.tap)
        let suggestion = game.hint()
        if let suggestion {
            let words = game.describe(suggestion)
            withAnimation(Motion.interface) { note = words }
            AccessibilityNotification.Announcement(words).post()
        }
        switch suggestion {
        case .draw?:
            withAnimation(Motion.interface) { hintedStock = true }
        case .move(let from, let index, let to)?:
            let landsOn: Card? = switch to {
            case .tableau(let column): game.tableau[column].last?.card
            case .foundation(let suit): game.foundation(suit).last
            case .stock, .waste: nil
            }
            let card: Card? = switch from {
            case .tableau(let column): game.tableau[column][index].card
            case .waste: game.waste.last
            case .foundation(let suit): game.foundation(suit).last
            case .stock: nil
            }
            withAnimation(Motion.interface) {
                hintedID = card?.id
                hintedTargetID = landsOn?.id
                hintedTargetPile = landsOn == nil ? to : nil
            }
        case nil:
            withAnimation(Motion.interface) { note = "No moves left. Undo or deal again." }
        }
    }

    /// The finishing cascade: every card goes up, lowest first, one tick each.
    private func finish() {
        finishing = true
        Task {
            while var next = model.file.solitaire, next.status != .won {
                let columns = (0..<7).filter { !next.tableau[$0].isEmpty }
                guard let column = columns.min(by: {
                    lowRank(next.tableau[$0].last!.card) < lowRank(next.tableau[$1].last!.card)
                }) else { break }
                let card = next.tableau[column].last!.card
                guard (try? next.move(from: .tableau(column), index: next.tableau[column].count - 1,
                                      to: .foundation(card.suit))) != nil else { break }
                withAnimation(Motion.card) { model.file.solitaire = next }
                Haptics.shared.tick()
                Sounds.shared.play(.card, volume: 0.6)
                try? await Task.sleep(for: .milliseconds(reduceMotion ? 20 : 70))
            }
            finishing = false
            if model.file.solitaire?.status == .won { celebrate() }
        }
    }

    /// The win: the inversion flash, then the result once the last card
    /// has landed.
    private func celebrate() {
        Haptics.shared.win()
        Sounds.shared.play(.win)
        flash = true
        withAnimation(.easeOut(duration: reduceMotion ? 0.4 : 0.24)) { flash = false }
        guard let game else { return }
        let before = model.file.stats.solitaire(game.drawMode)
        best = .time(game.elapsed(at: game.finishedAt ?? Date()), previousBest: before.bestTime)
        fewestMoves = before.fewestMoves.map { game.moves < $0 } ?? false
        model.file.stats.recordSolitaire(game)
        model.save()
        let solved = game
        Task {
            try? await Task.sleep(for: Motion.resultPause(reduceMotion: reduceMotion))
            guard let current = model.file.solitaire, current.status == .won,
                  current.seed == solved.seed, current.startedAt == solved.startedAt
            else { return }
            withAnimation(Motion.handOff(reduceMotion: reduceMotion)) { showingSummary = true }
        }
    }

    private func choose(drawThree three: Bool) {
        Haptics.shared.tick()
        Sounds.shared.play(.tap)
        guard three != drawThree || game?.status == .won else { return }
        if hasProgress {
            withAnimation(Motion.interface) { pendingDeal = .draw(three: three) }
            return
        }
        drawThree = three
        newDeal()
    }

    /// Deals a new game. The solver checks the deal first, off the main
    /// thread. A game left mid-play counts as played.
    private func newDeal() {
        guard !dealing else { return }
        if let current = game, current.status == .playing {
            model.file.stats.recordSolitaire(current)
        }
        dealing = true
        note = nil
        let mode: SolitaireGame.DrawMode = drawThree ? .three : .one
        Task {
            let fresh = await Task.detached(priority: .userInitiated) {
                // One call all but always succeeds; go again if it doesn't.
                var deal = SolitaireGame.winnable(drawMode: mode)
                while !deal.verifiedWinnable { deal = SolitaireGame.winnable(drawMode: mode) }
                return deal
            }.value
            best = nil
            fewestMoves = false
            if showingSummary {
                // Out of the result: the fresh deal fades in in its place.
                model.file.solitaire = fresh
                Haptics.shared.light()
                Sounds.shared.play(.tap)
                withAnimation(Motion.handOff(reduceMotion: reduceMotion)) { showingSummary = false }
            } else {
                withAnimation(Motion.card) { model.file.solitaire = fresh }
            }
            dealing = false
            model.save()
        }
    }

    private func lowRank(_ card: Card) -> Int {
        card.rank == .ace ? 1 : card.rank.rawValue
    }
}
