import AppKit
import SwiftUI

// StatBar popup transparency v1

enum PopupBackgroundMode: String, Codable, CaseIterable, Identifiable, Sendable {
    case solid
    case glass
    var id: String { rawValue }
    var title: String { self == .solid ? "Deckend" : "Milchglas" }
}

struct PopupBackgroundConfiguration: Codable, Equatable, Sendable {
    var mode: PopupBackgroundMode = .solid
    var transparency: Double = 0.5

    var fraction: Double {
        transparency.isFinite ? min(1, max(0, transparency)) : 0.5
    }
    func usesMaterial(reduceTransparency: Bool) -> Bool {
        mode == .glass && fraction > 0 && fraction < 1 && !reduceTransparency
    }
    func coverOpacity(reduceTransparency: Bool) -> Double {
        (mode == .glass && !reduceTransparency) ? 1 - fraction : 1
    }
}

@MainActor
final class PopupBackgroundPreferences: ObservableObject {
    static let shared = PopupBackgroundPreferences()
    static func storageKey(notch: Bool) -> String {
        "StatBar.PopupBackground.\(notch ? "notch" : "icon").v1"
    }
    @Published private(set) var icon: PopupBackgroundConfiguration
    @Published private(set) var notch: PopupBackgroundConfiguration
    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        func load(_ notch: Bool) -> PopupBackgroundConfiguration {
            guard let data = defaults.data(forKey: Self.storageKey(notch: notch)),
                  var value = try? JSONDecoder().decode(PopupBackgroundConfiguration.self, from: data)
            else { return PopupBackgroundConfiguration() }
            value.transparency = value.fraction
            return value
        }
        icon = load(false)
        notch = load(true)
    }
    func configuration(notch: Bool) -> PopupBackgroundConfiguration {
        notch ? self.notch : icon
    }
    func update(notch: Bool, mode: PopupBackgroundMode? = nil, transparency: Double? = nil) {
        var value = configuration(notch: notch)
        if let mode { value.mode = mode }
        if let transparency { value.transparency = transparency }
        value.transparency = value.fraction
        guard value != configuration(notch: notch),
              let data = try? JSONEncoder().encode(value) else { return }
        defaults.set(data, forKey: Self.storageKey(notch: notch))
        if notch { self.notch = value } else { icon = value }
    }
}

@MainActor
private final class PopupMaterialEffect: NSVisualEffectView {
    override func hitTest(_ point: NSPoint) -> NSView? { nil }
}

@MainActor
private struct PopupMaterial: NSViewRepresentable {
    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = PopupMaterialEffect(frame: .zero)
        view.material = .popover
        view.blendingMode = .behindWindow
        view.state = .active
        return view
    }
    func updateNSView(_ view: NSVisualEffectView, context: Context) {
        view.appearance = NSAppearance(named: context.environment.colorScheme == .dark ? .darkAqua : .aqua)
    }
}

@MainActor
struct PopupBackdrop: View {
    let notch: Bool
    @ObservedObject private var preferences = PopupBackgroundPreferences.shared
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    var body: some View {
        let value = preferences.configuration(notch: notch)
        let material = value.usesMaterial(reduceTransparency: reduceTransparency)
        ZStack {
            if material { PopupMaterial().opacity(1 - value.fraction) }
            (notch ? Color.black : Color(nsColor: .windowBackgroundColor))
                .opacity(value.coverOpacity(reduceTransparency: reduceTransparency))
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

// Keeps the existing content styling without adding an opaque canvas.
@MainActor
struct PopupContentStyle: ViewModifier {
    func body(content: Content) -> some View {
        content.font(.body).tint(Theme.accent).groupBoxStyle(MatchdayGroupBoxStyle())
    }
}

@MainActor
struct PopupBackgroundSettingsView: View {
    var body: some View {
        GroupBox("Dropdown-Hintergrund") {
            VStack(alignment: .leading, spacing: 20) {
                PopupBackgroundControls(notch: false)
                Divider()
                PopupBackgroundControls(notch: true)
                Text("Nur der Hintergrund wird durchscheinend. Schrift, Logos und Bedienelemente bleiben unverändert sichtbar. Beide Einstellungen werden getrennt gespeichert.")
                    .font(.caption).foregroundStyle(.secondary)
            }.padding(.top, 6)
        }
    }
}

@MainActor
private struct PopupBackgroundControls: View {
    let notch: Bool
    @ObservedObject private var preferences = PopupBackgroundPreferences.shared
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorScheme) private var scheme
    private var value: PopupBackgroundConfiguration { preferences.configuration(notch: notch) }
    private var title: String { notch ? "Notch-Dropdown" : "Menüleisten-Popup" }
    private var mode: Binding<PopupBackgroundMode> {
        Binding(get: { value.mode }, set: { preferences.update(notch: notch, mode: $0) })
    }
    private var percent: Binding<Double> {
        Binding(get: { value.fraction * 100 },
                set: { preferences.update(notch: notch, transparency: $0 / 100) })
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title).font(.headline)
            Picker("Hintergrund", selection: mode) {
                ForEach(PopupBackgroundMode.allCases) { item in
                    Text(item.title).tag(item)
                }
            }.pickerStyle(.segmented)
            HStack(spacing: 12) {
                Text("Transparenz")
                Slider(value: percent, in: 0...100, step: 1)
                    .accessibilityLabel("Transparenz \(title)")
                    .accessibilityValue("\(Int(value.fraction * 100)) Prozent")
                Text("\(Int(value.fraction * 100)) %")
                    .monospacedDigit().frame(width: 50, alignment: .trailing)
            }
            .disabled(value.mode == .solid || reduceTransparency)
            Text("0 %: deckend · 100 %: Hintergrund vollständig durchsichtig")
                .font(.caption).foregroundStyle(.secondary)
            if reduceTransparency {
                Text("macOS: ‚Transparenz reduzieren‘ ist aktiv. Der Hintergrund bleibt deckend; deine Auswahl bleibt gespeichert.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            ZStack {
                PopupBackdrop(notch: notch)
                VStack(alignment: .leading, spacing: 8) {
                    Text("Vorschau · \(title)").font(.caption).foregroundStyle(.secondary)
                    HStack {
                        Image(systemName: "soccerball")
                        Text("Beispielverein").fontWeight(.semibold)
                        Spacer()
                        Text("2 : 1").monospacedDigit()
                    }
                    Text("Schrift und Ergebnis bleiben vollständig sichtbar.")
                        .font(.caption).foregroundStyle(.secondary)
                }.padding(14)
            }
            .frame(height: 106)
            .environment(\.colorScheme, notch ? .dark : scheme)
            .clipShape(RoundedRectangle(cornerRadius: 12))
            .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(Color.secondary.opacity(0.2)))
        }
    }
}
