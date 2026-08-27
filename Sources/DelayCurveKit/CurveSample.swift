import Foundation

/// The evidence a curve is estimated from: everything that came back, and everything still waiting.
///
/// Validated once, at construction, so the estimator below can be written without a guard in it.
public struct CurveSample: Sendable, Hashable {
    public let observations: [CurveObservation]

    /// The largest tick anything is known about, event or wait.
    ///
    /// This is the support boundary, and it is the most important number in the package. The
    /// product-limit estimator says nothing whatsoever about times past it — not "roughly this",
    /// not "assume it continues", nothing — and every refusal in `RestrictedMean` and
    /// `SurvivalCurve.survival(at:)` is derived from it.
    public let supportLimit: Int

    /// Whether the last thing to happen was a label arriving rather than a request still waiting.
    ///
    /// The distinction decides whether the curve is *proper*. If the largest observation is an
    /// event, every request has reported and survival reaches zero, so zero is the honest answer
    /// past the boundary. If the largest observation is a wait, the curve stops above zero and
    /// there is no honest answer past the boundary at all — the remaining mass is somewhere beyond
    /// it and the data does not say where.
    public let endsWithEvent: Bool

    /// How many distinct ticks a label came back in.
    ///
    /// Not the same question as how many labels came back. Delays here are whole ticks, so a pile
    /// of returns concentrated in two or three of them produces a curve with two or three steps in
    /// it — enough to be plotted and not enough to be read.
    public let distinctEventTimes: Int

    public init(_ observations: [CurveObservation]) throws {
        guard observations.contains(where: \.isReturned) else {
            throw DelayCurveError.noReturnedLabels
        }
        let times = observations.map(\.time)
        // `max()` cannot be nil: the guard above proves the array is non-empty.
        let limit = times.reduce(0, max)
        self.observations = observations
        self.supportLimit = limit
        self.endsWithEvent = observations.contains { $0.isReturned && $0.time == limit }
        self.distinctEventTimes = Set(observations.compactMap(\.delay)).count
    }

    public var count: Int {
        observations.count
    }

    public var returnedCount: Int {
        observations.filter(\.isReturned).count
    }

    public var outstandingCount: Int {
        count - returnedCount
    }

    /// Share of requests with no label yet.
    public var censoredShare: Double {
        Double(outstandingCount) / Double(count)
    }

    /// Mean of the delays that came back, ignoring everything still waiting.
    ///
    /// Published as the thing to compare against rather than as an estimate. It is biased low by
    /// exactly the mechanism the estimator exists to handle: the labels back at any given moment
    /// are the fast ones, and averaging them averages the fast tail.
    public var naiveMeanReturnedDelay: Double {
        let delays = observations.compactMap(\.delay)
        return delays.reduce(0) { $0 + Double($1) } / Double(delays.count)
    }
}
