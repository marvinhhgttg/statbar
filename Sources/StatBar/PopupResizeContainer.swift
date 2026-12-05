import AppKit
import SwiftUI

@MainActor
private final class PopupHeightGrip: NSView {
    var onBegin: (() -> Bool)?
    var onDrag: ((CGFloat) -> Void)?
    var onEnd: (() -> Void)?
    var onReset: (() -> Void)?
    var onStep: ((CGFloat) -> Bool)?
    private var startY: CGFloat = 0
    private var dragging = false
    private var hovered = false
    private var hoverArea: NSTrackingArea?

    override init(frame: NSRect) {
        super.init(frame: frame)
        setAccessibilityElement(true)
        setAccessibilityRole(.slider)
        setAccessibilityOrientation(.vertical)
        setAccessibilityLabel("Menühöhe anpassen")
        setAccessibilityHelp("Ziehen oder Pfeiltasten verwenden. Doppelklick: automatische Höhe.")
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }
    override var acceptsFirstResponder: Bool { true }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func resetCursorRects() {
        addCursorRect(bounds, cursor: .resizeUpDown)
    }
    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let hoverArea { removeTrackingArea(hoverArea) }
        let area = NSTrackingArea(rect: .zero,
            options: [.activeAlways, .mouseEnteredAndExited, .inVisibleRect], owner: self, userInfo: nil)
        addTrackingArea(area); hoverArea = area
    }
    override func mouseEntered(with event: NSEvent) { hovered = true; needsDisplay = true }
    override func mouseExited(with event: NSEvent) { hovered = false; needsDisplay = true }
    override func draw(_ dirtyRect: NSRect) {
        (hovered || dragging ? NSColor.labelColor : NSColor.secondaryLabelColor).setFill()
        NSBezierPath(roundedRect: NSRect(x: bounds.midX - 21, y: bounds.midY - 2,
            width: 42, height: 4), xRadius: 2, yRadius: 2).fill()
    }
    override func mouseDown(with event: NSEvent) {
        if event.clickCount >= 2 { dragging = false; onReset?(); return }
        startY = NSEvent.mouseLocation.y
        dragging = onBegin?() ?? false
        if dragging { window?.makeFirstResponder(self) }
        needsDisplay = true
    }
    override func mouseDragged(with event: NSEvent) {
        guard dragging else { return }
        NSCursor.resizeUpDown.set()
        onDrag?(startY - NSEvent.mouseLocation.y)
    }
    override func mouseUp(with event: NSEvent) {
        guard dragging else { return }
        dragging = false; onEnd?(); needsDisplay = true
        window?.invalidateCursorRects(for: self)
    }
    override func keyDown(with event: NSEvent) {
        if event.keyCode == 125 { _ = onStep?(40) }
        else if event.keyCode == 126 { _ = onStep?(-40) }
        else { super.keyDown(with: event) }
    }
    override func accessibilityValue() -> Any? {
        NSNumber(value: Double(window?.frame.height ?? 0))
    }
    override func accessibilityPerformIncrement() -> Bool { onStep?(40) ?? false }
    override func accessibilityPerformDecrement() -> Bool { onStep?(-40) ?? false }
}

/// Reserves a bottom strip outside the scrolling content, so it cannot scroll away.
@MainActor
final class PopupResizeContainer: NSView {
    private let scroll: NSScrollView
    private let backdrop: NSHostingView<PopupBackdrop>
    private let grip = PopupHeightGrip(frame: .zero)

    init(scroll: NSScrollView, frame: NSRect, notch: Bool,
         onBegin: @escaping () -> Bool, onDrag: @escaping (CGFloat) -> Void,
         onEnd: @escaping () -> Void, onReset: @escaping () -> Void,
         onStep: @escaping (CGFloat) -> Bool) {
        self.scroll = scroll
        self.backdrop = NSHostingView(rootView: PopupBackdrop(notch: notch))
        super.init(frame: frame)
        wantsLayer = true
        autoresizesSubviews = true
        if notch { appearance = NSAppearance(named: .darkAqua) }
        if let layer {
            layer.masksToBounds = true
            layer.cornerRadius = notch ? 18 : Theme.Radius.popup
            layer.backgroundColor = NSColor.clear.cgColor
            if notch {
                layer.maskedCorners = layer.isGeometryFlipped
                    ? [.layerMinXMaxYCorner, .layerMaxXMaxYCorner]
                    : [.layerMinXMinYCorner, .layerMaxXMinYCorner]
            }
        }
        grip.onBegin = onBegin; grip.onDrag = onDrag; grip.onEnd = onEnd
        grip.onReset = onReset; grip.onStep = onStep
        backdrop.sizingOptions = []
        backdrop.autoresizingMask = [.width, .height]
        addSubview(backdrop)
        addSubview(scroll); addSubview(grip)
        placeChildren()
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }
    override func layout() { super.layout(); placeChildren() }
    override func resizeSubviews(withOldSize oldSize: NSSize) { placeChildren() }
    private func placeChildren() {
        if backdrop.frame != bounds { backdrop.frame = bounds }
        let band = min(PopupVerticalSizing.gripHeight, max(0, bounds.height))
        let content = NSRect(x: 0, y: band, width: bounds.width, height: max(0, bounds.height - band))
        let handle = NSRect(x: 0, y: 0, width: bounds.width, height: band)
        if scroll.frame != content { scroll.frame = content }
        if grip.frame != handle { grip.frame = handle }
        // The outer AppKit scroll view is only a passive top-pinned host.
        // Actual scrolling belongs exclusively to the SwiftUI body below its header.
        if let document = scroll.documentView {
            let frame = NSRect(origin: .zero, size: scroll.contentSize)
            if document.frame != frame { document.frame = frame }
        }
        scroll.contentView.setBoundsOrigin(.zero)
        scroll.reflectScrolledClipView(scroll.contentView)
    }
}
