import DelayCurveKit
import DelayShapeKit
import Foundation

/// Deterministic generator, so every figure this demo prints is the same on every machine.
struct DemoRandom {
    private var state: UInt64

    init(seed: UInt64) {
        state = seed
    }

    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }

    mutating func uniform() -> Double {
        (Double(next() >> 11) + 0.5) / Double(1 << 53)
    }

    mutating func exponential(rate: Double) -> Double {
        -log(uniform()) / rate
    }

    /// A delay that cannot arrive before `shift` ticks — a verifier that batches.
    mutating func shiftedExponential(shift: Double, rate: Double) -> Double {
        shift + exponential(rate: rate)
    }

    /// Weibull by inverse transform. Shape above 1 is a hazard that rises with age.
    mutating func weibull(shape: Double, scale: Double) -> Double {
        scale * pow(-log(uniform()), 1 / shape)
    }
}

/// One generated request: when it was admitted, and how long its label actually took.
struct GeneratedRequest {
    let admittedAt: Int
    let trueDelay: Int
}

enum Fixtures {
    /// A population read at `cutoff`, with admissions spread evenly across the window before it.
    ///
    /// The spread is what makes this a panel rather than a cohort. The oldest request has had the
    /// whole window to report and the newest has had one tick, so the amount of censoring varies
    /// across the sample exactly the way it does on a real audit read at a moment in time — and a
    /// mean of whatever came back is dominated by the requests that had longest to come back in.
    static func population(
        count: Int,
        cutoff: Int,
        seed: UInt64,
        draw: (inout DemoRandom) -> Double
    ) -> [GeneratedRequest] {
        var random = DemoRandom(seed: seed)
        return (0..<count).map { index in
            GeneratedRequest(
                admittedAt: cutoff > 0 ? index * cutoff / count : 0,
                trueDelay: max(1, Int(draw(&random).rounded(.up)))
            )
        }
    }

    /// The panel a `count`-request population presents at `cutoff`.
    ///
    /// Requests admitted after the read are not in it. That sounds obvious and was not: reading a
    /// population generated for a later cutoff at an earlier one silently clamped every
    /// not-yet-admitted request to "outstanding for 0 ticks" and counted it, while `shapeSample`
    /// below had always dropped them — so the two packages were being handed different panels and
    /// compared as though they were the same one. Found by a test asserting a README figure.
    static func curveSample(_ requests: [GeneratedRequest], cutoff: Int) throws -> CurveSample {
        var observations: [CurveObservation] = []
        for request in requests {
            let elapsed = cutoff - request.admittedAt
            guard elapsed >= 1 else { continue }
            observations.append(
                request.trueDelay <= elapsed
                    ? .returned(afterTicks: request.trueDelay)
                    : .outstanding(forTicks: elapsed)
            )
        }
        return try CurveSample(observations)
    }

    /// The same panel, in the shape `DelayShapeKit` reads.
    ///
    /// Built from the same requests rather than converted from the `CurveSample`, because the
    /// truncated likelihood needs each returned label's own observation limit and a `CurveSample`
    /// deliberately does not carry one. Converting would mean inventing that number, and inventing
    /// it is the kind of quiet fabrication this series keeps finding in its own work.
    static func shapeSample(_ requests: [GeneratedRequest], cutoff: Int) throws -> DelaySample {
        var observations: [DelayShapeKit.DelayObservation] = []
        for request in requests {
            let elapsed = cutoff - request.admittedAt
            guard elapsed >= 1 else { continue }
            if request.trueDelay <= elapsed {
                observations.append(.returned(afterTicks: request.trueDelay, observableUpTo: elapsed))
            } else {
                observations.append(.outstanding(forTicks: elapsed))
            }
        }
        return try DelaySample(observations, regime: .censored)
    }

    /// The true survival function of a population, from the delays that were actually generated.
    ///
    /// The demo's yardstick. Every request is in here, including the ones the panel could not see,
    /// which is the whole point: it is the thing an estimator read at a cutoff is trying to recover.
    static func trueSurvival(_ requests: [GeneratedRequest], at tick: Int) -> Double {
        let beyond = requests.filter { $0.trueDelay > tick }.count
        return Double(beyond) / Double(requests.count)
    }
}
