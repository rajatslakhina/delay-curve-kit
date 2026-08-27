import Foundation

/// A product-limit estimate of the share of requests still waiting, as a function of how long they
/// have been waiting.
///
/// A step function, defined on the tick lattice, with a hard right edge. The edge is the point of
/// the whole type: `survival(at:)` returns an optional, and it returns `nil` past the last thing
/// anybody observed unless every request has reported. A parametric family answers that question
/// with a number because a family is a formula and formulas are total. This is not, and the
/// difference is information rather than capability.
public struct SurvivalCurve: Sendable, Hashable {
    /// One entry per tick in which at least one label arrived, ascending. Ticks in which only
    /// censoring happened move the risk set but do not move survival, so they are not steps.
    public let points: [SurvivalPoint]

    /// The last tick anything was observed at, event or wait.
    public let supportLimit: Int

    /// Whether survival reaches zero inside the support.
    ///
    /// True when the last observation was a label arriving, which means every request reported and
    /// the curve is a complete distribution. False when the last observation was a request still
    /// waiting, which means the curve stops partway down and the rest of the mass is at some time
    /// the data does not contain.
    public let isProper: Bool

    /// Requests in the sample.
    public let sampleSize: Int

    /// Labels that came back.
    public let eventCount: Int

    public init(points: [SurvivalPoint], supportLimit: Int, isProper: Bool, sampleSize: Int, eventCount: Int) {
        self.points = points
        self.supportLimit = supportLimit
        self.isProper = isProper
        self.sampleSize = sampleSize
        self.eventCount = eventCount
    }

    /// Estimated share still outstanding at `tick`, or `nil` where the estimator has nothing to say.
    ///
    /// Three regions, and the third is the one worth having:
    /// - Before the first label came back, nothing has resolved, so survival is exactly 1.
    /// - Inside the support, the value is the product-limit estimate at the last step at or before
    ///   `tick`.
    /// - Past the support, the answer is 0 if every request reported, and **`nil` otherwise** —
    ///   because the curve stopped above zero and where the remaining mass sits is not in the data.
    public func survival(at tick: Int) -> Double? {
        if tick > supportLimit {
            return isProper ? 0 : nil
        }
        var current = 1.0
        for point in points where point.time <= tick {
            current = point.survival
        }
        return current
    }

    /// The smallest tick at which survival has fallen to `level` or below, or `nil` when the curve
    /// never gets that low inside its support.
    ///
    /// The `nil` is the median of a curve that stops at 0.62 — a real and common situation on an
    /// early panel, and one where reporting the largest observed tick instead would be a fabricated
    /// number that looks like a measurement.
    ///
    /// **Exact ties land on whichever side the arithmetic puts them.** Survival is accumulated as a
    /// running product, so a step whose value is mathematically exactly `level` can come out a bit
    /// above it and be stepped past. A real case: on the sequence `1,2,2,3,4,4,5,6,7,8,9,11` with
    /// two requests still waiting, survival at t5 is exactly `13/14 x 11/13 x 10/11 x 8/10 x 7/8`,
    /// which is one half — and the product evaluates to `0.5000000000000001`, so the median comes
    /// back as t6. No epsilon is applied here, because a tolerance chosen to fix this case would
    /// silently move every other boundary too. A caller who needs tie behaviour they control should
    /// read `points` and compare survival themselves.
    public func firstTick(atOrBelow level: Double) -> Int? {
        points.first { $0.survival <= level }?.time
    }

    /// Median delay, when the curve descends far enough to have one.
    public var medianDelay: Int? {
        firstTick(atOrBelow: 0.5)
    }

    /// Survival at the support boundary — the lowest the curve gets.
    public var survivalAtSupport: Double {
        points.last?.survival ?? 1
    }

    /// Points whose band was computed on a risk set too thin to trust it.
    public var thinPoints: [SurvivalPoint] {
        points.filter { !$0.bandReliable }
    }

    public var summaryLine: String {
        "\(points.count) step\(points.count == 1 ? "" : "s") over \(sampleSize) requests, "
            + "support to t\(supportLimit), "
            + (isProper ? "proper" : "stops at \(Formatting.number(survivalAtSupport, places: 4))")
    }
}
