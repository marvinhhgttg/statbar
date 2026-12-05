import AppKit
import SwiftUI

@MainActor
private final class TableScrollMemory {
    static let shared = TableScrollMemory()
    var offsets: [String: CGFloat] = [:]
    func put(_ value: CGFloat, key: String) {
        guard value.isFinite else { return }
        if offsets.count > 300 { offsets.removeAll() }
        offsets[key] = max(0, value)
    }
}
private final class TableDocumentClip: NSClipView {
    override var isFlipped: Bool { true }
    override func constrainBoundsRect(_ proposed: NSRect) -> NSRect {
        var result = super.constrainBoundsRect(proposed)
        result.origin.x = 0
        result.origin.y = SBScrollViewportGeometry.offset(proposed.origin.y,
            document: documentView?.frame.height ?? 0, viewport: bounds.height)
        return result
    }
}
private final class TableNativeScroll: NSScrollView {
    var layoutCallback: (() -> Void)?
    override func layout() { super.layout(); layoutCallback?() }
    override func resizeSubviews(withOldSize oldSize: NSSize) { super.resizeSubviews(withOldSize: oldSize); layoutCallback?() }
}
private struct SBScrollDocumentHeightKey: PreferenceKey {
    static var defaultValue: CGFloat { 0 }
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) { value = max(value, nextValue()) }
}
@MainActor
struct SBWidthBoundScrollDocument<Content: View>: View {
    let content: Content
    let width: CGFloat
    let onLayout: @MainActor @Sendable () -> Void
    var body: some View {
        content.frame(width: width, alignment: .topLeading)
            .fixedSize(horizontal: false, vertical: true)
            .background(GeometryReader { proxy in
                Color.clear.preference(key: SBScrollDocumentHeightKey.self, value: proxy.size.height)
            })
            .onPreferenceChange(SBScrollDocumentHeightKey.self) { [onLayout] height in
                guard height.isFinite, height > 0 else { return }
                Task { @MainActor in onLayout() }
            }
    }
}
struct RememberedScroll<Content: View>: View {
    let key: String
    var reportHeight = true
    let content: Content
    init(key: String, reportHeight: Bool = true, @ViewBuilder content: () -> Content) {
        self.key = key; self.reportHeight = reportHeight; self.content = content()
    }
    @State private var naturalHeight: CGFloat = 0
    var body: some View {
        RememberedNativeScroll(key: key, content: content.environment(\.dynamicTypeSize, UserPreferencesManager.shared.largeText ? .xLarge : .medium)) { height in
            if abs(naturalHeight - height) > 0.5 { naturalHeight = height }
        }
        .frame(minWidth: 0, maxWidth: .infinity, minHeight: 0, maxHeight: .infinity, alignment: .topLeading)
        .clipped().contentShape(Rectangle())
        .preference(key: PopupMeasuredHeightKey.self,
            value: reportHeight ? (naturalHeight > 0 ? naturalHeight : .infinity) : 0)
    }
}
private struct RememberedNativeScroll<Content: View>: NSViewRepresentable {
    let key: String
    let content: Content
    let heightChanged: @MainActor (CGFloat) -> Void
    func makeCoordinator() -> Coordinator { Coordinator() }
    func sizeThatFits(_ proposal: ProposedViewSize, nsView: TableNativeScroll, context: Context) -> CGSize? {
        SBScrollViewportGeometry.viewport(width: proposal.width, height: proposal.height)
    }
    func makeNSView(context: Context) -> TableNativeScroll {
        let scroll = TableNativeScroll()
        scroll.contentView = TableDocumentClip()
        scroll.hasVerticalScroller = true
        scroll.hasHorizontalScroller = false
        scroll.scrollerStyle = .overlay
        scroll.drawsBackground = false
        scroll.automaticallyAdjustsContentInsets = false
        scroll.wantsLayer = true
        scroll.layer?.masksToBounds = true
        scroll.contentView.wantsLayer = true
        scroll.contentView.layer?.masksToBounds = true
        if #available(macOS 14.0, *) {
            scroll.clipsToBounds = true
            scroll.contentView.clipsToBounds = true
        }
        let host = NSHostingView(rootView: SBWidthBoundScrollDocument(content: content, width: 1, onLayout: {}))
        host.sizingOptions = [.intrinsicContentSize]
        scroll.documentView = host
        context.coordinator.connect(scroll, host: host, key: key, callback: heightChanged)
        return scroll
    }
    func updateNSView(_ view: TableNativeScroll, context: Context) {
        context.coordinator.update(key: key, root: content, callback: heightChanged)
    }
    static func dismantleNSView(_ view: TableNativeScroll, coordinator: Coordinator) { coordinator.stop() }
    @MainActor
    final class Coordinator: NSObject {
        private weak var scroll: TableNativeScroll?
        private var host: NSHostingView<SBWidthBoundScrollDocument<Content>>?
        private var key = ""
        private var tokens: [NSObjectProtocol] = []
        private var working = false
        private var restoreOffset: CGFloat?
        private var reported: CGFloat = 0
        private var callback: (@MainActor (CGFloat) -> Void)?
        private func wrapped(_ root: Content, width: CGFloat) -> SBWidthBoundScrollDocument<Content> {
            let identity = key
            return SBWidthBoundScrollDocument(content: root, width: max(1, width), onLayout: { [weak self] in
                guard let self, self.key == identity else { return }
                self.layoutDocument()
            })
        }
        func connect(_ scroll: TableNativeScroll, host: NSHostingView<SBWidthBoundScrollDocument<Content>>, key: String,
                     callback: @escaping @MainActor (CGFloat) -> Void) {
            self.scroll = scroll; self.host = host; self.key = key; self.callback = callback
            restoreOffset = TableScrollMemory.shared.offsets[key] ?? 0
            host.rootView = wrapped(host.rootView.content, width: max(1, scroll.contentSize.width))
            host.postsFrameChangedNotifications = true
            scroll.contentView.postsBoundsChangedNotifications = true
            tokens.append(NotificationCenter.default.addObserver(forName: NSView.frameDidChangeNotification,
                object: host, queue: .main) { [weak self] _ in MainActor.assumeIsolated { self?.layoutDocument() } })
            tokens.append(NotificationCenter.default.addObserver(forName: NSView.boundsDidChangeNotification,
                object: scroll.contentView, queue: .main) { [weak self] _ in
                    MainActor.assumeIsolated {
                        guard let self, !self.working, self.restoreOffset == nil, let scroll = self.scroll else { return }
                        TableScrollMemory.shared.put(scroll.contentView.bounds.minY, key: self.key)
                    }
                })
            scroll.layoutCallback = { [weak self] in self?.layoutDocument() }
            Task { @MainActor [weak self] in self?.layoutDocument() }
        }
        func update(key: String, root: Content, callback: @escaping @MainActor (CGFloat) -> Void) {
            if self.key != key {
                if let scroll { TableScrollMemory.shared.put(scroll.contentView.bounds.minY, key: self.key) }
                self.key = key; restoreOffset = TableScrollMemory.shared.offsets[key] ?? 0
            }
            self.callback = callback
            if let host { host.rootView = wrapped(root, width: max(1, scroll?.contentSize.width ?? 1)) }
            Task { @MainActor [weak self] in self?.layoutDocument() }
        }
        func layoutDocument() {
            guard !working, let scroll, let host, scroll.contentSize.width > 1 else { return }
            working = true
            defer { working = false }
            let current = restoreOffset ?? scroll.contentView.bounds.minY
            let width = scroll.contentSize.width
            if host.rootView.width != width {
                host.rootView = wrapped(host.rootView.content, width: width)
            }
            if abs(host.frame.width - width) > 0.25 {
                host.setFrameSize(NSSize(width: width, height: max(1, host.frame.height)))
            }
            host.layoutSubtreeIfNeeded()
            guard let size = SBScrollViewportGeometry.document(width: width, height: host.fittingSize.height) else { return }
            let frame = NSRect(origin: .zero, size: size)
            if host.frame != frame { host.frame = frame }
            let y = SBScrollViewportGeometry.offset(current, document: size.height, viewport: scroll.contentSize.height)
            scroll.contentView.scroll(to: NSPoint(x: 0, y: y))
            scroll.reflectScrolledClipView(scroll.contentView)
            restoreOffset = nil
            TableScrollMemory.shared.put(y, key: key)
            if abs(size.height - reported) > 0.5 {
                reported = size.height
                Task { @MainActor [weak self] in self?.callback?(size.height) }
            }
        }
        func stop() {
            if let scroll { TableScrollMemory.shared.put(scroll.contentView.bounds.minY, key: key); scroll.layoutCallback = nil }
            for token in tokens { NotificationCenter.default.removeObserver(token) }
            tokens.removeAll(); host = nil; callback = nil
        }
    }
}
