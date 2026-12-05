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


extension NotchSideLayout {
    /// A decorative, click-through bridge; content frames remain inside their safe areas.
    /// Keep a one-physical-pixel overlap at both joins to prevent compositor seams.
    static func connectorFrame(for frames: NotchSideFrames, backingScale: CGFloat) -> CGRect? {
        let values = [frames.left.minX, frames.left.minY, frames.left.width, frames.left.height,
                      frames.right.minX, frames.right.minY, frames.right.width, frames.right.height,
                      frames.left.maxX, frames.right.minX, backingScale]
        guard values.allSatisfy({ $0.isFinite }), backingScale > 0,
              frames.left.width > 0, frames.right.width > 0, frames.left.height > 0,
              frames.left.minY == frames.right.minY, frames.left.height == frames.right.height,
              frames.left.maxX < frames.right.minX else { return nil }
        let overlap = min(1 / backingScale, min(frames.left.width, frames.right.width) / 2)
        return CGRect(x: frames.left.maxX - overlap, y: frames.left.minY,
                      width: frames.right.minX - frames.left.maxX + 2 * overlap,
                      height: frames.left.height)
    }
}
