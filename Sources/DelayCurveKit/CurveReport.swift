import Foundation

/// Everything the package concluded about one panel, rendered the same way every time.
public struct CurveReport: Sendable, Hashable {
    public let verdict: CurveVerdict
    public let sampleSize: Int
    public let returnedCount: Int
    public let outstandingCount: Int
    public let censoredShare: Double

    /// Mean of the delays that came back, carried so the report can show what ignoring the
    /// censored half would have concluded.
    public let naiveMeanReturnedDelay: Double

    /// Restricted mean over the whole support, when there is a curve to take one of.
    public let restrictedMean: RestrictedMean?

    public init(
        verdict: CurveVerdict,
        sampleSize: Int,
        returnedCount: Int,
        outstandingCount: Int,
        censoredShare: Double,
        naiveMeanReturnedDelay: Double,
        restrictedMean: RestrictedMean?
    ) {
        self.verdict = verdict
        self.sampleSize = sampleSize
        self.returnedCount = returnedCount
        self.outstandingCount = outstandingCount
        self.censoredShare = censoredShare
        self.naiveMeanReturnedDelay = naiveMeanReturnedDelay
        self.restrictedMean = restrictedMean
    }

    public var curve: SurvivalCurve? {
        verdict.curve
    }

    /// How much longer the restricted mean says a delay runs than the returned labels alone
    /// suggested, over the same window.
    ///
    /// `nil` where there is no curve. Positive is the normal direction and the reason the package
    /// exists: the labels back early are the fast ones, so their average understates the delay.
    public var correctionOverNaive: Double? {
        restrictedMean.map { $0.value - naiveMeanReturnedDelay }
    }

    public static func make(for sample: CurveSample, settings: CurveSettings = .standard) -> CurveReport {
        let verdict: CurveVerdict
        var restricted: RestrictedMean?
        if sample.returnedCount >= settings.minimumEvents {
            let curve = KaplanMeier.estimate(for: sample, settings: settings)
            verdict = .estimated(curve)
            restricted = RestrictedMean.unchecked(curve, horizon: curve.supportLimit, settings: settings)
        } else {
            verdict = .insufficientEvents(returned: sample.returnedCount, required: settings.minimumEvents)
        }
        return CurveReport(
            verdict: verdict,
            sampleSize: sample.count,
            returnedCount: sample.returnedCount,
            outstandingCount: sample.outstandingCount,
            censoredShare: sample.censoredShare,
            naiveMeanReturnedDelay: sample.naiveMeanReturnedDelay,
            restrictedMean: restricted
        )
    }

    public var lines: [String] {
        var output = [
            "requests           \(sampleSize) (\(returnedCount) back, \(outstandingCount) waiting)",
            "censored share     \(Formatting.percent(censoredShare))",
            "verdict            \(verdict)"
        ]
        if let restricted = restrictedMean {
            output.append("naive mean delay   \(Formatting.number(naiveMeanReturnedDelay, places: 4)) ticks")
            output.append("restricted mean    \(restricted.summary)")
            let correction = restricted.value - naiveMeanReturnedDelay
            output.append("correction         \(Formatting.signed(correction, places: 4)) ticks")
        }
        if let curve {
            let boundary = curve.isProper ? "0.0000 (every request reported)" : "undefined"
            output.append("beyond t\(curve.supportLimit)          \(boundary)")
        }
        return output
    }
}
