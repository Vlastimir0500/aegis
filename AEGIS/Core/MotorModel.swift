import Foundation

/// Where a touch landed relative to the center of its intended target, in points.
public struct TouchOffset: Equatable, Codable, Sendable {
    public var dx: Double
    public var dy: Double
    public init(dx: Double, dy: Double) {
        self.dx = dx
        self.dy = dy
    }
}

/// Estimates how much room a person's touches need.
public struct MotorModel: Equatable, Codable, Sendable {
    /// Width covering ~96% of a normal distribution: 4.133 = sqrt(2·pi·e).
    public static let effectiveWidthFactor = (2 * Double.pi * exp(1)).squareRoot()
    /// Below this many touches, no change is ever proposed.
    public static let minimumTouches = 12
    /// Prior standard deviation in points, worth `priorWeight` touches.
    static let priorSD = 7.0
    static let priorWeight = 6.0

    /// Most recent touches only, so the estimate follows the person.
    public private(set) var touches: [TouchOffset] = []
    public static let window = 60

    public init() {}

    public mutating func record(_ t: TouchOffset) {
        guard t.dx.isFinite, t.dy.isFinite, hypot(t.dx, t.dy) < 200 else { return }
        touches.append(t)
        if touches.count > Self.window { touches.removeFirst(touches.count - Self.window) }
    }

    public struct Axis: Equatable, Sendable {
        /// Systematic offset, e.g. always landing a little low.
        public var bias: Double
        public var sd: Double
        /// Effective width We = 4.133·SD: spread only.
        public var effectiveWidth: Double { sd * MotorModel.effectiveWidthFactor }
        /// Target width that covers the same share of touches once the
        /// systematic offset is included. We alone ignores it.
        public var requiredWidth: Double { 2 * abs(bias) + effectiveWidth }
    }

    public func axis(_ path: KeyPath<TouchOffset, Double>) -> Axis {
        let x = touches.map { $0[keyPath: path] }
        guard !x.isEmpty else { return Axis(bias: 0, sd: Self.priorSD) }
        let n = Double(x.count)
        // Median and MAD, so that one stray palm touch does not resize the interface.
        let med = Self.median(x)
        let robust = 1.4826 * Self.median(x.map { abs($0 - med) })
        let variance = (Self.priorWeight * Self.priorSD * Self.priorSD + n * robust * robust) / (Self.priorWeight + n)
        return Axis(bias: med * n / (n + Self.priorWeight), sd: variance.squareRoot())
    }

    /// Smallest comfortable square target, or `nil` without enough evidence.
    public var recommendedTarget: Double? {
        guard touches.count >= Self.minimumTouches else { return nil }
        return max(axis(\.dx).requiredWidth, axis(\.dy).requiredWidth).clamped(to: 44...120)
    }

    static func median(_ v: [Double]) -> Double {
        let s = v.sorted()
        return s.count % 2 == 1 ? s[s.count / 2] : (s[s.count / 2 - 1] + s[s.count / 2]) / 2
    }
}

/// The sizes a person can choose. The choice is always theirs; measurement only
/// ever leads to a question.
public enum TargetSize: Double, Codable, CaseIterable, Comparable, Sendable {
    case standard = 60
    case large = 76
    case extraLarge = 92

    public static func < (a: Self, b: Self) -> Bool { a.rawValue < b.rawValue }

    /// Larger targets to suggest, if touches clearly outgrow the current ones.
    /// Never suggests shrinking, and never repeats a declined suggestion.
    public static func suggestion(from motor: MotorModel, current: TargetSize, declined: Set<TargetSize>) -> TargetSize? {
        guard let need = motor.recommendedTarget, need > current.rawValue + 4 else { return nil }
        let fit = allCases.first { $0.rawValue >= need } ?? .extraLarge
        return fit > current && !declined.contains(fit) ? fit : nil
    }
}

/// Fitts's law in MacKenzie's Shannon form, fitted by least squares.
public struct FittsModel: Equatable, Sendable {
    public var intercept: Double
    public var slope: Double
    public var r2: Double

    public static func difficulty(distance: Double, width: Double) -> Double {
        guard distance > 0, width > 0 else { return 0 }
        return log2(distance / width + 1)
    }

    /// `nil` when the data cannot identify a slope.
    public init?(difficulty x: [Double], time y: [Double]) {
        guard x.count == y.count, x.count >= 3, x.allSatisfy(\.isFinite), y.allSatisfy(\.isFinite) else { return nil }
        let n = Double(x.count)
        let mx = x.reduce(0, +) / n, my = y.reduce(0, +) / n
        let sxx = x.reduce(0) { $0 + ($1 - mx) * ($1 - mx) }
        guard sxx.isFinite, sxx > 1e-9 else { return nil }
        let sxy = zip(x, y).reduce(0) { $0 + ($1.0 - mx) * ($1.1 - my) }
        let syy = y.reduce(0) { $0 + ($1 - my) * ($1 - my) }
        guard sxy.isFinite, syy.isFinite else { return nil }
        slope = sxy / sxx
        intercept = my - slope * mx
        // Normalize before squaring so large, finite sums do not yield ∞/∞.
        let correlation = syy > 0 ? sxy / sxx.squareRoot() / syy.squareRoot() : 1
        guard slope.isFinite, intercept.isFinite, correlation.isFinite else { return nil }
        r2 = min(1, correlation * correlation)
    }

    public func time(distance: Double, width: Double) -> Double {
        intercept + slope * Self.difficulty(distance: distance, width: width)
    }
}
