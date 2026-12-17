import SwiftUI

/// The one confirmation in Parlor, for the few taps that can't be taken
/// back: a sentence and two words, in place of the controls it guards.
struct ConfirmRow: View {
    let message: String
    let confirm: String
    let onConfirm: () -> Void
    let onCancel: () -> Void

    init(message: String, confirm: String, onConfirm: @escaping () -> Void, cancel: @escaping () -> Void) {
        self.message = message
        self.confirm = confirm
        self.onConfirm = onConfirm
        self.onCancel = cancel
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Space.unit * 2) {
            Text(message)
                .font(Typeface.caption())
                .foregroundStyle(Ink.primary)
                .fixedSize(horizontal: false, vertical: true)
            HStack {
                Button("Cancel") {
                    Haptics.shared.tick()
                    Sounds.shared.play(.tap)
                    onCancel()
                }
                .buttonStyle(WordButtonStyle(color: Ink.secondary, font: Typeface.title()))
                Spacer()
                Button(confirm) {
                    Haptics.shared.rigid()
                    Sounds.shared.play(.tap)
                    onConfirm()
                }
                .buttonStyle(WordButtonStyle(font: Typeface.title()))
            }
            .frame(minHeight: 44)
        }
        .transition(.opacity)
    }
}
