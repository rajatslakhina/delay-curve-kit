import Foundation
import Testing
@testable import DelayCurveKit

@Suite("Horizon sweep")
struct HorizonSweepTests {
    /// The case the sweep exists for, built by hand because six random fixtures failed to produce
    /// it and the demo says so.
    ///
    /// Class A returns one label per tick for twenty ticks. Class B returns nineteen of its twenty
    /// at t10 and the last at t20. Over `[0, 20]` both enclose an area of exactly 10.5 — A by
    /// `(20+19+...+1)/20`, B by `1x10 + 0.05x10` — so the difference at the widest horizon is zero
    /// and the comparison reports a match. Over `[0, 5]` A has already lost a quarter of its
    /// requests and B has lost none.
    ///
    /// A caller who asked once, at the obvious horizon, would have concluded these two classes
    /// return at the same speed. They agree about their average and about nothing else.
    @Test func aDifferenceThatCancelsAtTheWidestHorizonIsVisibleAtANarrowerOne() throws {
        let steady = try Samples.allReturned(Array(1...20))
        let batched = try Samples.allReturned(Array(repeating: 10, count: 19) + [20])
        let sweep = HorizonSweep.across(steady, batched)

        #expect(sweep.entries.count == 20)
        let widest = try #require(sweep.widest)
        #expect(widest.horizon == 20)
        #expect(rounded(widest.first, 6) == 10.5)
        #expect(rounded(widest.second, 6) == 10.5)
        #expect(rounded(widest.difference, 6) == 0)
        #expect(!widest.separates(at: 0.05))

        let narrow = try #require(sweep.entries.first { $0.horizon == 5 })
        #expect(rounded(narrow.first, 6) == 4.5)
        #expect(rounded(narrow.second, 6) == 5.0)
        #expect(rounded(narrow.difference, 6) == -0.5)
        #expect(narrow.separates(at: 0.05))

        #expect(sweep.cancelsAtWidestHorizon)
        #expect(!sweep.separatingHorizons.isEmpty)
    }

    @Test func theStrongestHorizonIsTheOneWithTheSmallestP() throws {
        let fast = try Samples.panel(count: 140, cutoff: 20, seed: 51) { $0.exponential(rate: 0.35) }
        let slow = try Samples.panel(count: 140, cutoff: 20, seed: 52) { $0.exponential(rate: 0.10) }
        let sweep = HorizonSweep.across(fast, slow)
        let strongest = try #require(sweep.strongest)
        for entry in sweep.entries {
            #expect(strongest.pValue <= entry.pValue)
        }
        #expect(!sweep.cancelsAtWidestHorizon)
        #expect(sweep.alpha == 0.05)
    }

    @Test func twoClassesDrawnTheSameWayNeverSeparateAndNothingCancels() throws {
        let first = try Samples.allReturned(Array(1...20))
        let second = try Samples.allReturned(Array(1...20))
        let sweep = HorizonSweep.across(first, second)
        #expect(sweep.separatingHorizons.isEmpty)
        #expect(!sweep.cancelsAtWidestHorizon)
    }

    @Test func aSweepCarriesTheLogRankItCannotReplace() throws {
        let steady = try Samples.panel(count: 240, cutoff: 26, seed: 8_270_101) {
            $0.exponential(rate: 1.0 / 11.0)
        }
        let batched = try Samples.panel(count: 240, cutoff: 26, seed: 8_270_202) {
            $0.weibull(shape: 6.0, scale: 11.8)
        }
        let sweep = HorizonSweep.across(steady, batched)
        #expect(sweep.logRank.pValue > 0.05)
        #expect(sweep.separatingHorizons.count > sweep.entries.count / 2)
    }

    /// A sweep built by hand with no horizons in it. `across` cannot produce one — its range is
    /// always at least a single horizon — but the initialiser is public and an empty sweep is the
    /// honest representation of "there was nothing to ask about", so the readers have to survive it
    /// rather than reporting a cancellation nobody measured.
    @Test func anEmptySweepReportsNoCancellationRatherThanGuessing() {
        let sweep = HorizonSweep(
            entries: [],
            logRank: LogRank(observed: 0, expected: 0, variance: 0, statistic: 0, pValue: 1),
            alpha: 0.05
        )
        #expect(sweep.widest == nil)
        #expect(sweep.strongest == nil)
        #expect(sweep.separatingHorizons.isEmpty)
        #expect(!sweep.cancelsAtWidestHorizon)
    }

    @Test func anEntrySummarisesItself() {
        let entry = SweepEntry(
            horizon: 7, first: 3.0, second: 4.5, difference: -1.5, standardError: 0.5, pValue: 0.0027
        )
        #expect(entry.summary == "h7: -1.5000 p 0.0027")
        #expect(entry.separates(at: 0.05))
        #expect(!entry.separates(at: 0.001))
    }

    /// Two classes whose every step empties its own risk set leave nothing to divide by.
    @Test func aSweepWithNoVarianceReportsNoSeparation() throws {
        let first = try Samples.allReturned(Array(repeating: 6, count: 14))
        let second = try Samples.allReturned(Array(repeating: 6, count: 14))
        let sweep = HorizonSweep.across(first, second)
        #expect(sweep.entries.allSatisfy { $0.pValue == 1.0 })
    }

    /// A sweep across a pair whose shared support is a single tick still asks once.
    @Test func aSharedSupportOfOneTickStillProducesOneEntry() throws {
        let first = try Samples.allReturned(Array(repeating: 1, count: 12))
        let second = try Samples.allReturned(Array(repeating: 1, count: 12))
        let sweep = HorizonSweep.across(first, second)
        #expect(sweep.entries.count == 1)
        #expect(sweep.widest?.horizon == 1)
    }
}
