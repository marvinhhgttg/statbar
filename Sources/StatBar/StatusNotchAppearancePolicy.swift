import Foundation

/// Initial preference migration only; later width changes remain user-controlled.
enum StatusNotchAppearancePolicy {
    static func initialWidth(existing: Double) -> Double {
        guard existing.isFinite else { return 150 }
        return min(180, max(150, existing))
    }
}
