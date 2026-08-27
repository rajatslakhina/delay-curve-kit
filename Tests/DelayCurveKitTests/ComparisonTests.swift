import Foundation
import Testing
@testable import DelayCurveKit

@Suite("Log-rank")
struct LogRankTests {
    @Test func twoIdenticalClassesProduceNoSignal() throws {
        let sample = try Samples.allReturned([1, 2, 3, 4, 5, 6])
        let test = LogRank.compare(sample, sample)
        #expect(rounded(test.observed - test.expected, 6) == 0)
        #expect(rounded(test.statistic, 6) == 0)
        #expect(rounded(test.pValue, 6) == 1.0)
        #expect(test.summary == "log-rank chi2 0.0000 p 1.0000")
    }

    @Test func twoClassesThatPlainlyDifferProduceOne() throws {
        let fast = try Samples.allReturned(Array(repeating: 1, count: 20) + [2, 2, 3])
        let slow = try Samples.allReturned(Array(repeating: 9, count: 20) + [8, 8, 7])
        let test = LogRank.compare(fast, slow)
        #expect(test.statistic > 3.84)
        #expect(test.pValue < 0.05)
        #expect(test.variance > 0)
    }

    /// An event time where the pooled risk set is a single request contributes nothing: with one
    /// subject at risk there is no comparison to make.
    @Test func anEventTimeWithOneSubjectAtRiskIsSkipped() throws {
        let late = try Samples.allReturned([9])
        let early = try Samples.allReturned([1, 2])
        let test = LogRank.compare(late, early)
        #expect(test.variance >= 0)
    }

    /// When every subject at risk resolves at the same instant, the variance term is zero and the
    /// statistic has nothing to divide by.
    @Test func aVarianceOfZeroYieldsNoStatisticRatherThanADivisionByZero() throws {
        let first = try Samples.allReturned([3])
        let second = try Samples.allReturned([3])
        let test = LogRank.compare(first, second)
        #expect(test.variance == 0)
        #expect(test.statistic == 0)
        #expect(test.pValue == 1.0)
    }
}

@Suite("Comparing two classes")
struct CurveComparisonTests {
    @Test func twoClassesThatDifferSeparate() throws {
        let fast = try Samples.panel(count: 120, cutoff: 20, seed: 11) { $0.exponential(rate: 0.35) }
        let slow = try Samples.panel(count: 120, cutoff: 20, seed: 12) { $0.exponential(rate: 0.10) }
        let verdict = CurveComparison.between(fast, slow)
        #expect(verdict.isSeparated)
        let comparison = try #require(verdict.comparison)
        #expect(comparison.difference < 0)
        #expect(comparison.pValue < 0.05)
        #expect(comparison.lower < comparison.difference)
        #expect(comparison.upper > comparison.difference)
        #expect(comparison.summary.contains("RMST diff"))
        #expect(verdict.description.hasPrefix("separated:"))
    }

    @Test func twoClassesDrawnTheSameWayDoNot() throws {
        let first = try Samples.panel(count: 120, cutoff: 20, seed: 21) { $0.exponential(rate: 0.2) }
        let second = try Samples.panel(count: 120, cutoff: 20, seed: 22) { $0.exponential(rate: 0.2) }
        let verdict = CurveComparison.between(first, second)
        #expect(!verdict.isSeparated)
        #expect(verdict.comparison != nil)
        #expect(verdict.description.hasPrefix("not separated:"))
    }

    @Test func aClassWithTooFewLabelsBackIsRefusedRatherThanCompared() throws {
        let thin = try Samples.mixed(returned: [2, 3], waiting: [9, 9])
        let full = try Samples.panel(count: 80, cutoff: 20, seed: 31) { $0.exponential(rate: 0.2) }
        let verdict = CurveComparison.between(thin, full)
        #expect(verdict.comparison == nil)
        #expect(!verdict.isSeparated)
        #expect(verdict.description == "insufficient events: 2 and 64 back, 10 required in each")
    }

    /// A window the caller chose that closes before either class had a label come back. Both
    /// restricted means equal the horizon and the difference is zero by construction, which is a
    /// different statement from two classes that match.
    @Test func aWindowWithNoEventsInItIsRefusedRatherThanCalledAMatch() throws {
        let first = try Samples.allReturned(Array(repeating: 30, count: 12))
        let second = try Samples.allReturned(Array(repeating: 25, count: 12))
        let verdict = CurveComparison.between(first, second, horizon: 9)
        #expect(verdict.comparison == nil)
        #expect(verdict.description == "no shared evidence: nothing came back by t9, the end of the window")
    }

    /// The derived horizon can never trigger that refusal, and the reason is a proof rather than a
    /// hope: the horizon is the smaller of the two supports, and a support is at least its own
    /// sample's earliest event.
    @Test func theDerivedHorizonAlwaysContainsAnEvent() throws {
        let first = try Samples.mixed(returned: Array(repeating: 30, count: 12), waiting: [4])
        let second = try Samples.mixed(returned: Array(repeating: 25, count: 12), waiting: [3])
        let verdict = CurveComparison.between(first, second)
        #expect(verdict.comparison != nil)
    }

    @Test func aHorizonOutsideTheSharedSupportIsRefused() throws {
        let first = try Samples.allReturned(Array(repeating: 12, count: 12))
        let second = try Samples.allReturned(Array(repeating: 8, count: 12))
        #expect(CurveComparison.between(first, second, horizon: 30).description
            == "horizon 30 is outside the shared support of t8")
        #expect(CurveComparison.between(first, second, horizon: 0).description
            == "horizon 0 is outside the shared support of t8")
    }

    @Test func aComparisonReportsWhenItsTwoTestsDisagree() throws {
        let steady = try Samples.panel(count: 240, cutoff: 26, seed: 8_270_101) {
            $0.exponential(rate: 1.0 / 11.0)
        }
        let batched = try Samples.panel(count: 240, cutoff: 26, seed: 8_270_202) {
            $0.weibull(shape: 6.0, scale: 11.8)
        }
        let comparison = try #require(CurveComparison.between(steady, batched).comparison)
        #expect(comparison.pValue < 0.05)
        #expect(comparison.logRank.pValue > 0.05)
        #expect(comparison.testsDisagree(at: 0.05))
        #expect(!comparison.testsDisagree(at: 0.9))
    }

    /// Two classes whose every step empties its own risk set have no variance on either side, so
    /// there is nothing to divide the difference by.
    @Test func aComparisonWithNoVarianceOnEitherSideYieldsNoStatistic() throws {
        let first = try Samples.allReturned(Array(repeating: 4, count: 12))
        let second = try Samples.allReturned(Array(repeating: 4, count: 12))
        let comparison = try #require(CurveComparison.between(first, second).comparison)
        #expect(comparison.standardError == 0)
        #expect(comparison.pValue == 1.0)
    }
}
