import Foundation

/// Physical screen bounds constrain manual resizing, never measured content.
enum SBPopupResizePolicy {
    static let detailAutomaticHeight: CGFloat = 680
    static func screenMaximum(_ available: CGFloat) -> CGFloat {
        available.isFinite && available > 0 ? available : 0
    }
    static func height(available: CGFloat, measured: CGFloat, minimum: CGFloat,
                       saved: CGFloat?, detail: Bool) -> CGFloat {
        let limit = screenMaximum(available)
        guard limit > 0 else { return 0 }
        let floor = minimum.isFinite ? max(120, minimum) : PopupVerticalSizing.minimumHeight
        if let saved, saved.isFinite, saved >= 120 {
            return min(limit, max(saved, floor))
        }
        let natural = measured.isFinite && measured > 0 ? measured : PopupVerticalSizing.automaticMaximum
        let preferred = detail ? detailAutomaticHeight : 0
        let cap = max(PopupVerticalSizing.automaticMaximum, preferred, floor)
        return min(limit, cap, max(120, natural, preferred, floor))
    }
}
