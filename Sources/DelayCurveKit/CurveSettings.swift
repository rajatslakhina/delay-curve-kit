import Foundation

/// The two thresholds this package will not choose for you, and the one it will.
public struct CurveSettings: Sendable, Hashable {
    /// How many labels must be back before a curve is handed over at all.
    ///
    /// Below this the steps are large, each one moves survival by a visible fraction, and the band
    /// around them is wider than the quantity anyone wanted to read.
    public let minimumEvents: Int

    /// How many requests must still be at risk for a confidence band at that point to be published
    /// as reliable.
    ///
    /// This exists because Greenwood's variance is known to understate the true variance in the
    /// tails, where the risk set has thinned — the estimator has not stopped producing numbers
    /// there, it has stopped producing numbers whose stated precision is honest. Points below this
    /// still carry a band; it is marked rather than hidden, because deleting the tail of a curve is
    /// its own kind of lie.
    public let minimumAtRiskForBand: Int

    /// Normal quantile for the confidence band. 1.96 is 95%.
    public let confidenceZ: Double

    public init(minimumEvents: Int = 10, minimumAtRiskForBand: Int = 5, confidenceZ: Double = 1.96) {
        self.minimumEvents = max(1, minimumEvents)
        self.minimumAtRiskForBand = max(1, minimumAtRiskForBand)
        self.confidenceZ = max(0, confidenceZ)
    }

    public static let standard = CurveSettings()
}
