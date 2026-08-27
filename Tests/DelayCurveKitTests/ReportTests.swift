import Foundation
import Testing
@testable import DelayCurveKit

@Suite("Verdicts")
struct CurveVerdictTests {
    @Test func anEstimatedVerdictCarriesItsCurve() throws {
        let curve = KaplanMeier.estimate(
            for: try Samples.mixed(returned: [2, 3], waiting: [9]),
            settings: Samples.permissive
        )
        let verdict = CurveVerdict.estimated(curve)
        #expect(verdict.curve != nil)
        #expect(verdict.description == "estimated: 2 steps over 3 requests, support to t9, stops at 0.3333")
    }

    @Test func aRefusalCarriesNoCurveAndSaysWhatIsMissing() {
        let verdict = CurveVerdict.insufficientEvents(returned: 3, required: 10)
        #expect(verdict.curve == nil)
        #expect(verdict.description == "insufficient events: 3 back, 10 required")
    }
}

@Suite("Reports")
struct CurveReportTests {
    @Test func aReportOnAThinPanelRefusesAndSaysSo() throws {
        let report = CurveReport.make(for: try Samples.mixed(returned: [2, 4], waiting: [9, 9]))
        #expect(report.curve == nil)
        #expect(report.restrictedMean == nil)
        #expect(report.correctionOverNaive == nil)
        #expect(report.sampleSize == 4)
        #expect(report.returnedCount == 2)
        #expect(report.outstandingCount == 2)
        #expect(report.lines == [
            "requests           4 (2 back, 2 waiting)",
            "censored share     50.00%",
            "verdict            insufficient events: 2 back, 10 required"
        ])
    }

    /// The correction is the point: the labels back early are the fast ones, so their average
    /// understates the delay and the restricted mean over the same window is longer.
    @Test func aReportOnARealPanelCorrectsTheNaiveMeanUpward() throws {
        let report = CurveReport.make(
            for: try Samples.panel(count: 160, cutoff: 22, seed: 61) { $0.exponential(rate: 0.12) }
        )
        let correction = try #require(report.correctionOverNaive)
        #expect(correction > 0)
        let restricted = try #require(report.restrictedMean)
        #expect(restricted.value > report.naiveMeanReturnedDelay)
        #expect(report.lines.contains { $0.hasPrefix("correction         +") })
        #expect(report.lines.contains { $0.hasPrefix("restricted mean    RMST(") })
    }

    @Test func aProperCurveNamesZeroPastItsBoundaryAndAnImproperOneDoesNot() throws {
        let proper = CurveReport.make(
            for: try Samples.allReturned(Array(1...14)), settings: Samples.permissive
        )
        #expect(proper.lines.contains { $0.contains("0.0000 (every request reported)") })

        let improper = CurveReport.make(
            for: try Samples.mixed(returned: Array(1...12), waiting: [30]), settings: Samples.permissive
        )
        #expect(improper.lines.contains { $0.hasSuffix("undefined") })
    }
}

@Suite("The estimator actor")
struct CurveEstimatorTests {
    @Test func aSampleIsEstimatedOnceAndServedFromCacheAfterwards() async throws {
        let estimator = CurveEstimator(settings: Samples.permissive)
        let sample = try Samples.mixed(returned: [2, 5], waiting: [9])

        let first = await estimator.report(for: sample)
        let second = await estimator.report(for: sample)
        #expect(first == second)

        let statistics = await estimator.statistics
        #expect(statistics.estimates == 1)
        #expect(statistics.cacheHits == 1)
        #expect(statistics.cached == 1)
        #expect(statistics.description == "1 estimated, 1 served from cache, 1 held")
    }

    @Test func theCacheIsBoundedAndEvictsTheOldest() async throws {
        let estimator = CurveEstimator(settings: Samples.permissive, capacity: 2)
        for delay in 2...5 {
            _ = await estimator.report(for: try Samples.mixed(returned: [delay], waiting: [9]))
        }
        let statistics = await estimator.statistics
        #expect(statistics.estimates == 4)
        #expect(statistics.cached == 2)
        #expect(await estimator.capacity == 2)
    }

    @Test func aCapacityBelowOneIsClampedRatherThanRefused() async {
        let estimator = CurveEstimator(capacity: 0)
        #expect(estimator.capacity == 1)
        #expect(estimator.settings.minimumEvents == 10)
    }
}

@Suite("Survival points")
struct SurvivalPointTests {
    @Test func aPointCanBeBuiltDirectlyAndReportsItself() {
        let point = SurvivalPoint(
            time: 4, atRisk: 10, events: 2, censored: 1,
            survival: 0.8, standardError: 0.12, lower: 0.5, upper: 0.94, bandReliable: true
        )
        #expect(rounded(point.hazard, 4) == 0.2)
        #expect(point.censored == 1)
        #expect(point.standardError == 0.12)
        #expect(point.summary == "t4: 0.8000 [0.5000, 0.9400] n=10 d=2")
    }
}
