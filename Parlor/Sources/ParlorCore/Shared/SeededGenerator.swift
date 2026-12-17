/// A small, fully deterministic random number generator (SplitMix64).
///
/// The standard library's shuffling and random-range helpers are not
/// guaranteed to give the same results across OS versions, so anything that
/// must be identical for every player (like the daily Mines board) uses this
/// generator and its own `nextInt(upperBound:)` and `shuffle(_:)` instead.
public struct SeededGenerator: RandomNumberGenerator, Codable, Sendable {
    private var state: UInt64

    public init(seed: UInt64) {
        state = seed
    }

    public mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }

    /// An unbiased integer in `0..<upperBound`.
    public mutating func nextInt(upperBound: Int) -> Int {
        precondition(upperBound > 0, "upperBound must be positive")
        let bound = UInt64(upperBound)
        // Reject the first (2^64 mod bound) values so every result is equally likely.
        let threshold = (0 &- bound) % bound
        while true {
            let value = next()
            if value >= threshold {
                return Int(value % bound)
            }
        }
    }

    /// Fisher–Yates shuffle that only depends on this generator.
    public mutating func shuffle<T>(_ array: inout [T]) {
        guard array.count > 1 else { return }
        for i in stride(from: array.count - 1, to: 0, by: -1) {
            array.swapAt(i, nextInt(upperBound: i + 1))
        }
    }

    /// A seed derived from a string with FNV-1a, which is stable across
    /// launches and devices (unlike Swift's `Hasher`, which is randomised).
    public static func stableSeed(_ text: String) -> UInt64 {
        var hash: UInt64 = 0xCBF2_9CE4_8422_2325
        for byte in text.utf8 {
            hash ^= UInt64(byte)
            hash &*= 0x0000_0100_0000_01B3
        }
        return hash
    }
}
