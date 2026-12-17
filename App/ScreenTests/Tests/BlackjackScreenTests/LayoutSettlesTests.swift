import CoreText
import Darwin
import ParlorCore
import SwiftUI
import XCTest

@testable import BlackjackScreen

/// Regression tests for the Blackjack freeze: a width measurement that fed
/// back into the view it measured, so layout re-ran forever at 100% CPU.
///
/// The unit tests in ParlorCore can't see this, because nothing is wrong
/// with the game state. These put the real screen in a window and check
/// that, once it has appeared, it goes quiet.
@MainActor
final class LayoutSettlesTests: XCTestCase {
    override func setUp() {
        // The real fonts: text metrics are part of the layout under test.
        let fonts = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().appendingPathComponent("Parlor/Fonts")
        for name in ["Geist-Regular", "Geist-Medium", "GeistMono-Regular", "GeistMono-Medium"] {
            CTFontManagerRegisterFontsForURL(fonts.appendingPathComponent("\(name).ttf") as CFURL, .process, nil)
        }
    }

    func testBettingScreenSettles() {
        assertSettles(BlackjackGame(seed: 1))
    }

    func testRestoredHandInProgressSettles() throws {
        assertSettles(try dealtHand())
    }

    func testRestoredFinishedHandSettles() throws {
        var game = try dealtHand()
        _ = try game.stand()
        XCTAssertEqual(game.phase, .settled)
        assertSettles(game)
    }

    /// The first deal that leaves the player with a decision to make.
    private func dealtHand() throws -> BlackjackGame {
        for seed in UInt64(1)... {
            var game = BlackjackGame(seed: seed)
            _ = try game.deal(bet: 10)
            if game.phase == .playerTurn { return game }
        }
        fatalError()
    }

    private func assertSettles(_ game: BlackjackGame, file: StaticString = #filePath, line: UInt = #line) {
        let model = AppModel()
        model.file.blackjack = game

        // A layout loop can keep the main thread from ever coming back, so
        // the hard stop has to come from another thread.
        let finished = DispatchSemaphore(value: 0)
        Thread.detachNewThread {
            if finished.wait(timeout: .now() + 30) == .timedOut {
                fatalError("Blackjack froze: the main thread never came back from layout")
            }
        }
        defer { finished.signal() }

        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 402, height: 874))
        let host = UIHostingController(rootView: Screen().environment(model).preferredColorScheme(.dark))
        // An iPhone's status bar and home indicator.
        host.additionalSafeAreaInsets = UIEdgeInsets(top: 62, left: 0, bottom: 34, right: 0)
        window.rootViewController = host
        window.makeKeyAndVisible()
        defer {
            window.isHidden = true
            window.rootViewController = nil
        }

        // Let it appear and finish its entrance animations.
        RunLoop.main.run(until: Date(timeIntervalSinceNow: 3))

        // Nothing is happening now. A settled screen uses almost no CPU;
        // a looping one uses all of it.
        let before = clock_gettime_nsec_np(CLOCK_THREAD_CPUTIME_ID)
        RunLoop.main.run(until: Date(timeIntervalSinceNow: 3))
        let busy = Double(clock_gettime_nsec_np(CLOCK_THREAD_CPUTIME_ID) - before) / 1e9
        XCTAssertLessThan(busy, 1.0, "Layout is still running on an idle screen: \(busy) s of CPU in 3 s",
                          file: file, line: line)
    }

    /// Blackjack opened the way the app opens it: an animated switch from
    /// the launcher, with the title moving into place.
    private struct Screen: View {
        @Namespace private var names
        @State private var open = false
        var body: some View {
            ZStack {
                Ink.ground.ignoresSafeArea()
                if open {
                    BlackjackView(names: names, onBack: {}).transition(.opacity)
                } else {
                    Text("Blackjack").font(Typeface.display())
                        .matchedGeometryEffect(id: GameKind.blackjack.id, in: names, isSource: true)
                        .transition(.opacity)
                }
            }
            .task {
                try? await Task.sleep(for: .milliseconds(500))
                withAnimation(Motion.interface) { open = true }
            }
        }
    }
}
