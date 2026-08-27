import DelayCurveKit
import DelayCurveShape
import DelayShapeKit
import Foundation

/// Part B — the sample yesterday's package correctly declined.
///
/// `DelayShapeKit` fits four families and checks the winner against the data before handing it
/// back. On 2026-08-26 both consumers produced the same marginal sample — a mixture of two
/// *shifted* exponentials, one fast batch and one slow one — which none of the four families
/// covers, and the package declined. Declining was right. It was also the end of the road: a
/// correction that needs a survival curve got nothing.
///
/// This is the same sample handed to an estimator that assumes no family at all.
enum MixtureScenario {
    static let cutoff = 34

    static func requests() -> [GeneratedRequest] {
        Fixtures.population(count: 400, cutoff: cutoff, seed: 8_270_001) { random in
            // Two verifiers behind one queue: a fast path that answers in a few ticks, and a batch
            // that does not run until tick 12 and then takes its time.
            random.uniform() < 0.6
                ? random.shiftedExponential(shift: 2, rate: 0.45)
                : random.shiftedExponential(shift: 12, rate: 0.18)
        }
    }

    static func run(_ population: [GeneratedRequest]) throws -> [String] {
        var lines = Render.heading("PART B — a mixture no family covers, read at t\(cutoff)")

        let shapeSample = try Fixtures.shapeSample(population, cutoff: cutoff)
        let shapeReport = ShapeReport.make(for: shapeSample)
        let curveSample = try Fixtures.curveSample(population, cutoff: cutoff)
        let curveReport = CurveReport.make(for: curveSample)

        lines.append("panel               \(curveSample.count) requests, "
            + "\(curveSample.returnedCount) back, \(curveSample.outstandingCount) waiting")
        lines.append("")
        lines.append("DelayShapeKit       \(shapeReport.verdict)")
        lines.append("DelayCurveKit       \(curveReport.verdict)")

        guard let curve = curveReport.curve, let ranking = shapeReport.ranking else {
            lines.append("Neither package produced anything to compare.")
            return lines
        }

        let best = ranking.best
        let agreement = ShapeAgreement.between(shape: best.shape, curve: curve)
        lines.append("")
        lines.append("best-ranked family  \(best.shape)")
        lines.append("family vs curve     \(agreement.summary)")
        lines.append("")

        let widths = [6, 10, 10, 10, 10]
        lines.append(contentsOf: Render.header(
            ["tick", "truth", "curve", "family", "curve-err"], widths: widths
        ))
        for tick in stride(from: 4, through: cutoff, by: 5) {
            let truth = Fixtures.trueSurvival(population, at: tick)
            let estimated = curve.survival(at: tick)
            lines.append(Render.row([
                "t\(tick)",
                Render.number(truth),
                Render.optional(estimated),
                Render.number(best.shape.survival(after: Double(tick))),
                estimated.map { Render.signed($0 - truth) } ?? "n/a"
            ], widths: widths))
        }

        lines.append("")
        lines.append("The family is a formula, so it answers at every tick. It is also the wrong")
        lines.append("formula, and the column above shows where. The curve assumes nothing and")
        lines.append("tracks the truth wherever the data reaches.")
        return lines
    }
}
