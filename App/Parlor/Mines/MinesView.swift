import ParlorCore
import SwiftUI

/// Mines: three zones, as in DESIGN.md. Title and timer on top, the board
/// in the middle, and every control at the bottom within thumb reach.
///
/// When a board ends, it stays in view for a moment (the cleared board,
/// or every mine), then gives way to the result: the time for a win, how
/// much was cleared for a loss.
struct MinesView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    let names: Namespace.ID
    let onBack: () -> Void

    @AppStorage("minesShowingDaily") private var showingDaily = false
    /// Set the first time a flag is placed, after which "Hold to flag" never shows.
    @AppStorage("minesFlagLearned") private var flagLearned = false
    /// How long each cell waits before appearing, for the cascade.
    @State private var revealDelays: [Int: Double] = [:]
    /// The one-frame inversion that marks a win.
    @State private var flash = false
    /// Shown under the board when a game ends.
    @State private var message: String?
    /// True while a board is being generated off the main thread.
    @State private var isGenerating = false
    /// New was tapped on a board in progress, and is waiting to be confirmed.
    @State private var confirmingNew = false
    /// Off for a moment after the screen opens, so the tap that opened
    /// Mines can't land on the board.
    @State private var acceptsInput = false
    /// The board is over and its result is on screen.
    @State private var showingSummary = false
    /// How a win compared with the best time before it. Set when the win
    /// happens; worked out from the record when coming back to one.
    @State private var best: PersonalBest?

    /// The board on screen. Nil only while today's daily is being prepared.
    private var currentGame: MinesGame? {
        showingDaily ? model.file.dailyMines : model.file.mines
    }

    private var game: MinesGame {
        currentGame ?? MinesGame(difficulty: model.file.minesDifficulty, seed: 0)
    }

    private func setGame(_ game: MinesGame) {
        if showingDaily { model.file.dailyMines = game } else { model.file.mines = game }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header
                .padding(.top, Space.unit)
            if showingSummary {
                result
                    .transition(.handOff)
            } else {
                table
                    .transition(.handOff)
            }
        }
        .padding(.horizontal, Space.margin)
        .padding(.bottom, Space.unit)
        .inversionFlash(flash)
        .onAppear {
            prepare()
            Task {
                try? await Task.sleep(for: .milliseconds(350))
                acceptsInput = true
            }
        }
        .task { await prepareDaily() }
        // Only the board you're looking at has its clock running.
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { runVisibleClock() }
        }
        .onChange(of: showingDaily) { runVisibleClock() }
        .onDisappear {
            model.file.mines?.pause()
            model.file.dailyMines?.pause()
        }
    }

    private func runVisibleClock() {
        if showingDaily {
            model.file.mines?.pause()
            model.file.dailyMines?.resume()
        } else {
            model.file.dailyMines?.pause()
            model.file.mines?.resume()
        }
    }

    // MARK: Zones

    private var table: some View {
        VStack(alignment: .leading, spacing: 0) {
            Spacer(minLength: Space.unit * 2)
            Group {
                if currentGame != nil {
                    MinesBoard(game: game, delays: revealDelays, onOpen: open, onFlag: flag)
                } else {
                    Color.clear
                }
            }
            .frame(maxWidth: .infinity)
            Spacer(minLength: Space.unit * 2)
            status
            // Always as tall as the taller of the controls and the
            // confirmation that replaces them, so the board never moves
            // under a finger when one gives way to the other.
            ZStack(alignment: .bottomLeading) {
                controls.hidden()
                newGameConfirmation.hidden()
                if confirmingNew {
                    newGameConfirmation
                } else {
                    controls
                }
            }
            .padding(.top, Space.unit * 2)
        }
    }

    private var controls: some View {
        VStack(alignment: .leading, spacing: Space.unit * 2) {
            modes
            actions
        }
    }

    private var newGameConfirmation: some View {
        ConfirmRow(message: "Starting a new game will discard this one.", confirm: "New game") {
            confirmingNew = false
            newGame()
        } cancel: {
            withAnimation(Motion.interface) { confirmingNew = false }
        }
    }

    private var header: some View {
        HStack(alignment: .firstTextBaseline) {
            Text("Mines")
                .font(Typeface.title())
                .matchedGeometryEffect(id: GameKind.mines.id, in: names, isSource: false)
            if showingDaily, let id = game.dailyID {
                Text("Daily · \(shortDate(id))")
                    .font(Typeface.caption())
                    .foregroundStyle(Ink.secondary)
            }
            Spacer()
            if !showingSummary {
                TimelineView(.periodic(from: .now, by: 1)) { context in
                    Text(ParlorFormat.duration(game.elapsed(at: context.date)))
                        .font(Typeface.score())
                        .contentTransition(.numericText())
                        .animation(Motion.number, value: Int(game.elapsed(at: context.date)))
                }
                .transition(.opacity)
            }
        }
        .foregroundStyle(Ink.primary)
    }

    /// Only during a first game, until a flag has been placed.
    private var showsFlagHint: Bool {
        !flagLearned && game.status == .playing
            && MinesDifficulty.allCases.allSatisfy { model.file.stats.mines($0).played == 0 }
    }

    private var status: some View {
        HStack(alignment: .firstTextBaseline) {
            VStack(alignment: .leading, spacing: 4) {
                Text(message ?? "\(game.minesLeft) left")
                    .font(Typeface.number(13))
                    .foregroundStyle(message == nil ? Ink.secondary : Ink.primary)
                    .contentTransition(.numericText())
                    .animation(Motion.number, value: game.minesLeft)
                // This line keeps its height when it has nothing to say.
                ZStack(alignment: .topLeading) {
                    Text("Red is the mine you hit. The dots are the rest.")
                        .hidden()
                    if isInspectingLoss {
                        Text("Red is the mine you hit. The dots are the rest.")
                    } else if showingDaily, game.status == .ready, currentGame != nil {
                        Text("Start on the circle")
                    } else if showsFlagHint {
                        Text("Hold to flag")
                            .transition(.opacity)
                    }
                }
                .font(Typeface.caption())
                .foregroundStyle(Ink.secondary)
            }
            .animation(Motion.interface, value: showsFlagHint)
            Spacer()
            if game.isFinished, showingDaily, let text = DailyShare.text(for: game) {
                ShareLink(item: text) {
                    Text("Share").font(Typeface.caption()).tapTarget()
                }
                .foregroundStyle(Ink.primary)
            }
        }
    }

    /// Easy, Medium, Hard and Daily as words; the current one in full white.
    /// On one line, or on two when large text won't fit on one.
    private var modes: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: Space.unit * 3) {
                ForEach(MinesDifficulty.allCases, id: \.self) { modeButton($0) }
                dailyButton
                Spacer(minLength: 0)
            }
            VStack(alignment: .leading, spacing: Space.unit) {
                HStack(spacing: Space.unit * 3) {
                    modeButton(.easy)
                    modeButton(.medium)
                    Spacer(minLength: 0)
                }
                HStack(spacing: Space.unit * 3) {
                    modeButton(.hard)
                    dailyButton
                    Spacer(minLength: 0)
                }
            }
        }
        .tapReach(.up)
    }

    private func modeButton(_ difficulty: MinesDifficulty) -> some View {
        let selected = !showingDaily && model.file.minesDifficulty == difficulty
        return Button(difficulty.rawValue.capitalized) { choose(difficulty) }
            .buttonStyle(WordButtonStyle(color: selected ? Ink.primary : Ink.secondary))
    }

    private var dailyButton: some View {
        Button("Daily") { chooseDaily() }
            .buttonStyle(WordButtonStyle(color: showingDaily ? Ink.primary : Ink.secondary))
    }

    /// A lost board stays up until the player asks for the result, so they
    /// can see what happened.
    private var isInspectingLoss: Bool {
        if case .lost = game.status, currentGame != nil { return !showingSummary }
        return false
    }

    private var actions: some View {
        HStack {
            Button("Back", action: onBack)
                .buttonStyle(WordButtonStyle(color: Ink.secondary))
            Spacer()
            // Holds the row at the height of New, which isn't always there.
            Text(" ").font(Typeface.title()).hidden()
            if isInspectingLoss {
                Button("See result") {
                    Haptics.shared.light()
                    Sounds.shared.play(.tap)
                    withAnimation(Motion.handOff(reduceMotion: reduceMotion)) { showingSummary = true }
                }
                .buttonStyle(WordButtonStyle(font: Typeface.title()))
            } else if !showingDaily && game.status != .ready {
                Button(game.isFinished ? "Again" : "New") {
                    if game.status == .playing {
                        withAnimation(Motion.interface) { confirmingNew = true }
                    } else {
                        newGame()
                    }
                }
                    .buttonStyle(WordButtonStyle(font: Typeface.title()))
            }
        }
        .tapReach(.down)
    }

    // MARK: The result

    private var result: some View {
        ResultScreen(summary: summary, onBack: onBack) {
            modes
        } primary: {
            if showingDaily {
                if let text = DailyShare.text(for: game) {
                    ShareLink(item: text) {
                        Text("Share").font(Typeface.title()).tapTarget()
                    }
                    .foregroundStyle(Ink.primary)
                }
            } else {
                AgainButton(action: newGame)
            }
        }
    }

    /// A win leads with the time; a loss with how much of the board was
    /// cleared. The daily ends by saying you're done: no streak, nothing
    /// to keep up.
    private var summary: RunSummary {
        let stats = model.file.stats
        let time = game.elapsed(at: game.finishedAt ?? Date())
        let won = game.status == .won
        // Width first, as the board is seen.
        let board = "\(game.grid.columns) × \(game.grid.rows) · \(game.mineCount) mines"
        let name = showingDaily ? game.dailyID.map { "Daily · \(shortDate($0))" } ?? "Daily"
            : game.difficulty.map { $0.rawValue.capitalized } ?? "Custom"

        var rows: [RunSummary.Row] = [.init(label: "Board", value: board)]
        if showingDaily {
            rows.append(.init(label: "Next board", value: "Tomorrow"))
        } else if let difficulty = game.difficulty {
            let record = stats.mines(difficulty)
            if !won, let bestTime = record.bestTime {
                rows.append(.init(label: "Best time", value: ParlorFormat.duration(bestTime)))
            }
            rows.append(.init(label: "Won", value: "\(record.won) of \(record.played)"))
        }

        if won {
            let comparison = best ?? .first
            let subline = showingDaily ? "Done for today."
                : comparison.words(first: "First clear") { ParlorFormat.duration($0) }
            return RunSummary(caption: "Cleared · \(name)",
                              headline: ParlorFormat.duration(time),
                              subline: subline,
                              sublineIsBright: showingDaily || comparison.isBright || comparison == .first,
                              rows: rows)
        }
        let cleared = Int((game.clearedFraction * 100).rounded(.down))
        return RunSummary(caption: "Mine hit · \(name)",
                          headline: "\(cleared)%",
                          subline: showingDaily ? "cleared. Done for today."
                              : "cleared in \(ParlorFormat.duration(time))",
                          rows: rows)
    }

    /// Lets the finished board sit for a moment, then shows the result,
    /// unless another board has been started in the meantime.
    private func showSummary(after extra: Double, for finished: MinesGame) {
        Task {
            try? await Task.sleep(for: .seconds(extra))
            try? await Task.sleep(for: Motion.resultPause(reduceMotion: reduceMotion))
            guard let current = currentGame, current.isFinished,
                  current.seed == finished.seed, current.startedAt == finished.startedAt
            else { return }
            withAnimation(Motion.handOff(reduceMotion: reduceMotion)) { showingSummary = true }
        }
    }

    /// For a win seen again later: the best time now on record.
    private func comparison(for game: MinesGame) -> PersonalBest? {
        guard game.status == .won, game.dailyID == nil, let difficulty = game.difficulty else { return nil }
        let time = game.elapsed(at: game.finishedAt ?? Date())
        return .time(time, previousBest: model.file.stats.mines(difficulty).bestTime)
    }

    // MARK: Playing

    private func open(_ position: Position) {
        guard acceptsInput, !isGenerating, !confirmingNew, currentGame != nil else { return }
        if game.status == .ready && !game.isMinesPlaced {
            // The first tap places the mines, which for a no-guess board
            // can take a moment: do it off the main thread.
            isGenerating = true
            let start = game
            let now = Date()
            Task {
                let (next, result) = await Task.detached(priority: .userInitiated) {
                    var board = start
                    let result = board.open(position, at: now)
                    return (board, result)
                }.value
                isGenerating = false
                apply(next, result)
            }
            return
        }
        var next = game
        let result = next.open(position)
        apply(next, result)
    }

    private func apply(_ next: MinesGame, _ result: MinesGame.MoveResult) {
        guard !result.isEmpty else { return }

        var delays: [Int: Double] = [:]
        for (step, wave) in result.waves.enumerated() {
            for cell in wave {
                delays[next.grid.index(of: cell)] = reduceMotion ? 0 : Double(step) * Motion.stagger
            }
        }
        revealDelays = delays
        let bestBefore = next.difficulty.flatMap { model.file.stats.mines($0).bestTime }
        setGame(next)

        switch result.outcome {
        case .continuing:
            Haptics.shared.cascade(steps: result.waves.count)
            Sounds.shared.cascade(waves: result.waves.count)
        case .won:
            Haptics.shared.cascade(steps: result.waves.count)
            Sounds.shared.cascade(waves: result.waves.count)
            let time = next.elapsed(at: next.finishedAt ?? Date())
            best = showingDaily ? nil : .time(time, previousBest: bestBefore)
            finish(next)
            message = best.map { $0 == .first || $0.isBright ? "New best." : "You win." } ?? "You win."
            let cascade = Double(result.waves.count) * Motion.stagger
            celebrate(after: cascade)
            showSummary(after: cascade, for: next)
        case .lost:
            Haptics.shared.loss()
            Sounds.shared.play(.mine)
            best = nil
            finish(next)
            message = "Lost."
        }
    }

    private func flag(_ position: Position) {
        guard acceptsInput, !isGenerating else { return }
        var next = game
        guard next.toggleFlag(position) else { return }
        Haptics.shared.rigid()
        Sounds.shared.play(.flag)
        flagLearned = true
        revealDelays = [:]
        setGame(next)
    }

    private func finish(_ game: MinesGame) {
        model.file.stats.recordMines(game)
        model.save()
    }

    private func celebrate(after delay: Double) {
        Task {
            try? await Task.sleep(for: .seconds(delay))
            Haptics.shared.win()
            Sounds.shared.play(.win)
            flash = true
            withAnimation(.easeOut(duration: reduceMotion ? 0.4 : 0.24)) { flash = false }
        }
    }

    // MARK: Choosing games

    private func prepare() {
        if model.file.mines == nil {
            model.file.mines = MinesGame(difficulty: model.file.minesDifficulty, noGuess: true)
        }
        runVisibleClock()
        message = endMessage(for: game)
        if let finished = currentGame, finished.isFinished {
            // In case the app closed between the end and saving it.
            // Recording the same game twice counts it once.
            model.file.stats.recordMines(finished)
        }
        best = comparison(for: game)
        showingSummary = currentGame?.isFinished == true
    }

    /// Builds today's board in the background if it isn't ready yet.
    private func prepareDaily() async {
        let now = Date()
        guard model.file.dailyMines?.dailyID != MinesGame.dailyID(for: now) else { return }
        // Yesterday's board left unfinished counts as missed.
        if let old = model.file.dailyMines, old.status == .playing {
            model.file.stats.recordMines(old)
        }
        let today = await Task.detached(priority: .userInitiated) { MinesGame.daily(for: now) }.value
        withAnimation(Motion.interface) {
            model.file.dailyMines = today
        }
        if showingDaily {
            message = endMessage(for: today)
            withAnimation(Motion.handOff(reduceMotion: reduceMotion)) { showingSummary = today.isFinished }
        }
    }

    private func choose(_ difficulty: MinesDifficulty) {
        // A board still being generated belongs to the difficulty it was started on.
        guard !isGenerating else { return }
        Haptics.shared.tick()
        Sounds.shared.play(.tap)
        withAnimation(Motion.interface) {
            showingDaily = false
            if difficulty != model.file.minesDifficulty {
                revealDelays = [:]
                model.file.switchMines(to: difficulty)
                model.save()
            } else if game.isFinished {
                newGame()
            }
            message = endMessage(for: game)
        }
        runVisibleClock()
        best = comparison(for: game)
        withAnimation(Motion.handOff(reduceMotion: reduceMotion)) { showingSummary = game.isFinished }
    }

    private func chooseDaily() {
        guard !isGenerating else { return }
        Haptics.shared.tick()
        Sounds.shared.play(.tap)
        withAnimation(Motion.interface) {
            showingDaily = true
            revealDelays = [:]
            message = endMessage(for: game)
        }
        best = nil
        withAnimation(Motion.handOff(reduceMotion: reduceMotion)) {
            showingSummary = currentGame?.isFinished == true
        }
    }

    /// Starts a fresh board. One left mid-game counts as a loss.
    private func newGame() {
        if let current = model.file.mines, current.status == .playing {
            model.file.stats.recordMines(current)
        }
        revealDelays = [:]
        message = nil
        best = nil
        model.file.mines = MinesGame(difficulty: model.file.minesDifficulty, noGuess: true)
        model.save()
        if showingSummary {
            Haptics.shared.light()
            Sounds.shared.play(.tap)
            withAnimation(Motion.handOff(reduceMotion: reduceMotion)) { showingSummary = false }
        }
    }

    private func endMessage(for game: MinesGame) -> String? {
        switch game.status {
        case .won: "You win."
        case .lost: "Lost."
        case .ready, .playing: nil
        }
    }

    private func shortDate(_ id: String) -> String {
        let parts = id.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3,
              let date = Calendar.current.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2]))
        else { return id }
        return date.formatted(.dateTime.month(.abbreviated).day())
    }
}
