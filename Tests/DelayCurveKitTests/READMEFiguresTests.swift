import Foundation
import Testing
@testable import DelayCurveKit

/// Every figure the README quotes, rebuilt from the package rather than read from the demo.
///
/// The generator here is a reconstruction on purpose. If this suite imported the demo's own
/// fixtures it would only prove the demo agrees with itself, and every number in the README would
/// be free to move without anything noticing.
@Suite("README figures")
struct READMEFiguresTests {
    /// "the log-rank returns p 0.1514 on two classes the restricted-mean difference separates at
    /// p 0.0000"
    @Test func partDsTwoTestsDisagreeByTheQuotedMargin() throws {
        let steady = try Samples.panel(count: 240, cutoff: 26, seed: 8_270_101) {
            $0.exponential(rate: 1.0 / 11.0)
        }
        let batched = try Samples.panel(count: 240, cutoff: 26, seed: 8_270_202) {
            $0.weibull(shape: 6.0, scale: 11.8)
        }
        let sweep = HorizonSweep.across(steady, batched)
        #expect(rounded(sweep.logRank.pValue, 4) == 0.1514)

        let widest = try #require(sweep.widest)
        #expect(widest.horizon == 15)
        #expect(rounded(widest.difference, 4) == -2.5818)
        #expect(rounded(widest.pValue, 4) == 0.0000)
        #expect(sweep.separatingHorizons.count == 14)
        #expect(sweep.entries.count == 15)
        #expect(!sweep.cancelsAtWidestHorizon)
    }

    /// "The curve stops at 0.1153 and returns nil from t21 onward... over [0, 20] it returns
    /// 9.4930, marked thin."
    @Test func partCsBoundaryFiguresHold() throws {
        let sample = try mixturePanel(cutoff: 20)
        let curve = KaplanMeier.estimate(for: sample)

        #expect(sample.returnedCount == 137)
        #expect(sample.outstandingCount == 99)
        #expect(curve.supportLimit == 20)
        #expect(!curve.isProper)
        #expect(rounded(curve.survivalAtSupport, 4) == 0.1153)
        #expect(curve.survival(at: 20) != nil)
        #expect(curve.survival(at: 21) == nil)

        let mean = try RestrictedMean.over(curve, horizon: 20)
        #expect(rounded(mean.value, 4) == 9.4930)
        #expect(!mean.bandReliable)
        #expect(throws: DelayCurveError.horizonBeyondSupport(horizon: 30, support: 20)) {
            try RestrictedMean.over(curve, horizon: 30)
        }
    }

    /// "The curve estimates 25 steps" on the panel `DelayShapeKit` declined.
    @Test func partBsCurveHasTheQuotedShape() throws {
        let sample = try mixturePanel(cutoff: 34)
        let curve = KaplanMeier.estimate(for: sample)
        #expect(sample.returnedCount == 293)
        #expect(sample.outstandingCount == 107)
        #expect(curve.points.count == 25)
        #expect(curve.supportLimit == 32)
        #expect(curve.isProper)
    }

    /// "It does, to 0.000000 at every one of 38 ticks."
    @Test func partAsControlIsZeroToSixPlaces() throws {
        var random = TestRandom(seed: 20_260_827)
        let delays = (0..<200).map { _ in max(1, Int(random.exponential(rate: 0.15).rounded(.up))) }
        let curve = KaplanMeier.estimate(for: try Samples.allReturned(delays), settings: Samples.permissive)

        #expect(delays.reduce(0, max) == 38)
        for tick in 1...38 {
            let estimated = try #require(curve.survival(at: tick))
            #expect(rounded(abs(estimated - Samples.empiricalSurvival(delays, at: tick)), 6) == 0)
        }
    }

    /// The demo's mixture: a fast path answering in a few ticks behind a batch that does not run
    /// until tick 12.
    private func mixturePanel(cutoff: Int) throws -> CurveSample {
        try Samples.panel(count: 400, cutoff: 34, readAt: cutoff, seed: 8_270_001) { random in
            random.uniform() < 0.6
                ? 2 + random.exponential(rate: 0.45)
                : 12 + random.exponential(rate: 0.18)
        }
    }
}
