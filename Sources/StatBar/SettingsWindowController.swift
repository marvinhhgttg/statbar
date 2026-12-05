import AppKit
import SwiftUI

/// Hosts SettingsView in a standalone NSWindow, separate from the menu bar
/// popover.
@MainActor
final class SettingsWindowController {
    private var window: NSWindow?
    private let viewModel = SettingsViewModel()

    /// Refresh the menu bar after a setting changes.
    var onPreferencesChanged: (() -> Void)? {
        get { viewModel.onPreferencesChanged }
        set { viewModel.onPreferencesChanged = newValue }
    }

    /// Set by AppDelegate to trigger an update check. Defaults to a no-op
    /// so the window is safe to present before wiring.
    var onCheckForUpdates: () -> Void = {}

    func show() {
        AppDelegate.dismissTransientInterface()
        if let window {
            NSApp.activate(ignoringOtherApps: true)
            window.makeKeyAndOrderFront(nil)
            return
        }

        let root = SettingsView(viewModel: self.viewModel, onCheckForUpdates: self.onCheckForUpdates)
        let hosting = NSHostingController(rootView: root)

        let window = NSWindow(contentViewController: hosting)
        window.title = "StatBar · Einstellungen"
        window.styleMask = [.titled, .closable, .miniaturizable, .resizable]
        window.isReleasedWhenClosed = false
        window.setContentSize(NSSize(width: 640, height: 760))
        window.minSize = NSSize(width: 520, height: 540)
        window.center()

        self.window = window

        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
    }
}
