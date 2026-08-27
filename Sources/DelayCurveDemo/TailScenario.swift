import DelayCurveKit
import Foundation

/// Part E — where the band stops meaning what it says.
///
/// Greenwood's variance is the standard estimator for a product-limit curve and it is known to
/// understate the true variance in the tails, where the risk set has thinned to a handful. The
/// curve keeps producing numbers there. What it stops producing is numbers whose stated precision
/// is honest, and the difference is invisible unless something says so.
///
/// The package's answer is to mark those points rather than delete them, because a curve with its
/// tail quietly removed looks more certain than one that admits where it thinned.
enum TailScenario {
    static func run() throws -> [String] {
        var lines = Render.heading("PART E — the tail, where the band understates itself")

        let cutoff = 26
        let requests = Fixtures.population(count: 60, cutoff: cutoff, seed: 8_270_303) { random in
            random.exponential(rate: 0.11)
        }
        let sample = try Fixtures.curveSample(requests, cutoff: cutoff)
        let curve = KaplanMeier.estimate(for: sample)

        lines.append("panel               \(sample.count) requests, "
            + "\(sample.returnedCount) back, \(sample.outstandingCount) waiting")
        lines.append("curve               \(curve.summaryLine)")
        lines.append("")

        let widths = [6, 6, 5, 10, 10, 10, 8]
        lines.append(contentsOf: Render.header(
            ["tick", "atRisk", "d", "survival", "lower", "upper", "band"], widths: widths
        ))
        for point in curve.points {
            lines.append(Render.row([
                "t\(point.time)",
                "\(point.atRisk)",
                "\(point.events)",
                Render.number(point.survival),
                Render.number(point.lower),
                Render.number(point.upper),
                point.bandReliable ? "ok" : "thin"
            ], widths: widths))
        }

        lines.append("")
        lines.append("thin points         \(curve.thinPoints.count) of \(curve.points.count)")
        lines.append("")
        lines.append("Every band above sits inside (0, 1) without being clamped there, because it is")
        lines.append("built on the log(-log) scale and transformed back. A linear band would have")
        lines.append("run past 1 at the top of this curve and been squashed, and a squashed interval")
        lines.append("looks like a measured one.")
        return lines
    }
}
