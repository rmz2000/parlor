import SwiftUI

@main
struct ParlorApp: App {
    @State private var model = AppModel()
    @Environment(\.scenePhase) private var scenePhase

    init() {
        Typeface.registerFonts()
        Sounds.shared.prepare()
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(model)
                .preferredColorScheme(.dark)
        }
        .onChange(of: scenePhase) { _, phase in
            if phase != .active {
                model.file.pauseClocks()
                model.save()
            }
        }
    }
}

/// The launcher, and the game opened from it. The game's name moves from
/// the list into the game's title bar: one continuous motion instead of a
/// screen transition.
struct RootView: View {
    @State private var open: GameKind?
    @Namespace private var names
    @Environment(AppModel.self) private var model
    /// Mines has two ways in: its own row, and Today.
    @AppStorage("minesShowingDaily") private var minesShowingDaily = false

    var body: some View {
        ZStack {
            Ink.ground.ignoresSafeArea()
            switch open {
            case nil:
                LauncherView(names: names) { game in
                    if game == .mines { minesShowingDaily = false }
                    model.prepareToOpen(game)
                    withAnimation(Motion.interface) { open = game }
                } onOpenToday: {
                    minesShowingDaily = true
                    withAnimation(Motion.interface) { open = .mines }
                }
                .transition(.opacity)
            case .mines:
                MinesView(names: names) {
                    withAnimation(Motion.interface) { open = nil }
                }
                .transition(.opacity)
            case .blackjack:
                BlackjackView(names: names) {
                    withAnimation(Motion.interface) { open = nil }
                }
                .transition(.opacity)
            case .poker:
                PokerView(names: names) {
                    withAnimation(Motion.interface) { open = nil }
                }
                .transition(.opacity)
            case .solitaire:
                SolitaireView(names: names) {
                    withAnimation(Motion.interface) { open = nil }
                }
                .transition(.opacity)
            case .pinball:
                PinballView(names: names) {
                    withAnimation(Motion.interface) { open = nil }
                }
                .transition(.opacity)
            }
        }
    }
}
