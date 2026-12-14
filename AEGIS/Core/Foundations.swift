import Foundation

/// How much help was actually delivered before the person acted.
///
/// This is deliberately "delivered", not "planned": if someone acts before a
/// planned hint plays, they acted alone and the engine must say so.
public enum AssistanceLevel: Int, Codable, CaseIterable, Comparable, Sendable {
    case independent = 0
    case spoken = 1
    case highlight = 2
    case demonstration = 3

    public static func < (a: Self, b: Self) -> Bool { a.rawValue < b.rawValue }

    /// One step more help, saturating at a demonstration.
    public var more: Self { Self(rawValue: rawValue + 1) ?? .demonstration }
    /// One step less help, saturating at independence.
    public var less: Self { Self(rawValue: rawValue - 1) ?? .independent }
}

/// Cost of getting a step wrong in real life.
public enum Stakes: String, Codable, Sendable {
    case ordinary
    /// Moves money, or reveals a code or password.
    case high
}

/// A small, fully specified generator (SplitMix64) so every rehearsal variation
/// and every benchmark run can be reproduced from its seed on any platform.
public struct SeededGenerator: RandomNumberGenerator, Sendable {
    private var state: UInt64

    public init(seed: UInt64) { state = seed }

    public mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }

    /// Uniform in [0, 1).
    public mutating func unit() -> Double { Double(next() >> 11) * 0x1p-53 }

    /// Normal deviate by Box–Muller.
    public mutating func normal(mean: Double = 0, sd: Double = 1) -> Double {
        let u = max(unit(), 1e-300)
        return mean + sd * (-2 * Foundation.log(u)).squareRoot() * cos(2 * .pi * unit())
    }
}

extension Double {
    /// Clamps to a range, mapping NaN to the lower bound so that a numerical
    /// fault can never surface as high confidence.
    func clamped(to range: ClosedRange<Double>) -> Double {
        isNaN ? range.lowerBound : Swift.min(Swift.max(self, range.lowerBound), range.upperBound)
    }
}
