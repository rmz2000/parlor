import CoreHaptics
import SwiftUI

/// The haptic palette from DESIGN.md. In a black-and-white app, this is
/// where the richness comes from, so every event has its own feel.
///
/// Does nothing on devices without a haptic engine (like the simulator)
/// or when the player turns haptics off.
@MainActor
final class Haptics {
    static let shared = Haptics()

    @AppStorage("hapticsOn") var isOn = true

    private var engine: CHHapticEngine?
    private let supported = CHHapticEngine.capabilitiesForHardware().supportsHaptics

    private init() {}

    /// Scrolling through a list.
    func tick() { play([transient(at: 0, intensity: 0.4, sharpness: 0.7)]) }

    /// Opening a cell, dealing a card.
    func light() { play([transient(at: 0, intensity: 0.5, sharpness: 0.6)]) }

    /// Flipper, bumper, placing a flag.
    func rigid() { play([transient(at: 0, intensity: 0.8, sharpness: 0.9)]) }

    /// The ball hitting the Dynamic Island: a heavy tap and a small echo.
    func island() {
        play([transient(at: 0, intensity: 1, sharpness: 0.4),
              transient(at: 0.04, intensity: 0.35, sharpness: 0.8)])
    }

    /// The Mines cascade or chips being counted: one tick per step, fading.
    func cascade(steps: Int) {
        guard steps > 1 else { return light() }
        let count = min(steps, 24)
        play((0..<count).map { step in
            let fade = 1 - Float(step) / Float(count)
            return transient(at: Double(step) * Motion.stagger, intensity: 0.2 + 0.35 * fade, sharpness: 0.7)
        })
    }

    /// A win: three soft pulses rising, with the screen's inversion flash.
    func win() {
        play([transient(at: 0, intensity: 0.4, sharpness: 0.3),
              transient(at: 0.12, intensity: 0.6, sharpness: 0.4),
              transient(at: 0.26, intensity: 0.9, sharpness: 0.5)])
    }

    /// A loss: one heavy thud, then nothing.
    func loss() { play([transient(at: 0, intensity: 1, sharpness: 0.1)]) }

    // MARK: Engine

    private func transient(at time: TimeInterval, intensity: Float, sharpness: Float) -> CHHapticEvent {
        CHHapticEvent(eventType: .hapticTransient, parameters: [
            CHHapticEventParameter(parameterID: .hapticIntensity, value: intensity),
            CHHapticEventParameter(parameterID: .hapticSharpness, value: sharpness),
        ], relativeTime: time)
    }

    private func play(_ events: [CHHapticEvent]) {
        guard isOn, supported else { return }
        do {
            let engine = try readyEngine()
            let player = try engine.makePlayer(with: CHHapticPattern(events: events, parameters: []))
            try player.start(atTime: CHHapticTimeImmediate)
        } catch {
            self.engine = nil  // Rebuilt on the next event.
        }
    }

    private func readyEngine() throws -> CHHapticEngine {
        if let engine { return engine }
        let engine = try CHHapticEngine()
        engine.playsHapticsOnly = true
        engine.isAutoShutdownEnabled = true
        engine.resetHandler = { [weak self] in
            Task { @MainActor in self?.engine = nil }
        }
        try engine.start()
        self.engine = engine
        return engine
    }
}
