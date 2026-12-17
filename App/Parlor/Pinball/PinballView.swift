import ParlorCore
import SpriteKit
import SwiftUI

/// Pinball fills the whole screen, status bar hidden, so the Dynamic
/// Island sits inside the table as its top bumper. The rest of the HUD
/// stays out of the way in the corners: Back top left, balls left as dots
/// top right, the score bottom right.
///
/// When the last ball drains, the score sits at the bottom for a moment,
/// then the table fades away and the final score takes the screen. The
/// table is paused underneath until Again.
struct PinballView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    let names: Namespace.ID
    let onBack: () -> Void

    @State private var state = PinballState()
    @State private var scene: PinballScene?
    /// The game is over and its result is on screen.
    @State private var showingSummary = false
    /// How the score compared with the best before this game.
    @State private var best: PersonalBest = .first
    @State private var flash = false

    var body: some View {
        GeometryReader { proxy in
            ZStack {
                if let scene, !showingSummary {
                    SpriteView(scene: scene, preferredFramesPerSecond: 120)
                        .ignoresSafeArea()
                        .transition(.handOff)
                }
                if showingSummary {
                    result
                        .transition(.handOff)
                } else {
                    overlay
                        .transition(.handOff)
                }
            }
            .onAppear { makeScene(proxy) }
        }
        .onChange(of: scenePhase) { _, phase in
            guard phase != .active, let scene else { return }
            scene.pause()
            keep(scene)
        }
        .background(Ink.ground)
        .inversionFlash(flash)
        .statusBarHidden(true)
        .persistentSystemOverlays(.hidden)
    }

    // MARK: Overlay

    private var overlay: some View {
        // Back and the first dot line up with the middle of the island.
        let line = max(scene.map { $0.cutout.frame.midY } ?? 30, 28)
        return ZStack {
            if state.paused {
                resumePrompt
            }
            if let scene, state.phase != .over, !state.paused {
                PinballCoach(state: state, cutout: scene.cutout.frame)
            }
            VStack {
                HStack(alignment: .top) {
                    Button(action: leave) {
                        Text("Back")
                            .frame(minWidth: 56, minHeight: 44, alignment: .leading)
                    }
                    .buttonStyle(WordButtonStyle(color: Ink.secondary))
                    .padding(.top, line - 22)
                    Spacer()
                    ballDots
                        .padding(.top, line - 8)
                        .padding(.trailing, 4)
                }
                Spacer()
                HStack {
                    Spacer()
                    Text(ParlorFormat.chips(state.score))
                        .font(Typeface.number(28))
                        .foregroundStyle(Ink.primary)
                        .contentTransition(.numericText(value: Double(state.score)))
                        .animation(Motion.number, value: state.score)
                        .accessibilityLabel("Score \(state.score)")
                        .opacity(state.awaitingStart ? 0 : 1)
                }
                .padding(.bottom, 28)
            }
            .padding(.horizontal, Space.margin + 4)
        }
        .ignoresSafeArea()
    }

    /// The whole table is the button, so the tap that resumes doesn't
    /// also fire a flipper.
    private var resumePrompt: some View {
        Button {
            Haptics.shared.light()
            Sounds.shared.play(.tap)
            scene?.resume()
        } label: {
            GeometryReader { area in
                Text("Tap to resume")
                    .font(Typeface.caption())
                    .foregroundStyle(Ink.secondary)
                    .position(x: area.size.width / 2, y: area.size.height * 0.7)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Resume")
    }

    private func leave() {
        if let scene {
            scene.pause()
            keep(scene)
        }
        onBack()
    }

    /// Saves the game as it stands, or clears it if there's nothing to keep.
    private func keep(_ scene: PinballScene) {
        model.file.pinball = scene.snapshot()
        model.save()
    }

    /// One dot per ball: white while you have it, grey once it's lost.
    private var ballDots: some View {
        let left = state.phase == .over ? 0 : state.balls - state.ball + 1
        return VStack(spacing: 9) {
            ForEach(0..<state.balls, id: \.self) { index in
                Circle()
                    .fill(index < left ? Ink.primary : Ink.tertiary)
                    .frame(width: 16, height: 16)
            }
        }
        .animation(Motion.interface, value: left)
        .allowsHitTesting(false)
        .accessibilityElement()
        .accessibilityLabel("\(left) of \(state.balls) balls left")
    }

    // MARK: The result

    /// The title bar the other games keep at the top, then the result.
    private var result: some View {
        let stats = model.file.stats.pinball
        var rows: [RunSummary.Row] = []
        if state.islandShots > 0 {
            rows.append(.init(label: "Island shots", value: "\(state.islandShots)"))
        }
        if stats.games > 1 {
            rows.append(.init(label: "Games", value: "\(stats.games)"))
        }
        return VStack(alignment: .leading, spacing: 0) {
            Text("Pinball")
                .font(Typeface.title())
                .foregroundStyle(Ink.primary)
                .padding(.top, Space.unit)
            ResultScreen(
                summary: RunSummary(
                    caption: "Game over",
                    headline: ParlorFormat.chips(state.score),
                    subline: subline(best: stats.bestScore),
                    sublineIsBright: best.isBright,
                    rows: rows
                ),
                onBack: onBack
            ) {
                AgainButton(action: again)
            }
        }
        .padding(.horizontal, Space.margin)
        .padding(.bottom, Space.unit)
    }

    /// What the score means. A zero is never called a best: it either
    /// points at the record to beat, or says how points are won.
    private func subline(best record: Int) -> String {
        if state.score == 0 {
            return record > 0 ? "Best \(ParlorFormat.chips(record))" : "Hit the island to score"
        }
        return best.words(first: "First game") { ParlorFormat.chips(Int($0)) }
    }

    // MARK: Scene

    private func makeScene(_ proxy: GeometryProxy) {
        guard scene == nil else { return }
        let insets = proxy.safeAreaInsets
        let size = CGSize(width: proxy.size.width,
                          height: proxy.size.height + insets.top + insets.bottom)
        let cutout = DeviceCutout.detect(topInset: insets.top, screenWidth: size.width)
        let record = model.file.stats.pinball
        let made = PinballScene(size: size, state: state, cutout: cutout,
                                resuming: model.file.pinball,
                                firstGame: record.games == 0,
                                neverScored: record.bestScore == 0)
        made.onGameOver = { finishGame() }
        scene = made
    }

    /// The last ball has drained: record the game, let the score sit,
    /// then hand over to the result.
    private func finishGame() {
        let stats = model.file.stats.pinball
        best = .score(state.score, previousBest: stats.games > 0 ? stats.bestScore : nil)
        model.file.stats.recordPinball(score: state.score, gameID: state.gameID)
        model.file.pinball = nil
        model.save()
        let gameID = state.gameID
        Task {
            try? await Task.sleep(for: Motion.resultPause(reduceMotion: reduceMotion))
            guard state.phase == .over, state.gameID == gameID else { return }
            scene?.isPaused = true
            withAnimation(Motion.handOff(reduceMotion: reduceMotion)) { showingSummary = true }
            if best.isBright {
                Haptics.shared.win()
                Sounds.shared.play(.win)
                flash = true
                withAnimation(.easeOut(duration: reduceMotion ? 0.4 : 0.24)) { flash = false }
            }
        }
    }

    private func again() {
        Haptics.shared.light()
        Sounds.shared.play(.tap)
        scene?.newGame()
        scene?.isPaused = false
        best = .first
        withAnimation(Motion.handOff(reduceMotion: reduceMotion)) { showingSummary = false }
    }
}
