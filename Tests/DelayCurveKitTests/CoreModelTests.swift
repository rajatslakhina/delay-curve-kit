import Foundation
import Testing
@testable import DelayCurveKit

@Suite("Observations")
struct CurveObservationTests {
    @Test func aReturnedLabelCarriesItsDelayAndItsTime() throws {
        let observation = try CurveObservation.makeReturned(afterTicks: 4)
        #expect(observation.isReturned)
        #expect(observation.delay == 4)
        #expect(observation.time == 4)
        #expect(observation.description == "returned at 4")
    }

    @Test func anOutstandingRequestCarriesOnlyItsWait() throws {
        let observation = try CurveObservation.makeOutstanding(forTicks: 7)
        #expect(!observation.isReturned)
        #expect(observation.delay == nil)
        #expect(observation.time == 7)
        #expect(observation.description == "outstanding for 7")
    }

    @Test func aLabelCannotArriveBeforeTheFirstTick() {
        #expect(throws: DelayCurveError.nonPositiveDelay(0)) {
            try CurveObservation.makeReturned(afterTicks: 0)
        }
    }

    @Test func aRequestCannotHaveWaitedNegativeTicks() {
        #expect(throws: DelayCurveError.negativeWait(-1)) {
            try CurveObservation.makeOutstanding(forTicks: -1)
        }
    }

    @Test func aRequestReadTheTickItWasAdmittedHasWaitedNothingYet() throws {
        let observation = try CurveObservation.makeOutstanding(forTicks: 0)
        #expect(observation.time == 0)
    }
}

@Suite("Samples")
struct CurveSampleTests {
    @Test func aSampleKnowsItsSupportAndWhetherItEndsWithALabel() throws {
        let sample = try Samples.mixed(returned: [2, 5, 5], waiting: [3])
        #expect(sample.count == 4)
        #expect(sample.returnedCount == 3)
        #expect(sample.outstandingCount == 1)
        #expect(sample.supportLimit == 5)
        #expect(sample.endsWithEvent)
        #expect(sample.distinctEventTimes == 2)
        #expect(rounded(sample.censoredShare, 4) == 0.25)
        #expect(rounded(sample.naiveMeanReturnedDelay, 4) == 4.0)
    }

    @Test func aSampleWhoseLastObservationIsAWaitDoesNotEndWithAnEvent() throws {
        let sample = try Samples.mixed(returned: [2, 3], waiting: [9])
        #expect(sample.supportLimit == 9)
        #expect(!sample.endsWithEvent)
    }

    @Test func aSampleWithNothingBackIsRefused() {
        #expect(throws: DelayCurveError.noReturnedLabels) {
            try CurveSample([.outstanding(forTicks: 3), .outstanding(forTicks: 8)])
        }
    }

    @Test func anEmptySampleIsRefusedByTheSameGuard() {
        #expect(throws: DelayCurveError.noReturnedLabels) {
            try CurveSample([])
        }
    }
}

@Suite("Settings")
struct CurveSettingsTests {
    @Test func settingsClampRatherThanThrow() {
        let settings = CurveSettings(minimumEvents: 0, minimumAtRiskForBand: -4, confidenceZ: -1)
        #expect(settings.minimumEvents == 1)
        #expect(settings.minimumAtRiskForBand == 1)
        #expect(settings.confidenceZ == 0)
    }

    @Test func theStandardSettingsAreTheDocumentedOnes() {
        #expect(CurveSettings.standard.minimumEvents == 10)
        #expect(CurveSettings.standard.minimumAtRiskForBand == 5)
        #expect(CurveSettings.standard.confidenceZ == 1.96)
    }
}

@Suite("Errors")
struct DelayCurveErrorTests {
    @Test func everyErrorSaysWhatWentWrong() {
        #expect(DelayCurveError.nonPositiveDelay(0).description
            == "a label cannot arrive in tick 0; the first tick a delay can land in is 1")
        #expect(DelayCurveError.negativeWait(-2).description
            == "a request cannot have been outstanding for -2 ticks")
        #expect(DelayCurveError.noReturnedLabels.description
            == "no labels came back; a product-limit estimate of nothing is the prior, not an estimate")
        #expect(DelayCurveError.nonPositiveHorizon(0).description
            == "a restricted mean needs a horizon above zero, not 0")
        #expect(DelayCurveError.horizonBeyondSupport(horizon: 12, support: 8).description
            == "horizon 12 runs past the last observation at 8; this estimator does not extrapolate")
    }
}

@Suite("Formatting")
struct FormattingTests {
    @Test func figuresRenderAtFixedPrecision() {
        #expect(Formatting.number(0.123456, places: 4) == "0.1235")
        #expect(Formatting.percent(0.5) == "50.00%")
        #expect(Formatting.signed(1.5, places: 2) == "+1.50")
        #expect(Formatting.signed(-1.5, places: 2) == "-1.50")
    }
}

@Suite("Normal tail")
struct NormalTests {
    @Test func theStandardNormalHasItsTextbookValues() {
        #expect(rounded(Normal.cdf(0), 6) == 0.5)
        #expect(rounded(Normal.cdf(1.96), 4) == 0.975)
        #expect(rounded(Normal.twoSidedP(z: 1.96), 4) == 0.05)
        #expect(rounded(Normal.twoSidedP(z: 0), 6) == 1.0)
    }

    @Test func chiSquareOnOneDegreeIsTheSquaredNormalTail() {
        #expect(rounded(Normal.chiSquareOneDegreeP(3.8416), 4) == 0.05)
        #expect(rounded(Normal.chiSquareOneDegreeP(0), 6) == 1.0)
    }
}
