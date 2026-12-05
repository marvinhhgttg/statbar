import Foundation

/// Global screen coordinates. No UI objects, network work, or match selection.
enum NotchDropdownLayout {
    static func frame(screen: CGRect, visible: CGRect, topInset: CGFloat,
                      centerX: CGFloat, preferredSize: CGSize, maximumHeight: CGFloat = 520) -> CGRect? {
        let values = [screen.minX, screen.minY, screen.width, screen.height,
                      visible.minX, visible.minY, visible.width, visible.height,
                      topInset, centerX, preferredSize.width, preferredSize.height]
        guard maximumHeight.isFinite, maximumHeight > 0, values.allSatisfy({ $0.isFinite }), screen.width > 0, screen.height > 0,
              visible.width > 0, visible.height > 0, topInset > 0,
              preferredSize.width > 0, preferredSize.height > 0 else { return nil }
        let left = max(screen.minX, visible.minX) + 8
        let right = min(screen.maxX, visible.maxX) - 8
        let bottom = max(screen.minY, visible.minY) + 8
        let top = min(screen.maxY - topInset, visible.maxY)
        let width = min(preferredSize.width, right - left)
        let height = min(preferredSize.height, maximumHeight, top - bottom)
        guard width >= 300, height >= 120 else { return nil }
        let x = min(max(centerX - width / 2, left), right - width)
        return CGRect(x: x, y: top - height, width: width, height: height)
    }

    static func animationDuration(reduceMotion: Bool) -> TimeInterval {
        reduceMotion ? 0 : 0.24
    }
}
