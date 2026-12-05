import AppKit

/// Presentation routing only; no changes to the popup or menu-bar selection.
enum StatusIconClickPolicy {
    static func opensContextMenu(type: NSEvent.EventType, modifiers: NSEvent.ModifierFlags) -> Bool {
        type == .rightMouseUp || (type == .leftMouseUp && modifiers.contains(.control))
    }
}
