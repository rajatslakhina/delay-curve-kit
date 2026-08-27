import Foundation

/// The log-rank statistic, implemented so that the demo can show it failing.
///
/// This is the standard tool for asking whether two survival curves differ, and this package does
/// **not** use it to decide. The reason is specific rather than fashionable: the log-rank test
/// applies uniform weights across event times and is only asymptotically optimal under proportional
/// hazards — despite a widespread belief that it is assumption-free, it assumes at least as much as
/// the Cox model does. When two hazards cross, the early difference and the late difference carry
/// opposite signs and the sum of them cancels toward zero, so the test reports agreement between
/// two curves that visibly disagree.
///
/// That is not a hypothetical for this ecosystem. The run that produced this package observed the
/// two classes' delay curves *crossing at fourteen ticks* — a rising hazard overtaking a constant
/// one — which is precisely the geometry the statistic is blind to. It is computed and reported
/// here as a diagnostic, next to the difference in restricted means, so a reader can see the
/// disagreement instead of inheriting it.
public struct LogRank: Sendable, Hashable {
    /// Labels observed in the first group.
    public let observed: Double

    /// Labels the null hypothesis expects in the first group.
    public let expected: Double

    /// Variance of `observed` under the null.
    public let variance: Double

    /// Chi-square statistic on one degree of freedom.
    public let statistic: Double

    /// Two-sided p-value.
    public let pValue: Double

    public init(observed: Double, expected: Double, variance: Double, statistic: Double, pValue: Double) {
        self.observed = observed
        self.expected = expected
        self.variance = variance
        self.statistic = statistic
        self.pValue = pValue
    }

    /// Compare two samples. Pooled event times, risk sets from each group, uniform weights.
    public static func compare(_ first: CurveSample, _ second: CurveSample) -> LogRank {
        let eventTimes = Set(first.observations.compactMap(\.delay))
            .union(second.observations.compactMap(\.delay))
            .sorted()

        var observed = 0.0
        var expected = 0.0
        var variance = 0.0

        for time in eventTimes {
            let atRiskFirst = first.observations.filter { $0.time >= time }.count
            let atRiskSecond = second.observations.filter { $0.time >= time }.count
            let total = atRiskFirst + atRiskSecond
            guard total > 1 else { continue }

            let eventsFirst = first.observations.filter { $0.isReturned && $0.time == time }.count
            let eventsSecond = second.observations.filter { $0.isReturned && $0.time == time }.count
            let events = eventsFirst + eventsSecond

            observed += Double(eventsFirst)
            expected += Double(atRiskFirst) * Double(events) / Double(total)
            let numerator = Double(events) * Double(total - events)
                * Double(atRiskFirst) * Double(atRiskSecond)
            variance += numerator / (Double(total) * Double(total) * Double(total - 1))
        }

        let statistic = variance > 0 ? pow(observed - expected, 2) / variance : 0
        return LogRank(
            observed: observed,
            expected: expected,
            variance: variance,
            statistic: statistic,
            pValue: Normal.chiSquareOneDegreeP(statistic)
        )
    }

    public var summary: String {
        "log-rank chi2 \(Formatting.number(statistic, places: 4)) p \(Formatting.number(pValue, places: 4))"
    }
}
