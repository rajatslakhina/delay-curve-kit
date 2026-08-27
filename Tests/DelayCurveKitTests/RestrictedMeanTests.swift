import Foundation
import Testing
@testable import DelayCurveKit

@Suite("Restricted mean")
struct RestrictedMeanTests {
    /// A curve with one step at t2 down to 0.5, read to t6: area is 1x2 + 0.5x4 = 4.
    @Test func theAreaUnderAStepFunctionIsTheSumOfItsRectangles() throws {
        let curve = KaplanMeier.estimate(
            for: try Samples.mixed(returned: [2, 2], waiting: [6, 6]),
            settings: Samples.permissive
        )
        let mean = try RestrictedMean.over(curve, horizon: 6, settings: Samples.permissive)
        #expect(rounded(mean.value, 6) == 4.0)
        #expect(mean.horizon == 6)
    }

    @Test func aHorizonBeforeTheFirstStepIsJustTheHorizon() throws {
        let curve = KaplanMeier.estimate(
            for: try Samples.mixed(returned: [5], waiting: [9]),
            settings: Samples.permissive
        )
        let mean = try RestrictedMean.over(curve, horizon: 3, settings: Samples.permissive)
        #expect(rounded(mean.value, 6) == 3.0)
        #expect(mean.standardError == 0)
    }

    /// The refusal this package exists for.
    @Test func aHorizonPastTheLastObservationIsRefused() throws {
        let curve = KaplanMeier.estimate(
            for: try Samples.mixed(returned: [2, 3], waiting: [8]),
            settings: Samples.permissive
        )
        #expect(throws: DelayCurveError.horizonBeyondSupport(horizon: 9, support: 8)) {
            try RestrictedMean.over(curve, horizon: 9, settings: Samples.permissive)
        }
    }

    @Test func aHorizonOfZeroEnclosesNothing() throws {
        let curve = KaplanMeier.estimate(for: try Samples.allReturned([2, 4]), settings: Samples.permissive)
        #expect(throws: DelayCurveError.nonPositiveHorizon(0)) {
            try RestrictedMean.over(curve, horizon: 0, settings: Samples.permissive)
        }
    }

    @Test func theBandIsClippedToTheWindowItIsAMeanOver() throws {
        let curve = KaplanMeier.estimate(
            for: try Samples.panel(count: 40, cutoff: 12, seed: 77) { $0.exponential(rate: 0.2) },
            settings: Samples.permissive
        )
        let horizon = curve.supportLimit
        let mean = try RestrictedMean.over(curve, horizon: horizon, settings: Samples.permissive)
        #expect(mean.lower >= 0)
        #expect(mean.upper <= Double(horizon))
        #expect(mean.standardError > 0)
        #expect(mean.summary.hasPrefix("RMST(\(horizon)) = "))
    }

    @Test func aThinStepInsideTheWindowMarksTheWholeMean() throws {
        let curve = KaplanMeier.estimate(
            for: try Samples.mixed(returned: [1, 1, 1, 1, 1, 1, 7], waiting: [9]),
            settings: CurveSettings(minimumEvents: 1, minimumAtRiskForBand: 5)
        )
        let wide = try RestrictedMean.over(
            curve, horizon: 9, settings: CurveSettings(minimumEvents: 1, minimumAtRiskForBand: 5)
        )
        #expect(!wide.bandReliable)
        #expect(wide.summary.hasSuffix("(thin)"))

        let narrow = try RestrictedMean.over(
            curve, horizon: 3, settings: CurveSettings(minimumEvents: 1, minimumAtRiskForBand: 5)
        )
        #expect(narrow.bandReliable)
    }

    /// A step where every request at risk resolved contributes no variance: `n - d` is zero and the
    /// weight is undefined, so the term is skipped rather than divided by zero.
    @Test func aStepThatEmptiesTheRiskSetAddsNoVariance() throws {
        let curve = KaplanMeier.estimate(for: try Samples.allReturned([3, 3]), settings: Samples.permissive)
        let mean = try RestrictedMean.over(curve, horizon: 3, settings: Samples.permissive)
        #expect(rounded(mean.value, 6) == 3.0)
        #expect(mean.standardError == 0)
    }

    @Test func theInnerAreaStartsFromTheStepItIsWeighting() throws {
        let curve = KaplanMeier.estimate(
            for: try Samples.mixed(returned: [2, 4], waiting: [8, 8]),
            settings: Samples.permissive
        )
        // From t2 the curve sits at 0.75 until t4, then at 0.5 until t8: 0.75x2 + 0.5x4 = 3.5.
        #expect(rounded(RestrictedMean.areaFrom(2, points: curve.points, horizon: 8), 6) == 3.5)
        // From t0 the whole area: 1x2 + 0.75x2 + 0.5x4 = 5.5.
        #expect(rounded(RestrictedMean.stepArea(points: curve.points, horizon: 8), 6) == 5.5)
    }
}
