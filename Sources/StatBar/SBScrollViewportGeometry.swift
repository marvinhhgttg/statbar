import Foundation

// A scroll viewport consumes its proposed size; its document has a separate,
// width-bound natural height. These must never become the same constraint.
enum SBScrollViewportGeometry {
    static func viewport(width: CGFloat?, height: CGFloat?) -> CGSize {
        func axis(_ value: CGFloat?, fallback: CGFloat) -> CGFloat {
            guard let value, value.isFinite else { return fallback }
            return max(0, value)
        }
        return CGSize(width: axis(width, fallback: 320), height: axis(height, fallback: 240))
    }
    static func document(width: CGFloat, height: CGFloat) -> CGSize? {
        guard width.isFinite, width > 1, height.isFinite, height >= 0 else { return nil }
        return CGSize(width: width, height: max(1, height.rounded(.up)))
    }
    static func offset(_ proposed: CGFloat, document: CGFloat, viewport: CGFloat) -> CGFloat {
        guard proposed.isFinite, document.isFinite, viewport.isFinite else { return 0 }
        return min(max(0, proposed), max(0, max(0, document) - max(0, viewport)))
    }
    static func context(compact: Bool, notch: Bool) -> String {
        compact ? (notch ? "notch" : "icon") : "window"
    }
}
