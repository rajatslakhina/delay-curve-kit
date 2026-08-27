import Foundation

/// Everything this package refuses to do, and why.
///
/// Every case here is a caller mistake caught at the boundary. Statements *about the delays* —
/// too few labels back, a horizon nothing has happened by, two classes that do not separate — are
/// not errors and do not live here; they are verdict arms, because a caller that catches them as
/// failures will retry work that is already finished.
public enum DelayCurveError: Error, Sendable, Hashable, CustomStringConvertible {
    /// A label cannot have arrived in tick zero or earlier: the tick it lands in is the interval it
    /// arrived during, and there is no interval before the first one.
    case nonPositiveDelay(Int)

    /// A request cannot have been waiting for a negative number of ticks.
    case negativeWait(Int)

    /// No label came back at all. The product-limit estimator would return a flat line at 1.0,
    /// which is not an estimate of anything — it is the prior, rendered as a curve.
    case noReturnedLabels

    /// A horizon at or below zero encloses no area, so the restricted mean over it is not a number
    /// a caller can do anything with.
    case nonPositiveHorizon(Int)

    /// The restricted mean was asked for over a window that runs past the last thing observed.
    ///
    /// This is the refusal the package exists for. Beyond the largest observation the product-limit
    /// estimator has no data and, unless the last observation was an event, no value either. A
    /// parametric family will answer this question without hesitating; that is the difference
    /// between the two approaches, not a shortcoming of this one.
    case horizonBeyondSupport(horizon: Int, support: Int)

    public var description: String {
        switch self {
        case let .nonPositiveDelay(ticks):
            return "a label cannot arrive in tick \(ticks); the first tick a delay can land in is 1"
        case let .negativeWait(ticks):
            return "a request cannot have been outstanding for \(ticks) ticks"
        case .noReturnedLabels:
            return "no labels came back; a product-limit estimate of nothing is the prior, not an estimate"
        case let .nonPositiveHorizon(horizon):
            return "a restricted mean needs a horizon above zero, not \(horizon)"
        case let .horizonBeyondSupport(horizon, support):
            return "horizon \(horizon) runs past the last observation at \(support); "
                + "this estimator does not extrapolate"
        }
    }
}
