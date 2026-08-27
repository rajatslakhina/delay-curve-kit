import Foundation

/// The product-limit estimator, and the convention in it that is a decision rather than arithmetic.
///
/// **Ties are pooled, and pooling is exact rather than convenient.** Delays here are whole ticks, so
/// several labels landing in the same tick is the normal case. All of them see one risk set and
/// produce a single factor `1 - d/n`. The obvious worry is that this approximates something —
/// that feeding the labels through one at a time, shrinking the risk set between them, would be
/// more careful. It would not, and the reason is worth writing down because it is the kind of thing
/// that otherwise gets re-derived nervously every time somebody reads the loop: the sequential
/// product telescopes onto the pooled one exactly, `∏(n-i-1)/(n-i) = (n-d)/n`, and so does
/// Greenwood's sum, `Σ 1/((n-i)(n-i-1)) = d/(n(n-d))`. Pooling is the same number computed once.
/// `tiedLabelsPoolExactlyAsTheyWouldSequentially` asserts both halves.
///
/// **A request censored at tick `t` is at risk for tick `t`.** This one does change the answer. The
/// request was still waiting when the panel was read, so it was waiting *through* the tick it was
/// read in, and it leaves afterwards. Removing it before the tick resolves would discard the only
/// evidence a censored request carries — that the delay was at least this long — and bias survival
/// downward at every tick where a label and a cutoff coincide.
public enum KaplanMeier {
    /// Estimate the curve. Total: every valid sample has one, including samples too small to be
    /// worth reading, which is what `CurveSettings.minimumEvents` and `CurveReport` are for.
    public static func estimate(for sample: CurveSample, settings: CurveSettings = .standard) -> SurvivalCurve {
        let times = Set(sample.observations.map(\.time)).sorted()
        var survival = 1.0
        var greenwood = 0.0
        var points: [SurvivalPoint] = []

        for time in times {
            let atRisk = sample.observations.filter { $0.time >= time }.count
            let events = sample.observations.filter { $0.isReturned && $0.time == time }.count
            guard events > 0 else { continue }
            let censored = sample.observations.filter { !$0.isReturned && $0.time == time }.count

            survival *= 1 - Double(events) / Double(atRisk)
            if events < atRisk {
                greenwood += Double(events) / (Double(atRisk) * Double(atRisk - events))
            }

            let band = confidenceBand(survival: survival, greenwood: greenwood, z: settings.confidenceZ)
            points.append(
                SurvivalPoint(
                    time: time,
                    atRisk: atRisk,
                    events: events,
                    censored: censored,
                    survival: survival,
                    standardError: band.standardError,
                    lower: band.lower,
                    upper: band.upper,
                    bandReliable: atRisk >= settings.minimumAtRiskForBand
                )
            )
        }

        return SurvivalCurve(
            points: points,
            supportLimit: sample.supportLimit,
            isProper: sample.endsWithEvent,
            sampleSize: sample.count,
            eventCount: sample.returnedCount
        )
    }

    /// Greenwood's standard error, and a band built on the log-log scale rather than the linear one.
    ///
    /// The linear band `S ± z·SE` is the textbook first thing and it is wrong at the ends: near the
    /// top it reaches above 1 and near the bottom below 0, which are not possible values for a share
    /// still outstanding. Transforming to `log(-log S)`, building a symmetric interval there, and
    /// transforming back keeps the band inside `(0, 1)` by construction — no clamping, so no
    /// silently squashed interval pretending to be a measured one.
    static func confidenceBand(survival: Double, greenwood: Double, z: Double) -> Band {
        guard survival > 0 else {
            // Every request at risk reported in the same tick. Survival is exactly zero and so is
            // the interval around it; there is no uncertainty about a distribution that has ended.
            return Band(standardError: 0, lower: 0, upper: 0)
        }
        let scale = sqrt(greenwood) / abs(log(survival))
        return Band(
            standardError: survival * sqrt(greenwood),
            lower: pow(survival, exp(z * scale)),
            upper: pow(survival, exp(-z * scale))
        )
    }

    /// The three numbers a band is, named rather than positional.
    struct Band {
        let standardError: Double
        let lower: Double
        let upper: Double
    }
}
