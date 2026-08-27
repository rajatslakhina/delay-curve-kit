import Foundation
import Testing
@testable import DelayCurveKit

@Suite("The uncensored control")
struct UncensoredControlTests {
    /// The instrument check, and a claim that had to be weakened after it was written.
    ///
    /// With a full risk set the product-limit factors telescope into the counting fraction, so the
    /// two are the same number in exact arithmetic. They are not the same `Double`. The estimator
    /// accumulates a running product across every step while the empirical function is a single
    /// division, and the two round differently in the last bit — this fixture disagrees at 1 ulp on
    /// nine of its ticks, in both directions. Asserting equality was an overclaim about the
    /// arithmetic dressed up as a statement about the algebra. Twelve places is the honest form: it
    /// still fails loudly for any real error, which is the whole job.
    @Test func withNothingCensoredTheCurveIsTheEmpiricalSurvivalFunction() throws {
        var random = TestRandom(seed: 4_242)
        let delays = (0..<180).map { _ in max(1, Int(random.exponential(rate: 0.15).rounded(.up))) }
        let curve = KaplanMeier.estimate(for: try Samples.allReturned(delays), settings: Samples.permissive)

        for tick in 1...delays.reduce(0, max) {
            let estimated = try #require(curve.survival(at: tick))
            #expect(rounded(estimated, 12) == rounded(Samples.empiricalSurvival(delays, at: tick), 12))
        }
    }

    @Test func anUncensoredCurveIsProperAndReachesZero() throws {
        let curve = KaplanMeier.estimate(for: try Samples.allReturned([1, 2, 3]), settings: Samples.permissive)
        #expect(curve.isProper)
        #expect(curve.survivalAtSupport == 0)
        #expect(curve.survival(at: 99) == 0)
    }
}

@Suite("Ties and the risk set")
struct TieConventionTests {
    /// Pooling is not an approximation of sequencing. Both the survival factor and Greenwood's sum
    /// telescope, so the two agree to the last bit — which is why the loop can pool without a note
    /// apologising for it.
    @Test func tiedLabelsPoolExactlyAsTheyWouldSequentially() throws {
        let atRisk = 9
        let events = 4

        let pooledSurvival = 1 - Double(events) / Double(atRisk)
        let pooledGreenwood = Double(events) / (Double(atRisk) * Double(atRisk - events))

        var sequentialSurvival = 1.0
        var sequentialGreenwood = 0.0
        for index in 0..<events {
            let remaining = atRisk - index
            sequentialSurvival *= 1 - 1 / Double(remaining)
            sequentialGreenwood += 1 / (Double(remaining) * Double(remaining - 1))
        }

        #expect(rounded(pooledSurvival, 12) == rounded(sequentialSurvival, 12))
        #expect(rounded(pooledGreenwood, 12) == rounded(sequentialGreenwood, 12))

        let curve = KaplanMeier.estimate(
            for: try Samples.mixed(returned: Array(repeating: 3, count: events), waiting: [5, 5, 5, 5, 5]),
            settings: Samples.permissive
        )
        #expect(curve.points.count == 1)
        #expect(rounded(curve.points[0].survival, 12) == rounded(pooledSurvival, 12))
    }

    /// The convention that does change the answer.
    @Test func aRequestCensoredAtATickIsStillAtRiskForThatTick() throws {
        // One label at t3, one request read at t3 still waiting, one waiting at t9.
        let curve = KaplanMeier.estimate(
            for: try Samples.mixed(returned: [3], waiting: [3, 9]),
            settings: Samples.permissive
        )
        let step = try #require(curve.points.first)
        #expect(step.atRisk == 3)
        #expect(step.censored == 1)
        #expect(rounded(step.survival, 6) == rounded(2.0 / 3.0, 6))
    }

    @Test func aTickWithOnlyCensoringIsNotAStep() throws {
        let curve = KaplanMeier.estimate(
            for: try Samples.mixed(returned: [4], waiting: [2, 6]),
            settings: Samples.permissive
        )
        #expect(curve.points.map(\.time) == [4])
    }

