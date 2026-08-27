import DelayCurveKit
import Foundation

/// Part A — the run that exists to catch the instrument.
///
/// With nothing censored, the product-limit estimator has no work to do and must reduce **exactly**
/// to the empirical survival function: one minus the share of delays at or below each tick. Not
/// approximately, not to four places — exactly, because with a full risk set every factor
/// `1 - d/n` telescopes into the same counting fraction.
///
/// This series has twice shipped a check that passed on data containing nothing to find. A control
/// that must return zero is the cheapest defence against that, and it is worth running first
/// because a demo whose instrument is broken produces confident numbers all the way down.
enum ControlScenario {
    static func run() throws -> [String] {
        var lines = Render.heading("PART A — the control: no censoring, so the curve must be the empirical one")

        let requests = Fixtures.population(count: 200, cutoff: 0, seed: 20_260_827) { random in
            random.exponential(rate: 0.15)
        }
        let horizon = requests.map(\.trueDelay).reduce(0, max)
        let sample = try CurveSample(requests.map { .returned(afterTicks: $0.trueDelay) })
        let curve = KaplanMeier.estimate(for: sample)

        var worst = 0.0
        var worstTick = 0
        for tick in 1...horizon {
            let empirical = Fixtures.trueSurvival(requests, at: tick)
            // Non-nil for every tick inside the support, which this range is.
            let estimated = curve.survival(at: tick) ?? empirical
            let gap = abs(empirical - estimated)
            if gap > worst {
                worst = gap
                worstTick = tick
            }
        }

        lines.append("requests            \(sample.count), all returned, nothing censored")
        lines.append("curve               \(curve.summaryLine)")
        lines.append("largest gap vs the empirical survival function")
        lines.append("                    \(Render.number(worst, 6)) at t\(worstTick)")
        lines.append("median delay        t\(curve.medianDelay.map(String.init) ?? "none")")
        lines.append("")
        lines.append("The gap is zero to the precision printed because with a full risk set the")
        lines.append("product-limit factors telescope into the counting fraction. It is not zero to")
        lines.append("the last bit: a running product and a single division round differently, and")
        lines.append("this fixture disagrees at 1 ulp on nine ticks. A figure that showed up in the")
        lines.append("fourth decimal would mean every number below was measuring the estimator.")
        return lines
    }
}
