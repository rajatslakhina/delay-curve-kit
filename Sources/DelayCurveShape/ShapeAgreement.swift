import DelayCurveKit
import DelayShapeKit
import Foundation

/// A fitted parametric shape held against the empirical curve, tick by tick.
///
/// The two packages answer the same question with opposite trade-offs, and this type exists to
/// price the trade rather than to argue it. `DelayShapeKit` fits a family: two or three parameters,
/// a total function, an answer at every time whether or not anything was observed there.
/// `DelayCurveKit` fits nothing: one step per tick a label arrived in, and no answer at all past the
/// last observation.
///
/// Inside the support both are estimates of the same curve and can be compared directly, which is
/// what `maxDivergence` reports. Outside it they are not comparable, because only one of them is
/// still speaking — and that asymmetry, printed rather than described, is the clearest statement of
/// what a family buys and what it costs.
public struct ShapeAgreement: Sendable, Hashable {
    /// Largest absolute gap between the family and the curve at any tick inside the support.
    public let maxDivergence: Double

    /// The tick the largest gap happens at.
    public let divergenceTick: Int

    /// Mean absolute gap across every tick inside the support.
    public let meanDivergence: Double

    /// The last tick the curve says anything about.
    public let supportLimit: Int

    /// Whether the curve reaches zero inside its support. When it does not, everything past
    /// `supportLimit` is the family talking alone.
    public let curveIsProper: Bool

    public init(
        maxDivergence: Double,
        divergenceTick: Int,
        meanDivergence: Double,
        supportLimit: Int,
        curveIsProper: Bool
    ) {
        self.maxDivergence = maxDivergence
        self.divergenceTick = divergenceTick
        self.meanDivergence = meanDivergence
        self.supportLimit = supportLimit
        self.curveIsProper = curveIsProper
    }

    /// Compare `shape` against `curve` at every tick from 1 to the curve's support limit.
    public static func between(shape: DelayShape, curve: SurvivalCurve) -> ShapeAgreement {
        // `survival(at:)` is non-nil for every tick at or inside the support, so this collects one
        // gap per tick and the optional path belongs to `Optional.map` rather than to a branch here
        // that no input could take.
        let gaps: [(tick: Int, gap: Double)] = (1...max(1, curve.supportLimit)).compactMap { tick in
            curve.survival(at: tick).map { (tick, abs($0 - shape.survival(after: Double(tick)))) }
        }
        let widest = gaps.max { $0.gap < $1.gap }
        let total = gaps.reduce(0.0) { $0 + $1.gap }
        return ShapeAgreement(
            maxDivergence: widest?.gap ?? 0,
            divergenceTick: widest?.tick ?? 1,
            meanDivergence: gaps.isEmpty ? 0 : total / Double(gaps.count),
            supportLimit: curve.supportLimit,
            curveIsProper: curve.isProper
        )
    }

    public var summary: String {
        "max gap \(formatted(maxDivergence)) at t\(divergenceTick), mean \(formatted(meanDivergence))"
    }

    private func formatted(_ value: Double) -> String {
        String(format: "%.4f", value)
    }
}

/// One tick past the edge of the data, with both packages' answers side by side.
public struct ExtrapolatedTick: Sendable, Hashable {
    public let tick: Int

    /// What the family says. Always a number: a formula is total.
    public let family: Double

    /// What the curve says. `nil` wherever the curve stopped above zero, which is the common case
    /// on any panel read before everything has reported.
    public let curve: Double?

    public init(tick: Int, family: Double, curve: Double?) {
        self.tick = tick
        self.family = family
        self.curve = curve
    }

    /// True where the family is answering a question the data does not contain.
    public var familyAloneHere: Bool {
        curve == nil
    }
}

extension ShapeAgreement {
    /// The two packages' answers from `from` to `to`, spanning the support boundary.
    public static func extrapolation(
        shape: DelayShape,
        curve: SurvivalCurve,
        from: Int,
        to: Int
    ) -> [ExtrapolatedTick] {
        stride(from: from, through: to, by: 1).map { tick in
            ExtrapolatedTick(
                tick: tick,
                family: shape.survival(after: Double(tick)),
                curve: curve.survival(at: tick)
            )
        }
    }
}
