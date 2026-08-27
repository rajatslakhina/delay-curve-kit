import Foundation
@testable import DelayCurveKit

/// A deterministic generator, reconstructed here rather than imported from the demo.
///
/// `READMEFiguresTests` exists to catch the README drifting from the package. If it read the demo's
/// own fixtures it would only ever prove the demo agrees with itself.
struct TestRandom {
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

    mutating func weibull(shape: Double, scale: Double) -> Double {
        scale * pow(-log(uniform()), 1 / shape)
    }
}

enum Samples {
    /// Every delay returned, nothing censored.
    static func allReturned(_ delays: [Int]) throws -> CurveSample {
        try CurveSample(delays.map { .returned(afterTicks: $0) })
    }

    /// Returned delays plus explicit waits.
    static func mixed(returned: [Int], waiting: [Int]) throws -> CurveSample {
        try CurveSample(
            returned.map { .returned(afterTicks: $0) } + waiting.map { .outstanding(forTicks: $0) }
        )
    }

    /// A panel: `count` requests admitted across the window before `generatedAt`, read at `readAt`.
    ///
    /// The two cutoffs are separate because the demo generates a population once and reads it at
    /// more than one moment. A request admitted after the read is not in the panel — it has not
    /// happened yet.
    static func panel(
        count: Int,
        cutoff: Int,
        readAt: Int? = nil,
        seed: UInt64,
        draw: (inout TestRandom) -> Double
    ) throws -> CurveSample {
        var random = TestRandom(seed: seed)
        let read = readAt ?? cutoff
        var observations: [CurveObservation] = []
        for index in 0..<count {
            let elapsed = read - index * cutoff / count
            let delay = max(1, Int(draw(&random).rounded(.up)))
            guard elapsed >= 1 else { continue }
            observations.append(
                delay <= elapsed ? .returned(afterTicks: delay) : .outstanding(forTicks: elapsed)
            )
        }
        return try CurveSample(observations)
    }

    /// The empirical survival function of a list of delays, computed by counting.
    static func empiricalSurvival(_ delays: [Int], at tick: Int) -> Double {
        Double(delays.filter { $0 > tick }.count) / Double(delays.count)
    }

    /// Settings that let a small fixture through, for tests whose subject is a branch.
    static let permissive = CurveSettings(minimumEvents: 1, minimumAtRiskForBand: 1)
}

func rounded(_ value: Double, _ places: Int) -> Double {
    let scale = pow(10.0, Double(places))
    return (value * scale).rounded() / scale
}
