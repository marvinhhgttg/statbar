import SwiftUI

/// Scales dense typography to the available logical-point height, not pixels.
enum NotchFlushMetrics {
    static func scale(forHeight height: CGFloat) -> CGFloat {
        min(1.25, max(0.45, height / 38))
    }
}

/// Square top and camera-side edges; only the lower outer corner is rounded.
struct NotchFlushWingShape: Shape {
    let home: Bool
    func path(in rect: CGRect) -> Path {
        let r = min(9, min(rect.width, rect.height) / 2)
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
        if home {
            path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
            path.addLine(to: CGPoint(x: rect.minX + r, y: rect.maxY))
            path.addQuadCurve(to: CGPoint(x: rect.minX, y: rect.maxY - r),
                              control: CGPoint(x: rect.minX, y: rect.maxY))
        } else {
            path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY - r))
            path.addQuadCurve(to: CGPoint(x: rect.maxX - r, y: rect.maxY),
                              control: CGPoint(x: rect.maxX, y: rect.maxY))
            path.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
        }
        path.closeSubpath()
        return path
    }
}
