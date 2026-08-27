import DelayCurveKit
import DelayCurveShape
import DelayShapeKit
import Foundation
import Testing

@Suite("Shape agreement")
struct ShapeAgreementTests {
    /// A family fitted to the data it came from should track the curve closely; the residual gap
    /// is sampling noise rather than misspecification.
    @Test func aFamilyThatMatchesTheDataAgreesWithTheCurve() throws {
        var random = TestRandom(seed: 7_001)
        let delays = (0..<300).map { _ in max(1, Int(random.exponential(rate: 0.2).rounded(.up))) }
        let curve = KaplanMeier.estimate(
            for: try Samples.allReturned(delays), settings: Samples.permissive
        )
        let shape = try DelayShape.makeExponential(rate: 0.2)
        let agreement = ShapeAgreement.between(shape: shape, curve: curve)
        #expect(agreement.maxDivergence < 0.1)
        #expect(agreement.meanDivergence < 0.05)
        #expect(agreement.supportLimit == curve.supportLimit)
        #expect(agreement.curveIsProper)
        #expect(agreement.summary.hasPrefix("max gap "))
    }

    /// A family that is wrong about the shape diverges, and the divergence has a location.
    @Test func aFamilyWithTheWrongShapeDivergesSomewhereSpecific() throws {
        // Delays that cannot arrive before tick 10, held against a family that expects most of
        // them in the first few ticks.
        let curve = KaplanMeier.estimate(
            for: try Samples.allReturned(Array(repeating: 10, count: 10) + Array(11...20)),
            settings: Samples.permissive
        )
        let shape = try DelayShape.makeExponential(rate: 0.5)
        let agreement = ShapeAgreement.between(shape: shape, curve: curve)
        #expect(agreement.maxDivergence > 0.5)
        #expect(agreement.divergenceTick < 10)
    }

    /// The asymmetry the bridge exists to show: past the boundary the family answers and the curve
    /// does not.
    @Test func pastTheBoundaryOnlyTheFamilyIsStillTalking() throws {
        let curve = KaplanMeier.estimate(
            for: try Samples.mixed(returned: Array(1...12), waiting: [16]),
            settings: Samples.permissive
        )
        let shape = try DelayShape.makeExponential(rate: 0.1)
        let span = ShapeAgreement.extrapolation(shape: shape, curve: curve, from: 14, to: 20)

        #expect(span.count == 7)
        #expect(span.allSatisfy { $0.family > 0 })
        #expect(span.filter(\.familyAloneHere).count == 4)
        let inside = try #require(span.first { $0.tick == 16 })
        #expect(inside.curve != nil)
        #expect(!inside.familyAloneHere)
        let outside = try #require(span.first { $0.tick == 17 })
        #expect(outside.curve == nil)
        #expect(outside.familyAloneHere)
    }

    @Test func aProperCurveKeepsAnsweringZeroPastItsSupport() throws {
        let curve = KaplanMeier.estimate(
            for: try Samples.allReturned(Array(1...10)), settings: Samples.permissive
        )
        let shape = try DelayShape.makeExponential(rate: 0.2)
        let span = ShapeAgreement.extrapolation(shape: shape, curve: curve, from: 11, to: 13)
        #expect(span.allSatisfy { $0.curve == 0 })
        #expect(span.allSatisfy { !$0.familyAloneHere })
    }

    /// A curve built by hand with no steps and no support. The readers have to survive it because
    /// the initialiser is public and "nothing has resolved yet" is a real state.
    @Test func aCurveWithNoSupportYieldsNoAgreementRatherThanACrash() throws {
        let curve = SurvivalCurve(
            points: [], supportLimit: 0, isProper: false, sampleSize: 0, eventCount: 0
        )
        let shape = try DelayShape.makeExponential(rate: 0.2)
        let agreement = ShapeAgreement.between(shape: shape, curve: curve)
        #expect(agreement.maxDivergence == 0)
        #expect(agreement.divergenceTick == 1)
        #expect(agreement.meanDivergence == 0)
        #expect(!agreement.curveIsProper)
    }

    @Test func anExtrapolatedTickCanBeBuiltDirectly() {
        let entry = ExtrapolatedTick(tick: 9, family: 0.4, curve: nil)
        #expect(entry.tick == 9)
        #expect(entry.family == 0.4)
        #expect(entry.familyAloneHere)
    }
}
