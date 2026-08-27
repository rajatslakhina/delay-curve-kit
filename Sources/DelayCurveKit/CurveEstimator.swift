import Foundation

/// An estimator that remembers what it has already estimated.
///
/// An actor for cost rather than for races, on the same reasoning as `DelayShapeKit.ShapeFitter`:
/// the risk set at every distinct tick is a pass over the sample, so a panel of a few hundred
/// requests is a few hundred passes, and "how long do labels take" gets asked from the serving
/// path, from a scheduled audit, and again by whatever renders the result.
///
/// The cache is keyed on the sample, so it is correct by construction — two samples that hash equal
/// hold the same observations in the same order and cannot have different curves. It is bounded and
/// evicts oldest-first, because an audit that reads a new panel every tick would otherwise
/// accumulate one entry per tick forever.
public actor CurveEstimator {
    public nonisolated let settings: CurveSettings
    public nonisolated let capacity: Int

    private var cached: [CurveSample: CurveReport] = [:]
    private var insertionOrder: [CurveSample] = []
    private var estimates = 0
    private var hits = 0

    public init(settings: CurveSettings = .standard, capacity: Int = 32) {
        self.settings = settings
        self.capacity = max(1, capacity)
    }

    /// The report for this sample, estimated once.
    public func report(for sample: CurveSample) -> CurveReport {
        if let existing = cached[sample] {
            hits += 1
            return existing
        }
        let report = CurveReport.make(for: sample, settings: settings)
        estimates += 1
        cached[sample] = report
        insertionOrder.append(sample)
        while insertionOrder.count > capacity {
            let oldest = insertionOrder.removeFirst()
            cached.removeValue(forKey: oldest)
        }
        return report
    }

    public var statistics: EstimatorStatistics {
        EstimatorStatistics(estimates: estimates, cacheHits: hits, cached: cached.count)
    }
}

/// What the estimator has been asked to do so far.
public struct EstimatorStatistics: Sendable, Hashable, CustomStringConvertible {
    public let estimates: Int
    public let cacheHits: Int
    public let cached: Int

    public var description: String {
        "\(estimates) estimated, \(cacheHits) served from cache, \(cached) held"
    }
}
