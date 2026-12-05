import SwiftUI
import AppKit

enum Theme {
    enum Spacing {
        static let xxs: CGFloat = 2
        static let xs: CGFloat = 4
        static let sm: CGFloat = 6
        static let md: CGFloat = 8
        static let lg: CGFloat = 12
        static let xl: CGFloat = 16
        static let xxl: CGFloat = 20
    }
    enum Radius {
        static let row: CGFloat = 12
        static let card: CGFloat = 16
        static let popup: CGFloat = 18
    }
    static let live = Color.green
    static let accent = Color(nsColor: .systemBlue)
    static let hairline = Color.primary.opacity(0.09)
    static let rowFill = Color(nsColor: .controlBackgroundColor)
    static let rowFillSelected = Color.accentColor.opacity(0.10)
    static var canvas: Color { Color(nsColor: .windowBackgroundColor) }
    static var surface: Color { Color(nsColor: .controlBackgroundColor) }
    static var inset: Color { Color.primary.opacity(0.04) }
    static func score(_ size: CGFloat) -> Font { .system(size: size, weight: .bold, design: .default) }
    static let team = Font.system(size: 16, weight: .semibold)
    static let eyebrow = Font.system(size: 14, weight: .semibold)
}

extension View {
    func statCard(padding: CGFloat = Theme.Spacing.lg, selected: Bool = false) -> some View {
        modifier(SBStatCardModifier(padding: padding, selected: selected))
    }
    func floatingGlass<S: Shape>(_ shape: S, fallback: Color = Theme.rowFill) -> some View { self.background(fallback, in: shape) }
    func glassProminentButton() -> some View { self.buttonStyle(.borderedProminent) }
    func brandEdge(_ hex: String?) -> some View {
        let color = hex.flatMap { Color(espnHex: $0) } ?? Color.secondary.opacity(0.25)
        return self.overlay(alignment: .leading) { Capsule().fill(color).frame(width: 3).padding(.vertical, 8) }
    }
    @MainActor func matchdayScreen() -> some View { modifier(MatchdayScreenModifier()) }
}

@MainActor
private struct MatchdayScreenModifier: ViewModifier {
    func body(content: Content) -> some View { content.modifier(SBStandaloneWindowStyle()) }
}

struct MatchdayGroupBoxStyle: GroupBoxStyle {
    @Environment(\.sbStandaloneWindow) private var standalone
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.sbPopupOpacity) private var surfaceOpacity
    @Environment(\.colorScheme) private var scheme
    init() {}
    func makeBody(configuration: Configuration) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .firstTextBaseline, spacing: 9) {
                RoundedRectangle(cornerRadius: 2).fill(Theme.accent).frame(width: 4, height: 18)
                configuration.label.sbFont(17, weight: .semibold).foregroundStyle(.primary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            configuration.content.frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(18).frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.surface.opacity(surfaceOpacity), in: RoundedRectangle(cornerRadius: Theme.Radius.card, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: Theme.Radius.card, style: .continuous).strokeBorder(Color.primary.opacity((contrast == .increased ? 0.45 : 0.16) * (standalone ? 1 : surfaceOpacity))))
        .shadow(color: .black.opacity((scheme == .dark ? 0.08 : 0.025) * surfaceOpacity), radius: 8, x: 0, y: 3)
    }
}
