import Foundation

/// One step of the curve: what the risk set looked like at a tick, and what survival became.
public struct SurvivalPoint: Sendable, Hashable {
    /// The tick this step happens at.
    public let time: Int

    /// How many requests were still waiting for a label immediately before this tick resolved.
    public let atRisk: Int

    /// How many labels arrived in this tick.
    public let events: Int

    /// How many requests left the risk set in this tick without a label — still outstanding when
    /// the panel was read. They are at risk *for* this tick's events and gone afterwards, which is
    /// the standard convention and the conservative one: it credits a censored request with having
    /// survived up to the moment it was last seen and no further.
    public let censored: Int

    /// Estimated share still outstanding at the end of this tick.
    public let survival: Double

    /// Greenwood standard error of `survival`.
    public let standardError: Double

    /// Lower end of the confidence band.
    public let lower: Double

    /// Upper end of the confidence band.
    public let upper: Double

    /// Whether the risk set at this point was thick enough for the band to be believed.
    public let bandReliable: Bool

    public init(
        time: Int,
        atRisk: Int,
        events: Int,
        censored: Int,
        survival: Double,
        standardError: Double,
        lower: Double,
        upper: Double,
        bandReliable: Bool
    ) {
        self.time = time
        self.atRisk = atRisk
        self.events = events
        self.censored = censored
        self.survival = survival
        self.standardError = standardError
        self.lower = lower
        self.upper = upper
        self.bandReliable = bandReliable
    }

    /// Share of the requests at risk here that resolved here.
    public var hazard: Double {
        Double(events) / Double(atRisk)
    }

    public var summary: String {
        "t\(time): \(Formatting.number(survival, places: 4)) "
            + "[\(Formatting.number(lower, places: 4)), \(Formatting.number(upper, places: 4))]"
            + " n=\(atRisk) d=\(events)\(bandReliable ? "" : " (thin)")"
    }
}
