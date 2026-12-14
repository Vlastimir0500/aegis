import Foundation

/// A controlled change to a fictional interface. The procedure stays the same;
/// its surface does not.
public struct Variation: Hashable, Codable, Sendable {
    public static let optionsPerFactor = 3
    /// Order and placement of controls.
    public var layout: Int
    /// Wording of controls ("Send", "Transfer", "Pay someone").
    public var wording: Int
    /// Order of interchangeable steps.
    public var flow: Int
    /// Brand name and color only.
    public var brand: Int

    public init(layout: Int = 0, wording: Int = 0, flow: Int = 0, brand: Int = 0) {
        self.layout = Self.wrap(layout)
        self.wording = Self.wrap(wording)
        self.flow = Self.wrap(flow)
        self.brand = Self.wrap(brand)
    }

    private static func wrap(_ v: Int) -> Int { ((v % optionsPerFactor) + optionsPerFactor) % optionsPerFactor }

    public static let first = Variation()

    public var key: String { "L\(layout)W\(wording)F\(flow)B\(brand)" }

    /// How different two variations are, 0–1. Brand counts least, because it
    /// changes nothing a person has to do.
    public func distance(to o: Variation) -> Double {
        (layout == o.layout ? 0 : 0.35) + (wording == o.wording ? 0 : 0.30)
            + (flow == o.flow ? 0 : 0.25) + (brand == o.brand ? 0 : 0.10)
    }

    public static let all: [Variation] = {
        let r = 0..<optionsPerFactor
        return r.flatMap { l in r.flatMap { w in r.flatMap { f in r.map { Variation(layout: l, wording: w, flow: f, brand: $0) } } } }
    }()

    /// Rotates controls so that the same control never keeps its slot when the
    /// layout factor changes. That guarantee is what makes a tap on the old
    /// place meaningful evidence of memorizing positions.
    public func arranged<T>(_ items: [T]) -> [T] {
        guard items.count > 1 else { return items }
        let k = layout % items.count
        return Array(items[k...] + items[..<k])
    }
}

public enum VariationPlanner {
    /// Repeats the practiced layout until it is reasonably secure, then picks an
    /// unseen variation whose difference grows with demonstrated understanding.
    public static func next(practiced: [Variation], practicedMastery: Double, understanding: Double, seed: UInt64) -> Variation {
        guard let latest = practiced.last else { return .first }
        guard practicedMastery >= 0.55 else { return latest }
        let seen = Set(practiced)
        let candidates = Variation.all.filter { !seen.contains($0) && $0.layout != latest.layout }
        let target = 0.45 + 0.55 * understanding.clamped(to: 0...1)
        func gap(_ v: Variation) -> Double {
            abs((practiced.map { v.distance(to: $0) }.min() ?? 1) - target)
        }
        guard let best = candidates.map(gap).min() else { return latest }
        var rng = SeededGenerator(seed: seed)
        return candidates.filter { gap($0) <= best + 1e-9 }.randomElement(using: &rng) ?? latest
    }
}
