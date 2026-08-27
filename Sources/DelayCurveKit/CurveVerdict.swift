import Foundation

/// What the returned labels support, including the answer that is not a curve.
public enum CurveVerdict: Sendable, Hashable, CustomStringConvertible {
    /// A curve, estimated from enough labels to be worth reading.
    case estimated(SurvivalCurve)

    /// Too few labels are back. A statement about the panel, not about the delays — the remedy is
    /// to wait, and it will work.
    case insufficientEvents(returned: Int, required: Int)

    public var curve: SurvivalCurve? {
        switch self {
        case let .estimated(curve): return curve
        case .insufficientEvents: return nil
        }
    }

    public var description: String {
        switch self {
        case let .estimated(curve):
            return "estimated: \(curve.summaryLine)"
        case let .insufficientEvents(returned, required):
            return "insufficient events: \(returned) back, \(required) required"
        }
    }
}