    @Test func aStepReportsTheShareThatResolvedInIt() throws {
        let curve = KaplanMeier.estimate(
            for: try Samples.mixed(returned: [2, 2], waiting: [7, 7]),
            settings: Samples.permissive
        )
        let step = try #require(curve.points.first)
        #expect(rounded(step.hazard, 4) == 0.5)
        #expect(step.summary == "t2: 0.5000 [0.0578, 0.8449] n=4 d=2")
    }
}

@Suite("The confidence band")
struct ConfidenceBandTests {
    @Test func theBandStaysInsideZeroAndOneWithoutClamping() throws {
        let curve = KaplanMeier.estimate(
            for: try Samples.panel(count: 90, cutoff: 20, seed: 909) { $0.exponential(rate: 0.12) },
            settings: Samples.permissive
        )
        for point in curve.points where point.survival > 0 {
            #expect(point.lower > 0)
            #expect(point.upper < 1)
            #expect(point.lower <= point.survival)
            #expect(point.survival <= point.upper)
        }
    }

    @Test func aCurveThatReachesZeroHasNoUncertaintyLeft() {
        let band = KaplanMeier.confidenceBand(survival: 0, greenwood: 0.4, z: 1.96)
        #expect(band.standardError == 0)
        #expect(band.lower == 0)
        #expect(band.upper == 0)
    }

    @Test func aThinRiskSetIsMarkedRatherThanRemoved() throws {
        let curve = KaplanMeier.estimate(
            for: try Samples.mixed(returned: [1, 1, 1, 1, 1, 1, 8], waiting: [9]),
            settings: CurveSettings(minimumEvents: 1, minimumAtRiskForBand: 5)
        )
        #expect(curve.points.count == 2)
        #expect(curve.points[0].bandReliable)
        #expect(!curve.points[1].bandReliable)
        #expect(curve.thinPoints.count == 1)
        #expect(curve.points[1].summary.hasSuffix("(thin)"))
    }
}

@Suite("Reading the curve")
struct SurvivalCurveReadingTests {
    @Test func beforeTheFirstLabelNothingHasResolved() throws {
        let curve = KaplanMeier.estimate(
            for: try Samples.mixed(returned: [5], waiting: [9]),
            settings: Samples.permissive
        )
        #expect(curve.survival(at: 1) == 1)
        #expect(curve.survival(at: 4) == 1)
    }

    /// The refusal the package exists for.
    @Test func pastTheSupportAnImproperCurveSaysNothing() throws {
        let curve = KaplanMeier.estimate(
            for: try Samples.mixed(returned: [2, 3], waiting: [9]),
            settings: Samples.permissive
        )
        #expect(!curve.isProper)
        #expect(curve.survival(at: 9) != nil)
        #expect(curve.survival(at: 10) == nil)
        #expect(curve.summaryLine == "2 steps over 3 requests, support to t9, stops at 0.3333")
    }

    @Test func aMedianExistsOnlyWhereTheCurveDescendsFarEnough() throws {
        let shallow = KaplanMeier.estimate(
            for: try Samples.mixed(returned: [2], waiting: [9, 9, 9]),
            settings: Samples.permissive
        )
        #expect(shallow.medianDelay == nil)
        #expect(shallow.firstTick(atOrBelow: 0.8) == 2)

        let deep = KaplanMeier.estimate(for: try Samples.allReturned([1, 2, 3, 4]), settings: Samples.permissive)
        #expect(deep.medianDelay == 2)
    }

    @Test func aSingleStepCurveSaysStepNotSteps() throws {
        let curve = KaplanMeier.estimate(
            for: try Samples.mixed(returned: [3], waiting: [8]),
            settings: Samples.permissive
        )
        #expect(curve.summaryLine == "1 step over 2 requests, support to t8, stops at 0.5000")
    }

    /// A curve built by hand with no steps in it. The public initialiser allows this, and it is the
    /// right representation of "nothing has resolved", so the readers have to survive it.
    @Test func aCurveWithNoStepsIsFlatAtOne() {
        let curve = SurvivalCurve(points: [], supportLimit: 0, isProper: false, sampleSize: 0, eventCount: 0)
        #expect(curve.survivalAtSupport == 1)
        #expect(curve.survival(at: 0) == 1)
        #expect(curve.survival(at: 1) == nil)
        #expect(curve.medianDelay == nil)
        #expect(curve.eventCount == 0)
    }
}
