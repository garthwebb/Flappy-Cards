/// A small, fast, seedable random number generator (SplitMix64).
///
/// The engine stores its generator inside `Game`, so a game is fully
/// reproducible from its seed. That matters for the simulator and for tests.
/// It is not suitable for cryptography.
public struct SeededGenerator: RandomNumberGenerator, Hashable, Codable, Sendable {
    public private(set) var state: UInt64

    public init(seed: UInt64) {
        self.state = seed
    }

    /// Seeds from the system generator, for real games.
    public init() {
        var system = SystemRandomNumberGenerator()
        self.state = system.next()
    }

    public mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}
