// Stand-ins for the parts of the app that BlackjackView talks to but that
// have nothing to do with layout: saving, sound and haptics.
import Observation
import ParlorCore

enum GameKind: String {
    case blackjack
    var id: String { rawValue }
}

@MainActor @Observable
final class AppModel {
    var file = SaveFile()
    func save() {}
}

@MainActor final class Haptics {
    static let shared = Haptics()
    func tick() {}
    func light() {}
    func rigid() {}
    func win() {}
    func loss() {}
}

enum SoundEffect { case tap, chips, card, flip, win }

@MainActor final class Sounds {
    static let shared = Sounds()
    func play(_ effect: SoundEffect) {}
}
