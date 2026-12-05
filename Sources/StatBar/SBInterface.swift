import AppKit
import SwiftUI

// StatBar unified interface v1. One system font; compact Notch sizing stays separate.
enum SBTypography {
    static let body: CGFloat = 16
    static let note: CGFloat = 14
    static let section: CGFloat = 17
    static let title: CGFloat = 22
}
private struct SBPopupOpacityKey: EnvironmentKey { static let defaultValue: Double = 1 }
extension EnvironmentValues {
    var sbPopupOpacity: Double {
        get { self[SBPopupOpacityKey.self] }
        set { self[SBPopupOpacityKey.self] = newValue }
    }
}
struct SBFontModifier: ViewModifier {
    @ScaledMetric(relativeTo: .body) private var size: CGFloat = 16
    let weight: Font.Weight
    init(_ size: CGFloat, weight: Font.Weight = .regular) {
        _size = ScaledMetric(wrappedValue: size, relativeTo: .body); self.weight = weight
    }
    func body(content: Content) -> some View { content.font(.system(size: size, weight: weight, design: .default)) }
}
struct SBButtonStyle: ButtonStyle {
    var prominent = false
    init(prominent: Bool = false) { self.prominent = prominent }
    @Environment(\.isEnabled) private var enabled
    @Environment(\.sbPopupOpacity) private var surface
    @Environment(\.sbStandaloneWindow) private var standalone
    private var controlSurface: Double { standalone ? max(0.72, surface) : surface }
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.sbFont(16, weight: .semibold).fixedSize(horizontal: false, vertical: true)
            .foregroundStyle(prominent && controlSurface > 0.05 ? Color.white : Theme.accent)
            .padding(.horizontal, 12).padding(.vertical, 8)
            .background((prominent ? Theme.accent : Theme.accent.opacity(0.13)).opacity(controlSurface), in: RoundedRectangle(cornerRadius: 9))
            .overlay(RoundedRectangle(cornerRadius: 9).strokeBorder(Theme.accent.opacity(0.28 * controlSurface)))
            .opacity(enabled ? (configuration.isPressed ? 0.65 : 1) : 0.40)
            .contentShape(RoundedRectangle(cornerRadius: 9))
    }
}
@MainActor
struct SBInterfaceModifier: ViewModifier {
    var notch: Bool? = nil
    init(notch: Bool? = nil) { self.notch = notch }
    @ObservedObject private var background = PopupBackgroundPreferences.shared
    @AppStorage("StatBarLargeText") private var large = false
    @Environment(\.accessibilityReduceTransparency) private var reducedTransparency
    @Environment(\.sbWindowSurfaceOpacity) private var windowSurface
    func body(content: Content) -> some View {
        let opacity = notch.map { background.configuration(notch: $0).coverOpacity(reduceTransparency: reducedTransparency) } ?? windowSurface
        content.sbFont(16).tint(Theme.accent)
            .buttonStyle(SBButtonStyle()).toggleStyle(.switch)
            .groupBoxStyle(MatchdayGroupBoxStyle())
            .disclosureGroupStyle(SBDisclosureStyle())
            .environment(\.sbPopupOpacity, opacity)
            .environment(\.dynamicTypeSize, large ? .xLarge : .medium)
    }
}
struct SBDisclosureStyle: DisclosureGroupStyle {
    @Environment(\.sbStandaloneWindow) private var standalone
    init() {}
    @Environment(\.sbPopupOpacity) private var surface
    @Environment(\.accessibilityReduceMotion) private var reducedMotion
    func makeBody(configuration: Configuration) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Button {
                withAnimation(reducedMotion ? nil : .easeInOut(duration: 0.15)) { configuration.isExpanded.toggle() }
            } label: {
                HStack(alignment: .firstTextBaseline, spacing: 9) {
                    Image(systemName: configuration.isExpanded ? "chevron.down.circle.fill" : "chevron.right.circle")
                        .foregroundStyle(Theme.accent)
                    configuration.label.sbFont(17, weight: .semibold).foregroundStyle(.primary)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 0)
                }.frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle())
            }.buttonStyle(.plain).accessibilityValue(configuration.isExpanded ? "Geöffnet" : "Geschlossen")
            if configuration.isExpanded { configuration.content.frame(maxWidth: .infinity, alignment: .leading) }
        }.padding(12)
            .background(standalone ? Theme.surface.opacity(surface) : Theme.accent.opacity(0.055 * surface), in: RoundedRectangle(cornerRadius: 11))
            .overlay(RoundedRectangle(cornerRadius: 11).strokeBorder(Theme.accent.opacity(0.16 * (standalone ? 1 : surface))))
    }
}
extension View {
    @MainActor func sbFont(_ size: CGFloat, weight: Font.Weight = .regular) -> some View { modifier(SBFontModifier(size, weight: weight)) }
    @MainActor func sbInterface(notch: Bool? = nil) -> some View { modifier(SBInterfaceModifier(notch: notch)) }
}

struct SBHSVMetric: View {
    let title: String
    let value: String
    init(title: String, value: String) { self.title = title; self.value = value }
    @Environment(\.sbPopupOpacity) private var opacity
    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(title).sbFont(14).foregroundStyle(.secondary)
            Text(value).sbFont(25, weight: .bold).monospacedDigit().foregroundStyle(Theme.accent)
        }.frame(maxWidth: .infinity, alignment: .leading).padding(12)
            .background(Theme.accent.opacity(0.09 * opacity), in: RoundedRectangle(cornerRadius: 11))
    }
}

struct SBStatCardModifier: ViewModifier {
    let padding: CGFloat
    let selected: Bool
    init(padding: CGFloat, selected: Bool) { self.padding = padding; self.selected = selected }
    @Environment(\.sbPopupOpacity) private var surface
    @Environment(\.sbStandaloneWindow) private var standalone
    func body(content: Content) -> some View {
        content.padding(padding)
            .background((selected ? Theme.rowFillSelected : Theme.surface).opacity(surface), in: RoundedRectangle(cornerRadius: Theme.Radius.card))
            .overlay(RoundedRectangle(cornerRadius: Theme.Radius.card).strokeBorder(Theme.accent.opacity((selected ? 0.35 : 0.14) * (standalone ? 1 : surface))))
    }
}
