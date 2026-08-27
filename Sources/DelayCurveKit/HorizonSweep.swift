import Foundation

/// The same comparison asked at every horizon it can be asked at.
///
/// The log-rank test reduces two curves to one number by summing signed `observed - expected`
/// contributions across event times. When hazards cross, an early deficit and a late surplus cancel
/// and the test reports agreement between curves that agree nowhere. A difference in restricted
/// means is a different summary, and the demo that motivated this type set out to show it surviving
/// where log-rank did not.
///
/// It does survive, at every horizon, across six fixtures — but a restricted mean is *also* a single
/// number, and area accumulated over a window where two curves cross is also a positive region added
/// to a negative one. That it did not cancel in those fixtures is a fact about censored panels
/// rather than a property of the statistic: the shared window closes at the earlier of the two
/// supports, which on any real panel arrives long before the areas have had a chance to equalise.
///
/// So the type asks at every horizon rather than trusting one, and `cancelsAtWidestHorizon` reports
/// whether the widest window — the one a caller reaches for when they reach for nothing — is hiding
/// a separation that a narrower one shows. On the demo's data that flag is `false`, which is
/// reported rather than tuned away. `HorizonSweepTests` builds the balanced crossing by hand to
/// prove the flag fires when the situation it guards against actually occurs.
public struct HorizonSweep: Sendable, Hashable {
    /// One comparison per horizon, ascending.
    public let entries: [SweepEntry]

    /// The log-rank test on the same pair, computed once. Horizon-free by construction, which is
    /// both why it is cheap and why it cannot show what this sweep shows.
    public let logRank: LogRank

    /// The significance level every entry was judged at.
    public let alpha: Double

    public init(entries: [SweepEntry], logRank: LogRank, alpha: Double) {
        self.entries = entries
        self.logRank = logRank
        self.alpha = alpha
    }

    /// The horizon with the smallest p-value.
    public var strongest: SweepEntry? {
        entries.min { $0.pValue < $1.pValue }
    }

    /// The widest horizon asked about — the one a caller picks when they pick nothing.
    public var widest: SweepEntry? {
        entries.last
    }

    public var separatingHorizons: [SweepEntry] {
        entries.filter { $0.pValue <= alpha }
    }

    /// True when the two classes separate at some horizon but not at the widest one.
    ///
    /// The situation this whole type is for. A caller who asked once, at the obvious horizon, would
    /// have concluded the two classes return at the same speed.
    public var cancelsAtWidestHorizon: Bool {
        guard let widest else {
            return false
        }
        return widest.pValue > alpha && !separatingHorizons.isEmpty
    }

    /// Compare two classes at every horizon from `1` to the smaller of their two supports.
    public static func across(
        _ first: CurveSample,
        _ second: CurveSample,
        settings: CurveSettings = .standard,
        alpha: Double = 0.05
    ) -> HorizonSweep {
        let limit = min(first.supportLimit, second.supportLimit)
        let firstCurve = KaplanMeier.estimate(for: first, settings: settings)
        let secondCurve = KaplanMeier.estimate(for: second, settings: settings)

        let entries = (1...max(1, limit)).map { horizon -> SweepEntry in
            let a = RestrictedMean.unchecked(firstCurve, horizon: horizon, settings: settings)
            let b = RestrictedMean.unchecked(secondCurve, horizon: horizon, settings: settings)
            let difference = a.value - b.value
            let standardError = (
                a.standardError * a.standardError + b.standardError * b.standardError
            ).squareRoot()
            let z = standardError > 0 ? difference / standardError : 0
            return SweepEntry(
                horizon: horizon,
                first: a.value,
                second: b.value,
                difference: difference,
                standardError: standardError,
                pValue: Normal.twoSidedP(z: z)
            )
        }

        return HorizonSweep(entries: entries, logRank: LogRank.compare(first, second), alpha: alpha)
    }
}

/// One horizon's worth of comparison.
public struct SweepEntry: Sendable, Hashable {
    public let horizon: Int
    public let first: Double
    public let second: Double
    public let difference: Double
    public let standardError: Double
    public let pValue: Double

    public init(
        horizon: Int,
        first: Double,
        second: Double,
        difference: Double,
        standardError: Double,
        pValue: Double
    ) {
        self.horizon = horizon
        self.first = first
        self.second = second
        self.difference = difference
        self.standardError = standardError
        self.pValue = pValue
    }

    public func separates(at alpha: Double) -> Bool {
        pValue <= alpha
    }

    public var summary: String {
        "h\(horizon): \(Formatting.signed(difference, places: 4)) p \(Formatting.number(pValue, places: 4))"
    }
}
