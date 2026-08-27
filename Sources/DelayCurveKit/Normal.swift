import Foundation

/// The two tail probabilities this package needs, computed from `erf` so that every p-value it
/// prints is deterministic and reproducible rather than sampled.
enum Normal {
    /// Standard normal cumulative distribution.
    static func cdf(_ value: Double) -> Double {
        0.5 * (1 + erf(value / 2.0.squareRoot()))
    }

    /// Two-sided p-value for a z statistic.
    static func twoSidedP(z: Double) -> Double {
        2 * (1 - cdf(abs(z)))
    }

    /// Upper-tail probability of a chi-square statistic on one degree of freedom.
    ///
    /// One degree of freedom is the only case needed here, and it has a closed form through the
    /// normal tail — no incomplete gamma function, no series, nothing to converge.
    static func chiSquareOneDegreeP(_ statistic: Double) -> Double {
        twoSidedP(z: statistic.squareRoot())
    }
}
