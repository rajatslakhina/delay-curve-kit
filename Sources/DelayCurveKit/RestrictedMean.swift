import Foundation

/// The average delay over a stated window, and the reason it needs one.
///
/// A survival curve that stops above zero has no mean. The mean is the whole area under the curve
/// and part of that area is past the last observation, at a height the data does not report and for
/// a width nobody knows. Every way of producing a number anyway is an assumption about the tail
/// wearing a measurement's clothes.
///
/// The restricted mean is the honest version: the area under the curve over `[0, horizon]`, with
/// the horizon stated rather than implied. It answers "how long is a delay, over the next N ticks"
/// — a question the data can support — instead of "how long is a delay", which it cannot. The
/// standing advice in the survival literature is to place the horizon at or before the last
/// observed event precisely to avoid extrapolating past the data, and `RestrictedMean` enforces
/// that rather than recommending it.
public struct RestrictedMean: Sendable, Hashable {
    /// The window the mean is restricted to.
    public let horizon: Int

    /// Area under the survival curve over `[0, horizon]`, in ticks.
    public let value: Double

    /// Standard error of `value`.
    public let standardError: Double

    /// Lower end of the confidence band.
    public let lower: Double

    /// Upper end of the confidence band.
    public let upper: Double

    /// Whether every step inside the horizon rested on a risk set thick enough to trust its band.
    public let bandReliable: Bool

    public init(
        horizon: Int,
        value: Double,
        standardError: Double,
        lower: Double,
        upper: Double,
        bandReliable: Bool
    ) {
        self.horizon = horizon
        self.value = value
        self.standardError = standardError
        self.lower = lower
        self.upper = upper
        self.bandReliable = bandReliable
    }

    /// The restricted mean of `curve` over `[0, horizon]`.
    ///
    /// Throws rather than clamping when the horizon runs past the support. Clamping would return a
    /// number computed over a window the caller did not ask for, under a name suggesting they did.
    public static func over(
        _ curve: SurvivalCurve,
        horizon: Int,
        settings: CurveSettings = .standard
    ) throws -> RestrictedMean {
        guard horizon > 0 else {
            throw DelayCurveError.nonPositiveHorizon(horizon)
        }
        guard horizon <= curve.supportLimit else {
            throw DelayCurveError.horizonBeyondSupport(horizon: horizon, support: curve.supportLimit)
        }
        return unchecked(curve, horizon: horizon, settings: settings)
    }

    /// The same computation with the guards already discharged.
    ///
    /// Exists so that `CurveComparison`, which derives its horizon as the smaller of two supports
    /// and therefore *cannot* violate either guard, does not have to write a `try?` and an
    /// unreachable fallback value. An arm no input can reach is not defensive, it is a branch no
    /// test can honestly cover.
    static func unchecked(
        _ curve: SurvivalCurve,
        horizon: Int,
        settings: CurveSettings
    ) -> RestrictedMean {
        let inside = curve.points.filter { $0.time <= horizon }
        let area = stepArea(points: inside, horizon: horizon)
        let variance = inside.reduce(0.0) { running, point in
            guard point.events < point.atRisk else { return running }
            let tail = areaFrom(point.time, points: inside, horizon: horizon)
            let weight = Double(point.events) / (Double(point.atRisk) * Double(point.atRisk - point.events))
            return running + tail * tail * weight
        }

        let standardError = sqrt(variance)
        let margin = settings.confidenceZ * standardError
        return RestrictedMean(
            horizon: horizon,
            value: area,
            standardError: standardError,
            lower: max(0, area - margin),
            upper: min(Double(horizon), area + margin),
            bandReliable: inside.allSatisfy(\.bandReliable)
        )
    }

    /// Area under the step function from 0 to `horizon`.
    ///
    /// Survival is 1 from 0 until the first step, then holds each step's value until the next one.
    static func stepArea(points: [SurvivalPoint], horizon: Int) -> Double {
        var area = 0.0
        var height = 1.0
        var cursor = 0
        for point in points {
            area += height * Double(point.time - cursor)
            height = point.survival
            cursor = point.time
        }
        return area + height * Double(horizon - cursor)
    }

    /// Area under the step function from `start` to `horizon` — the inner integral of the variance
    /// formula, which weights each step by how much of the window it still influences.
    static func areaFrom(_ start: Int, points: [SurvivalPoint], horizon: Int) -> Double {
        var area = 0.0
        var height = 1.0
        var cursor = start
        for point in points {
            guard point.time > start else {
                height = point.survival
                continue
            }
            area += height * Double(point.time - cursor)
            height = point.survival
            cursor = point.time
        }
        return area + height * Double(horizon - cursor)
    }

    public var summary: String {
        "RMST(\(horizon)) = \(Formatting.number(value, places: 4)) "
            + "[\(Formatting.number(lower, places: 4)), \(Formatting.number(upper, places: 4))]"
            + (bandReliable ? "" : " (thin)")
    }
}
