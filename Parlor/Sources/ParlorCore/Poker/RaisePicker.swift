/// The bet and raise sizes in Poker. Picking a size and putting the chips
/// in are separate taps, so touching a size can't spend anything.
public struct RaisePicker: Equatable, Sendable {
    /// Whether the sizes are on screen.
    public private(set) var isOpen = false
    /// The picked size: the total to bet or raise to. Nil until one is tapped.
    public private(set) var selected: Int?

    public init() {}

    /// A tap on a size. Picks it, or unpicks it if it was already picked.
    public mutating func tapSize(_ amount: Int) {
        guard isOpen else { return }
        selected = selected == amount ? nil : amount
    }

    /// A tap on Bet or Raise. Returns the amount to place if a size is
    /// picked. Otherwise the tap only opens or closes the sizes.
    public mutating func tapRaise() -> Int? {
        if let amount = selected {
            close()
            return amount
        }
        isOpen.toggle()
        return nil
    }

    public mutating func close() {
        isOpen = false
        selected = nil
    }
}
