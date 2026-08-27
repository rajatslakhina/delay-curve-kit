import Foundation

/// Two classes' delay curves, compared over a window both of them reach.
public struct CurveComparison: Sendable, Hashable {
    /// The window. Always the smaller of the two supports: comparing over a horizon one group has
    /// not reached would put that group's extrapolation on one side of a subtraction.
    public let horizon: Int

    public let first: RestrictedMean
    public let second: RestrictedMean

    /// `first.value - second.value`, in ticks.
    public let difference: Double

    public let standardError: Double
    public let lower: Double
    public let upper: Double

    /// Two-sided p-value for the difference being zero.
    public let pValue: Double

    /// The log-rank test on the same two samples, reported and not used. See `LogRank`.
    public let logRank: LogRank

    public init(
        horizon: Int,
        first: RestrictedMean,
        second: RestrictedMean,
        difference: Double,
        standardError: Double,
        lower: Double,
        upper: Double,
        pValue: Double,
        logRank: LogRank
    ) {
        self.horizon = horizon
        self.first = first
        self.second = second
        self.difference = difference
        self.standardError = standardError
        self.lower = lower
        self.upper = upper
        self.pValue = pValue
        self.logRank = logRank
    }

    /// Whether the two tests disagree about whether there is anything here.
    ///
    /// Worth surfacing rather than resolving silently. When the restricted means separate and the
    /// log-rank does not, the usual cause is crossing hazards, and a reader who only saw the
    /// log-rank line would conclude the two classes return at the same speed when what is true is
    /// that one starts faster and finishes slower.
    public func testsDisagree(at alpha: Double) -> Bool {
        (pValue <= alpha) != (logRank.pValue <= alpha)
    }

    public var summary: String {
        "RMST diff \(Formatting.signed(difference, places: 4)) ticks over \(horizon) "
            + "[\(Formatting.number(lower, places: 4)), \(Formatting.number(upper, places: 4))] "
            + "p \(Formatting.number(pValue, places: 4))"
    }
}

/// What a comparison of two classes supports.
public enum SeparationVerdict: Sendable, Hashable, CustomStringConvertible {
    /// The two classes' restricted means differ by more than their joint uncertainty.
    case separated(CurveComparison)

    /// They do not. Not the same as *the same*: an underpowered comparison and a genuine match look
    /// identical here, which is why the comparison itself is carried rather than discarded.
    case notSeparated(CurveComparison)

    /// The window closes before either class has had a label come back in it, so both restricted
    /// means equal the horizon exactly and the difference is identically zero.
    ///
    /// A separate arm because the difference is zero *by construction* rather than by measurement,
    /// and reporting it as `notSeparated` would offer arithmetic as evidence.
    ///
    /// Only reachable through the explicit-horizon overload. When the horizon is derived as the
    /// smaller of the two supports it cannot occur, because a sample's support is at least its own
    /// earliest event — so whichever class defines the horizon has an event at or inside it.
    case horizonBeforeAnyEvent(horizon: Int)

    /// A horizon was asked for that is not inside both classes' data.
    ///
    /// Comparing over a window one class has not reached would put that class's extrapolation on
    /// one side of a subtraction, which is the one thing this package will not do.
    case horizonOutsideSharedSupport(horizon: Int, shared: Int)

    /// One of the two classes has too few labels back to estimate a curve from.
    case insufficientEvents(first: Int, second: Int, required: Int)

    public var comparison: CurveComparison? {
        switch self {
        case let .separated(comparison), let .notSeparated(comparison): return comparison
        case .horizonBeforeAnyEvent, .horizonOutsideSharedSupport, .insufficientEvents: return nil
        }
    }

    public var isSeparated: Bool {
        if case .separated = self {
            return true
        }
        return false
    }

    public var description: String {
        switch self {
        case let .separated(comparison):
            return "separated: \(comparison.summary)"
        case let .notSeparated(comparison):
            return "not separated: \(comparison.summary)"
        case let .horizonBeforeAnyEvent(horizon):
            return "no shared evidence: nothing came back by t\(horizon), the end of the window"
        case let .horizonOutsideSharedSupport(horizon, shared):
            return "horizon \(horizon) is outside the shared support of t\(shared)"
        case let .insufficientEvents(first, second, required):
            return "insufficient events: \(first) and \(second) back, \(required) required in each"
        }
    }
}

extension CurveComparison {
    /// Compare two classes, refusing rather than guessing where the evidence runs out.
    public static func between(
        _ first: CurveSample,
        _ second: CurveSample,
        settings: CurveSettings = .standard,
        alpha: Double = 0.05
    ) -> SeparationVerdict {
        between(
            first,
            second,
            horizon: min(first.supportLimit, second.supportLimit),
            settings: settings,
            alpha: alpha
        )
    }

    /// Compare two classes over a window the caller chooses.
    ///
    /// The window is worth choosing. Two curves that cross enclose a positive region and a negative
    /// one, and a difference taken over a window wide enough to contain both is summing them
    /// against each other — see `HorizonSweep`, which asks at every horizon rather than one.
    public static func between(
        _ first: CurveSample,
        _ second: CurveSample,
        horizon: Int,
        settings: CurveSettings = .standard,
        alpha: Double = 0.05
    ) -> SeparationVerdict {
        guard first.returnedCount >= settings.minimumEvents, second.returnedCount >= settings.minimumEvents else {
            return .insufficientEvents(
                first: first.returnedCount,
                second: second.returnedCount,
                required: settings.minimumEvents
            )
        }

        let shared = min(first.supportLimit, second.supportLimit)
        guard horizon > 0, horizon <= shared else {
            return .horizonOutsideSharedSupport(horizon: horizon, shared: shared)
        }

        let firstCurve = KaplanMeier.estimate(for: first, settings: settings)
        let secondCurve = KaplanMeier.estimate(for: second, settings: settings)
        let anyEvent = firstCurve.points.contains { $0.time <= horizon }
            || secondCurve.points.contains { $0.time <= horizon }
        guard anyEvent else {
            return .horizonBeforeAnyEvent(horizon: horizon)
        }

        // Both calls are total here: the horizon is the smaller of the two supports, so it is
        // positive and within range for each curve by construction. `unchecked` says that in the
        // type rather than in a comment above a `try?`.
        let firstMean = RestrictedMean.unchecked(firstCurve, horizon: horizon, settings: settings)
        let secondMean = RestrictedMean.unchecked(secondCurve, horizon: horizon, settings: settings)

        let difference = firstMean.value - secondMean.value
        let standardError = (
            firstMean.standardError * firstMean.standardError
                + secondMean.standardError * secondMean.standardError
        ).squareRoot()
        let z = standardError > 0 ? difference / standardError : 0
        let margin = settings.confidenceZ * standardError

        let comparison = CurveComparison(
            horizon: horizon,
            first: firstMean,
            second: secondMean,
            difference: difference,
            standardError: standardError,
            lower: difference - margin,
            upper: difference + margin,
            pValue: Normal.twoSidedP(z: z),
            logRank: LogRank.compare(first, second)
        )
        return comparison.pValue <= alpha ? .separated(comparison) : .notSeparated(comparison)
    }
}
