import Foundation

enum SBHSVWatermarkPolicy {
    static let enabledKey = "StatBar.HSVWatermark.Mac.Enabled.v1"
    static let strengthKey = "StatBar.HSVWatermark.Mac.Strength.v1"
    static let initialStrength = 0.08
    static let range = 0.02...0.20
    static func strength(_ value: Double) -> Double {
        value.isFinite ? min(0.20,max(0.02,value)) : initialStrength
    }
    static func opacity(_ value: Double, enabled: Bool, reduced: Bool, contrast: Bool) -> Double {
        enabled && !reduced ? strength(value) * (contrast ? 0.5 : 1) : 0
    }
}
