import SwiftUI
import AppKit

/// The menu-bar popup: a dense, scan-first scoreboard rather than one oversized
/// hero card. Every game is a two-line cell —
/// away over home, scores right-aligned and monospaced, state/clock in a fixed
/// leading column, a 3pt brand-color edge so the eye finds a game by team color.
/// The Smart-Focus pick (`controller.focusMatch`) sits at the top and is the one
/// row that expands with situation context + Watch/ESPN actions; everything else
/// stays tight so more games fit above the fold.
struct StatsPopupView: View {
    @ObservedObject private var fan = HSVFanCenter.shared
    @ObservedObject private var board = MatchBoard.shared
    @ObservedObject var controller: PopupController
    @ObservedObject private var liveTables = LiveLeagueTables.shared
    @ObservedObject private var network = NetworkMonitor.shared
    /// matchID of the row under the cursor, so a "Für die Menüleiste auswählen" affordance can
    /// appear on hover (discoverability: a bare row tap doesn't say it pins).
    @State private var hoveredRow: String?

    private var prefs: UserPreferencesManager { .shared }

    /// Hard ceiling on the popup's height. Past this the content scrolls — in
    /// SwiftUI, top-anchored — so the popup is never taller than the screen and
    /// always opens showing its top. Mirrors `PopupController.maxPopupHeight`.
    private var maxPopupHeight: CGFloat { max(1, controller.popupViewportHeight) }

    /// Reduce Motion: skip the goal-flash scale bounce (the green tint still fires
    /// as a non-motion cue).
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// Larger-text legibility (Settings → General). Scales the two fixed-size
    /// readouts (team name, score); semantic-font chrome scales via the injected
    /// dynamicTypeSize below. ponytail: a flat multiplier — the dense 320pt layout
    /// can't take per-style Dynamic Type without reflowing.
    private var textScale: CGFloat { prefs.largeText ? 1.3 : 1 }

    var body: some View {
        Group {
            if controller.isNotchPresentation {
                scene
                    .frame(width: controller.presentationWidth)
                    .frame(maxHeight: .infinity, alignment: .top)
                    .foregroundStyle(.white)
                    .background(Color.clear)
                    .environment(\.colorScheme, .dark)
                    .preferredColorScheme(.dark)
            } else {
                scene.modifier(PopupContentStyle())
                    .frame(width: 420)
                    .frame(maxHeight: .infinity, alignment: .top)
                    .clipShape(RoundedRectangle(cornerRadius: Theme.Radius.popup, style: .continuous))
            }
        }
        .sbInterface(notch: controller.isNotchPresentation)
        .background { PopupBackdrop(notch: controller.isNotchPresentation) }
        .environment(\.dynamicTypeSize, prefs.largeText ? .xLarge : .medium)
        .onPreferenceChange(PopupMeasuredHeightKey.self) { [controller, scene = controller.popupSceneKey] height in
            Task { @MainActor in controller.reportPopupHeight(height, scene: scene) }
        }
        .onPreferenceChange(PopupChromeHeightKey.self) { [controller, scene = controller.popupSceneKey] height in
            Task { @MainActor in controller.reportPopupChromeHeight(height, scene: scene) }
        }
    }

    private var scene: some View {
        SBUnifiedRoot(controller: controller, compact: true)
            .frame(maxHeight: maxPopupHeight, alignment: .top)
    }
}
