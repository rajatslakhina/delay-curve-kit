import DelayCurveKit
import Foundation

/// Part D — two classes that agree about their average and about nothing else.
///
/// Both classes here take about eleven ticks on average. One is memoryless: labels trickle back
/// from the first tick and a few stragglers run very long. The other is a batch that answers almost
/// nothing early and then nearly everything at once. Their survival curves cross.
///
/// The log-rank test is the standard way to ask whether two survival curves differ, and it sums
/// signed contributions across event times with uniform weights. Crossing is the one geometry that
/// makes that sum cancel, and it does: the test reports no difference between these two.
///
/// The difference in restricted means does not cancel here, and the honest reason is worth stating
/// rather than claiming a virtue. Area is not sign-free either — two crossing curves can enclose
/// equal areas, and `HorizonSweepTests` builds exactly that pair by hand. What protects the
/// comparison on this panel is that the shared window closes at the earlier of the two supports,
/// which arrives long before the areas equalise. That is a fact about censoring, not a property of
/// the statistic, so the sweep asks at every horizon instead of trusting the widest one.
enum CrossingScenario {
    static let cutoff = 26

    static func run() throws -> [String] {
        var lines = Render.heading("PART D — crossing hazards, and the summary that can cancel")

        let steady = Fixtures.population(count: 240, cutoff: cutoff, seed: 8_270_101) { random in
            random.exponential(rate: 1.0 / 11.0)
        }
        let batched = Fixtures.population(count: 240, cutoff: cutoff, seed: 8_270_202) { random in
            random.weibull(shape: 6.0, scale: 11.8)
        }
        let steadySample = try Fixtures.curveSample(steady, cutoff: cutoff)
        let batchedSample = try Fixtures.curveSample(batched, cutoff: cutoff)

        lines.append(contentsOf: curves(steadySample, batchedSample))

        let sweep = HorizonSweep.across(steadySample, batchedSample)
        lines.append("")
        lines.append("log-rank                \(sweep.logRank.summary)")
        if let widest = sweep.widest {
            lines.append("RMST at widest horizon  \(widest.summary)")
        }
        if let strongest = sweep.strongest {
            lines.append("RMST at its best        \(strongest.summary)")
        }
        lines.append("horizons that separate  \(sweep.separatingHorizons.count) of \(sweep.entries.count)")
        lines.append("cancels at the widest   \(sweep.cancelsAtWidestHorizon)")
        lines.append("")
        lines.append(contentsOf: sweepTable(sweep))

        lines.append("")
        lines.append("The gap column changes sign — that is the crossing, and it is what the")
        lines.append("log-rank statistic sums to nothing. The diff column does not change sign,")
        lines.append("because the shared window closes before the areas can equalise. The")
        lines.append("cancellation flag above is false: the guard did not fire on this data. It is")
        lines.append("printed anyway, because a guard that only ever appears when it trips is")
        lines.append("indistinguishable from a guard that was never wired up.")
        return lines
    }

    private static func curves(_ first: CurveSample, _ second: CurveSample) -> [String] {
        let steadyCurve = KaplanMeier.estimate(for: first)
        let batchedCurve = KaplanMeier.estimate(for: second)
        let widths = [6, 12, 12, 10]
        var rows = Render.header(["tick", "steady", "batched", "gap"], widths: widths)
        let limit = min(steadyCurve.supportLimit, batchedCurve.supportLimit)
        for tick in stride(from: 2, through: limit, by: 2) {
            let left = steadyCurve.survival(at: tick)
            let right = batchedCurve.survival(at: tick)
            rows.append(Render.row([
                "t\(tick)",
                Render.optional(left),
                Render.optional(right),
                zip(left, right).map { Render.signed($0 - $1) } ?? "n/a"
            ], widths: widths))
        }
        return rows
    }

    private static func sweepTable(_ sweep: HorizonSweep) -> [String] {
        let widths = [6, 10, 10, 11, 10, 6]
        var rows = Render.header(["horiz", "steady", "batched", "diff", "p", "sep"], widths: widths)
        for entry in sweep.entries where entry.horizon % 2 == 0 {
            rows.append(Render.row([
                "h\(entry.horizon)",
                Render.number(entry.first, 3),
                Render.number(entry.second, 3),
                Render.signed(entry.difference),
                Render.number(entry.pValue),
                entry.separates(at: sweep.alpha) ? "yes" : "no"
            ], widths: widths))
        }
        return rows
    }
}
