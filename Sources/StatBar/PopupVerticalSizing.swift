import Foundation

/// Pure geometry and storage-key policy for vertically resizable popups.
enum PopupVerticalSizing {
    static let gripHeight: CGFloat = 16
    static let minimumHeight: CGFloat = 360
    static let automaticMaximum: CGFloat = 520

    static func contentMaximum(available: CGFloat, measured: CGFloat) -> CGFloat {
        guard available.isFinite, available > 0 else { return 0 }
        guard measured.isFinite, measured > 0 else { return available }
        return min(available, max(min(minimumHeight, available), measured.rounded(.up)))
    }
    static func storageKey(notch: Bool) -> String {
        notch ? "StatBar.PopupHeight.Notch.v1" : "StatBar.PopupHeight.Icon.v1"
    }
    static func savedHeight(_ value: Double) -> CGFloat? {
        guard value.isFinite, value >= 120 else { return nil }
        return CGFloat(value)
    }
    static func clampedHeight(_ requested: CGFloat, available: CGFloat) -> CGFloat {
        guard available.isFinite, available > 0 else { return 0 }
        let candidate = requested.isFinite ? requested : automaticMaximum
        return min(available, max(min(minimumHeight, available), candidate))
    }
    static func automaticHeight(natural: CGFloat, available: CGFloat) -> CGFloat {
        guard available.isFinite, available > 0 else { return 0 }
        let content = natural.isFinite ? max(1, natural) : automaticMaximum
        return min(content + gripHeight, automaticMaximum, available)
    }
    static func viewport(panelHeight: CGFloat) -> CGFloat {
        max(1, panelHeight - gripHeight)
    }
    static func resizedFrame(start: CGRect, downwardDelta: CGFloat, available: CGFloat) -> CGRect {
        let delta = downwardDelta.isFinite ? downwardDelta : 0
        let height = clampedHeight(start.height + delta, available: available)
        return CGRect(x: start.minX, y: start.maxY - height, width: start.width, height: height)
    }
}
