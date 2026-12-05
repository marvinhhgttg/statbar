import AppKit
import Combine
import SwiftUI

// StatBar standalone-window appearance v2. Popup/notch preferences stay separate.
enum SBWindowAppearanceMode: String, Codable, CaseIterable, Identifiable, Sendable {
    case solid, glass, transparent
    var id: String { rawValue }
    var title: String {
        switch self { case .solid: return "Deckend"; case .glass: return "Milchglas"; case .transparent: return "Transparent" }
    }
}
struct SBWindowAppearanceConfiguration: Codable, Equatable, Sendable {
    var mode: SBWindowAppearanceMode = .glass
    var transparency: Double = 0.45
    var fraction: Double { transparency.isFinite ? min(0.80, max(0, transparency)) : 0.45 }
    func effectiveMode(reduced: Bool, increasedContrast: Bool = false) -> SBWindowAppearanceMode {
        reduced || increasedContrast || fraction == 0 ? .solid : mode
    }
    func coverOpacity(reduced: Bool, increasedContrast: Bool = false) -> Double {
        effectiveMode(reduced: reduced, increasedContrast: increasedContrast) == .solid ? 1 : 1 - fraction
    }
    func cardOpacity(reduced: Bool, increasedContrast: Bool = false) -> Double {
        switch effectiveMode(reduced: reduced, increasedContrast: increasedContrast) {
        case .solid: return 1
        case .glass: return 0.32
        case .transparent: return 0
        }
    }
    func sidebarCoverOpacity(reduced: Bool, increasedContrast: Bool = false) -> Double {
        switch effectiveMode(reduced: reduced, increasedContrast: increasedContrast) {
        case .solid: return 1
        case .glass: return min(1, coverOpacity(reduced: reduced, increasedContrast: increasedContrast) + 0.15)
        case .transparent: return 0
        }
    }
}
enum SBWindowAppearancePolicy {
    static let key = "StatBar.WindowAppearance.Mac.v1"
}
@MainActor
final class SBWindowAppearancePreferences: ObservableObject {
    static let shared = SBWindowAppearancePreferences()
    @Published private(set) var value: SBWindowAppearanceConfiguration
    private let defaults: UserDefaults
    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        if let data = defaults.data(forKey: SBWindowAppearancePolicy.key),
           var saved = try? JSONDecoder().decode(SBWindowAppearanceConfiguration.self, from: data) {
            saved.transparency = saved.fraction; value = saved
        } else { value = SBWindowAppearanceConfiguration() }
    }
    func update(mode: SBWindowAppearanceMode? = nil, transparency: Double? = nil) {
        var next = value
        if let mode { next.mode = mode }
        if let transparency { next.transparency = transparency }
        next.transparency = next.fraction
        guard next != value, let data = try? JSONEncoder().encode(next) else { return }
        defaults.set(data, forKey: SBWindowAppearancePolicy.key); value = next
    }
    func reset() { update(mode: .glass, transparency: 0.45) }
}
private struct SBStandaloneWindowKey: EnvironmentKey { static let defaultValue = false }
private struct SBWindowSurfaceOpacityKey: EnvironmentKey { static let defaultValue: Double = 1 }
extension EnvironmentValues {
    var sbStandaloneWindow: Bool {
        get { self[SBStandaloneWindowKey.self] }
        set { self[SBStandaloneWindowKey.self] = newValue }
    }
    var sbWindowSurfaceOpacity: Double {
        get { self[SBWindowSurfaceOpacityKey.self] }
        set { self[SBWindowSurfaceOpacityKey.self] = newValue }
    }
}
@MainActor
enum SBWindowAppearanceApplier {
    static func apply(to window: NSWindow, opaque: Bool) {
        // Never reconfigure menu-bar panels, popovers, native dialogs, frame or alpha.
        guard !(window is NSPanel), window.styleMask.contains(.titled) else { return }
        if window.isOpaque != opaque { window.isOpaque = opaque }
        let color = opaque ? NSColor.windowBackgroundColor.withAlphaComponent(1) : NSColor.clear
        if window.backgroundColor != color { window.backgroundColor = color; window.invalidateShadow() }
    }
}
@MainActor
enum SBWindowTitlebarApplier {
    static func apply(to window: NSWindow) {
        guard !(window is NSPanel), window.styleMask.contains(.titled) else { return }
        let frame = window.frame
        if !window.styleMask.contains(.fullSizeContentView) { window.styleMask.insert(.fullSizeContentView) }
        // Preserve the shared translucent backdrop, but let AppKit draw native titlebar contrast.
        if window.titlebarAppearsTransparent { window.titlebarAppearsTransparent = false }
        for kind in [NSWindow.ButtonType.closeButton, .miniaturizeButton, .zoomButton] {
            if let button = window.standardWindowButton(kind), button.alphaValue != 1 { button.alphaValue = 1 }
        }
        if window.frame != frame { window.setFrame(frame, display: false) }
    }
}

