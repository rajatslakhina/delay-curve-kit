import DelayCurveKit
import Foundation

/// `DelayCurveKit` end to end.
///
/// The order is the argument. A points the estimator at data with a known answer and requires it to
/// return exactly that. B hands it the sample yesterday's package correctly refused. C walks off the
/// end of the data with both packages still talking. D shows the standard two-sample test failing on
/// the geometry this ecosystem actually produces. E shows where the confidence band stops deserving
/// the name.
@main
struct Demo {
    static func main() {
        var lines = [
            "DelayCurveKit — a delay curve with no family behind it, and a hard right edge",
            String(repeating: "=", count: 76),
            "",
            "DelayShapeKit asks which of four families your delays came from and declines when",
            "none of them fits. This asks nothing. It estimates the survival function directly",
            "from the labels that came back and the requests still waiting, and refuses to say",
            "anything at all about times past the last thing anybody observed."
        ]

        do {
            let mixture = MixtureScenario.requests()
            lines.append(contentsOf: try ControlScenario.run())
            lines.append(contentsOf: try MixtureScenario.run(mixture))
            lines.append(contentsOf: try BoundaryScenario.run(mixture))
            lines.append(contentsOf: try CrossingScenario.run())
            lines.append(contentsOf: try TailScenario.run())
        } catch {
            lines.append("")
            lines.append("demo failed: \(error)")
        }

        lines.append("")
        lines.append(String(repeating: "=", count: 76))
        lines.append("A family extrapolates because a formula is total. This does not, because a")
        lines.append("step function ends where the steps do. Neither is the safer default in")
        lines.append("general — but only one of them tells you which of its numbers you paid for.")
        print(lines.joined(separator: "\n"))
    }
}
