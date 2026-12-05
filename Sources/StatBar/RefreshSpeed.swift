import Foundation

/// Local refresh cadence; the provider also caches and checks source changes.
enum RefreshSpeed: String, CaseIterable, Identifiable, Sendable {
    case fast, normal, batterySaver
    var id: String { rawValue }
    var displayName: String {
        switch self {
        case .fast: return "Schnell"
        case .normal: return "Normal"
        case .batterySaver: return "Akkusparend"
        }
    }
    var liveInterval: TimeInterval { clutchInterval }
    var clutchInterval: TimeInterval {
        self == .batterySaver ? 120 : 60
    }
    var idleInterval: TimeInterval {
        switch self {
        case .fast: return 300
        case .normal: return 600
        case .batterySaver: return 1800
        }
    }
    var subtitle: String {
        "\(Int(clutchInterval)) s rund um geplante Anstöße · \(Int(idleInterval / 60)) Min. sonst. Kein garantierter Echtzeit-Ticker."
    }
}
