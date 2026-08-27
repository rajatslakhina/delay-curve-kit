import DelayCurveKit
import DelayCurveShape
import DelayShapeKit
import Foundation

/// Part C — the edge of the data, with both packages still talking.
///
/// The same population as part B, read fourteen ticks earlier. That is the only change, and it is
/// the change that matters: at t20 more than a quarter of the requests have not reported, the curve
/// stops well above zero, and everything past the last observation is a question the data does not
/// answer.
///
/// A family answers it anyway. Not because the family is bad — because a formula is total, and
/// nothing in the fitting procedure distinguishes the region where it was constrained by
/// observations from the region where it was not.
enum BoundaryScenario {
    static let cutoff = 20

    static func run(_ population: [GeneratedRequest]) throws -> [String] {
        var lines = Render.heading("PART C — past the last observation, only one of them answers")

        let curveSample = try Fixtures.curveSample(population, cutoff: cutoff)
        let curve = KaplanMeier.estimate(for: curveSample)
        let shapeSample = try Fixtures.shapeSample(population, cutoff: cutoff)
        let shapeReport = ShapeReport.make(for: shapeSample)

        lines.append("panel               read at t\(cutoff): \(curveSample.returnedCount) back, "
            + "\(curveSample.outstandingCount) waiting")
        lines.append("support limit       t\(curve.supportLimit)")
        lines.append("curve at support    \(Render.number(curve.survivalAtSupport))"
            + (curve.isProper ? " (proper)" : " — it stops here, above zero"))
        lines.append("DelayShapeKit       \(shapeReport.verdict)")

        guard let ranking = shapeReport.ranking else {
            lines.append("No ranking to compare against.")
            return lines
        }
        let shape = ranking.best.shape
        lines.append("best-ranked family  \(shape)")
        lines.append("")

        let span = ShapeAgreement.extrapolation(
            shape: shape, curve: curve, from: curve.supportLimit - 4, to: curve.supportLimit + 10
        )
        lines.append(contentsOf: table(span, population: population))
        lines.append("")
        lines.append("ticks the family answers alone: "
            + "\(span.filter(\.familyAloneHere).count) of \(span.count)")
        lines.append(contentsOf: try restrictedMeans(curve))
        lines.append("")
        lines.append("The family's answers past the boundary are not wrong because the family is")
        lines.append("bad. They are unfalsifiable: the panel it was fitted to does not contain one")
        lines.append("observation that could have contradicted them. The fam-err column is only")
        lines.append("computable here because this is a simulation and the truth was generated.")
        return lines
    }

    /// The boundary table, extracted so `run` stays inside the function-length limit rather than
    /// the limit being moved to accommodate it.
    private static func table(_ span: [ExtrapolatedTick], population: [GeneratedRequest]) -> [String] {
        let widths = [6, 10, 12, 10, 10]
        var rows = Render.header(["tick", "truth", "curve", "family", "fam-err"], widths: widths)
        for entry in span {
            let truth = Fixtures.trueSurvival(population, at: entry.tick)
            rows.append(Render.row([
                "t\(entry.tick)",
                Render.number(truth),
                Render.optional(entry.curve),
                Render.number(entry.family),
                Render.signed(entry.family - truth)
            ], widths: widths))
        }
        return rows
    }

    /// The same question asked twice: once inside the data, once past it.
    private static func restrictedMeans(_ curve: SurvivalCurve) throws -> [String] {
        var rows = ["", "restricted mean, asked for over two windows:"]
        let atSupport = try RestrictedMean.over(curve, horizon: curve.supportLimit)
        rows.append("  horizon \(curve.supportLimit)          \(atSupport.summary)")
        let beyond = curve.supportLimit + 10
        do {
            let mean = try RestrictedMean.over(curve, horizon: beyond)
            rows.append("  horizon \(beyond)          \(mean.summary)")
        } catch let error as DelayCurveError {
            rows.append("  horizon \(beyond)          refused — \(error)")
        }
        return rows
    }
}