@MainActor
private final class SBWindowAttachmentView: NSView {
    var requestedWindowOpaque = true
    override func hitTest(_ point: NSPoint) -> NSView? { nil }
    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow(); synchronize()
        Task { @MainActor [weak self] in self?.synchronize() }
    }
    func synchronize() {
        guard let window else { return }
        SBWindowTitlebarApplier.apply(to: window)
        SBWindowAppearanceApplier.apply(to: window, opaque: requestedWindowOpaque)
    }
}
@MainActor
private struct SBWindowAttachment: NSViewRepresentable {
    let opaque: Bool
    func makeNSView(context: Context) -> NSView {
        let view = SBWindowAttachmentView(frame: .zero); view.requestedWindowOpaque = opaque; return view
    }
    func updateNSView(_ view: NSView, context: Context) {
        guard let view = view as? SBWindowAttachmentView else { return }
        view.requestedWindowOpaque = opaque; view.synchronize()
    }
}
@MainActor
final class SBWindowMaterialEffect: NSVisualEffectView {
    override func hitTest(_ point: NSPoint) -> NSView? { nil }
}
@MainActor
private struct SBWindowMaterial: NSViewRepresentable {
    let sidebar: Bool
    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = SBWindowMaterialEffect(frame: .zero)
        view.material = sidebar ? .sidebar : .underWindowBackground
        view.blendingMode = .behindWindow; view.state = .followsWindowActiveState
        return view
    }
    func updateNSView(_ view: NSVisualEffectView, context: Context) {
        view.material = sidebar ? .sidebar : .underWindowBackground
        view.appearance = NSAppearance(named: context.environment.colorScheme == .dark ? .darkAqua : .aqua)
    }
}
@MainActor
private struct SBWindowBackdrop: View {
    var sidebar = false
    @ObservedObject private var preferences = SBWindowAppearancePreferences.shared
    @Environment(\.accessibilityReduceTransparency) private var reduced
    @Environment(\.colorSchemeContrast) private var contrast
    var body: some View {
        let value = preferences.value
        let mode = value.effectiveMode(reduced: reduced, increasedContrast: contrast == .increased)
        let base = value.coverOpacity(reduced: reduced, increasedContrast: contrast == .increased)
        let cover = sidebar ? value.sidebarCoverOpacity(reduced: reduced, increasedContrast: contrast == .increased) : base
        ZStack {
            if mode == .glass { SBWindowMaterial(sidebar: sidebar) }
            (sidebar ? Theme.surface : Theme.canvas).opacity(cover)
        }.allowsHitTesting(false).accessibilityHidden(true)
    }
}
@MainActor
struct SBWindowSidebarBackdrop: View {
    @Environment(\.sbStandaloneWindow) private var standalone
    var body: some View { if standalone { SBWindowBackdrop(sidebar: true) } }
}
@MainActor
struct SBWindowContrastBackdrop: View {
    @Environment(\.sbStandaloneWindow) private var standalone
    @Environment(\.sbWindowSurfaceOpacity) private var surface
    var body: some View {
        if standalone { Theme.surface.opacity(surface).allowsHitTesting(false).accessibilityHidden(true) }
    }
}
@MainActor
struct SBStandaloneWindowStyle: ViewModifier {
    @ObservedObject private var preferences = SBWindowAppearancePreferences.shared
    @Environment(\.accessibilityReduceTransparency) private var reduced
    @Environment(\.colorSchemeContrast) private var contrast
    func body(content: Content) -> some View {
        let value = preferences.value
        let highContrast = contrast == .increased
        let mode = value.effectiveMode(reduced: reduced, increasedContrast: highContrast)
        content.sbInterface()
            .environment(\.sbStandaloneWindow, true)
            .environment(\.sbWindowSurfaceOpacity, value.cardOpacity(reduced: reduced, increasedContrast: highContrast))
            .background {
                SBWindowBackdrop().ignoresSafeArea(.container, edges: .top)
            }
            .background { SBWindowAttachment(opaque: mode == .solid).allowsHitTesting(false).accessibilityHidden(true) }
    }
}
@MainActor
struct SBWindowAppearanceSettings: View {
    @ObservedObject private var preferences = SBWindowAppearancePreferences.shared
    @Environment(\.accessibilityReduceTransparency) private var reduced
    @Environment(\.colorSchemeContrast) private var contrast
    private var mode: Binding<SBWindowAppearanceMode> {
        Binding(get: { preferences.value.mode }, set: { preferences.update(mode: $0) })
    }
    private var percent: Binding<Double> {
        Binding(get: { preferences.value.fraction * 100 }, set: { preferences.update(transparency: $0 / 100) })
    }
    var body: some View {
        GroupBox("Mac-Fenster · Hintergrund") {
            VStack(alignment: .leading, spacing: 12) {
                Picker("Fensterdarstellung", selection: mode) {
                    ForEach(SBWindowAppearanceMode.allCases) { Text($0.title).tag($0) }
                }.pickerStyle(.segmented)
                HStack {
                    Text("Hintergrund-Transparenz")
                    Spacer()
                    Text("\(Int((preferences.value.fraction * 100).rounded())) %").monospacedDigit()
                }
                Slider(value: percent, in: 0...80, step: 1)
                    .accessibilityLabel("Transparenz der Mac-Fenster")
                    .accessibilityValue("\(Int((preferences.value.fraction * 100).rounded())) Prozent")
                    .disabled(preferences.value.mode == .solid || reduced || contrast == .increased)
                Text("Milchglas: Desktop weichgezeichnet. Transparent: Desktop ohne zusätzliche Unschärfe. Schrift und Bedienelemente bleiben kräftig. Transparent entfernt zusätzliche Karten- und Kopf-Füllflächen; feine Rahmen und Auswahlmarkierungen bleiben. Native Auswahl- und Eingabefelder bleiben als Bedienelemente erkennbar.")
                    .sbFont(14).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                Text("Gilt gemeinsam für Hauptfenster, Einstellungen, Simulation, Spieltagscheck, Wasserzeichen-Einstellungen und Einrichtung. Dropdowns und kleine Notch-Anzeige bleiben separat. Die Stärke der HSV-Raute bleibt unverändert einstellbar.")
                    .sbFont(14).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                if reduced || contrast == .increased {
                    Text("macOS verlangt reduzierte Transparenz oder erhöhten Kontrast: Fenster bleiben deckend. Deine Auswahl bleibt gespeichert.")
                        .sbFont(14).foregroundStyle(.secondary)
                }
                Button("Standard: Milchglas mit 45 % Transparenz") { preferences.reset() }
            }.padding(.top, 6)
        }
    }
}
