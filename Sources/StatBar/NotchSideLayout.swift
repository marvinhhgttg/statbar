import Foundation

struct NotchSideFrames: Equatable {
    let left: CGRect
    let right: CGRect
}

/// All coordinates are global screen coordinates, as supplied by NSScreen.
enum NotchSideLayout {
    static func frames(
        screen: CGRect, leftArea: CGRect, rightArea: CGRect,
        topInset: CGFloat, preferredWidth: CGFloat = 106, gap: CGFloat = 2
    ) -> NotchSideFrames? {
        guard topInset > 0, preferredWidth > 0, gap >= 0,
              leftArea.width > 0, rightArea.width > 0,
              rightArea.minX - leftArea.maxX > 20,
              rightArea.minX - leftArea.maxX < screen.width / 2 else { return nil }
        let bottom = max(screen.maxY - topInset, leftArea.minY, rightArea.minY)
        let top = min(screen.maxY, leftArea.maxY, rightArea.maxY)
        let height = top - bottom
        let width = min(preferredWidth, leftArea.width - gap, rightArea.width - gap)
        guard height >= 18, width >= 80 else { return nil }
        let y = bottom
        let left = CGRect(x: leftArea.maxX - gap - width, y: y, width: width, height: height)
        let right = CGRect(x: rightArea.minX + gap, y: y, width: width, height: height)
        guard leftArea.contains(left), rightArea.contains(right),
              screen.contains(left), screen.contains(right),
              left.minY >= screen.maxY - topInset,
              right.minY >= screen.maxY - topInset else { return nil }
        return NotchSideFrames(left: left, right: right)
    }
}
