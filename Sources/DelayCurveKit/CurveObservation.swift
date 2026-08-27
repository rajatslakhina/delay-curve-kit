import Foundation

/// One request's contribution to the delay curve.
///
/// The two cases carry different evidence and the estimator uses both, which is the thing that
/// separates this from taking a mean of whatever came back. A returned label supplies an event at a
/// known tick. A request still outstanding supplies a *lower bound* — the delay is longer than this
/// — and the product-limit estimator spends that bound by keeping the request in the risk set right
/// up to the moment it leaves, rather than discarding it or, worse, counting it as a fast return.
///
/// Note what is deliberately absent compared with `DelayShapeKit.DelayObservation`: there is no
/// `observableUpTo`. That field exists there to divide truncation bias back out of a likelihood
/// fitted to the returned half alone. Here the censored half is *in* the estimator, as risk-set
/// members, so the correction is structural rather than arithmetic and the field would be a second
/// way to say the same thing.
public enum CurveObservation: Sendable, Hashable, CustomStringConvertible {
    /// A label that came back during tick `afterTicks`.
    case returned(afterTicks: Int)

    /// A request with no label yet, `forTicks` ticks after it was admitted.
    case outstanding(forTicks: Int)

    /// A returned label, validated.
    public static func makeReturned(afterTicks: Int) throws -> CurveObservation {
        guard afterTicks >= 1 else {
            throw DelayCurveError.nonPositiveDelay(afterTicks)
        }
        return .returned(afterTicks: afterTicks)
    }

    /// An outstanding request, validated.
    public static func makeOutstanding(forTicks: Int) throws -> CurveObservation {
        guard forTicks >= 0 else {
            throw DelayCurveError.negativeWait(forTicks)
        }
        return .outstanding(forTicks: forTicks)
    }

    public var isReturned: Bool {
        switch self {
        case .returned: return true
        case .outstanding: return false
        }
    }

    /// The tick this observation leaves the risk set in, whichever way it leaves.
    public var time: Int {
        switch self {
        case let .returned(afterTicks): return afterTicks
        case let .outstanding(forTicks): return forTicks
        }
    }

    /// The delay, for observations that have one.
    public var delay: Int? {
        switch self {
        case let .returned(afterTicks): return afterTicks
        case .outstanding: return nil
        }
    }

    public var description: String {
        switch self {
        case let .returned(afterTicks): return "returned at \(afterTicks)"
        case let .outstanding(forTicks): return "outstanding for \(forTicks)"
        }
    }
}
