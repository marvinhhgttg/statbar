import AppKit
import SwiftUI
import Combine

private final class NotchSidePanel: NSPanel {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
    // Frames are validated against the physical screen band before presentation.
    // Do not let AppKit move the decorative bridge away from the camera cutout.
    nonisolated override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect { frameRect }
}

@MainActor
final class NotchScoreController {
    static let shared = NotchScoreController()
    private var panels: [NSPanel] = []
    private var connector: NSPanel?
    private var sourceMatch: Match?
    private var renderedMatch: Match?
    var displayedMatch: Match? { renderedMatch }
    private var renderedConfig: BoardConfiguration?
    private var renderedPreview = false
    private var renderedWingHeight: CGFloat = 0
    private var renderedWingWidth: CGFloat = 0
    private var previewUntil = Date.distantPast
    private var onClick: (() -> Void)?
    var onHide: (() -> Void)?
    private var timer: Timer?
    private var observers: [NSObjectProtocol] = []
    private var hiddenForSession = false
    private var sleeping = false
    private var isPreview: Bool { Date() < previewUntil }

    private init() {
        observers.append(NotificationCenter.default.addObserver(
            forName: MatchBoard.settingsDidChange, object: nil, queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                self?.hiddenForSession = false
                self?.refresh()
            }
        })
        observers.append(NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main
        ) { [weak self] _ in Task { @MainActor in self?.refresh() } })
        let workspace = NSWorkspace.shared.notificationCenter
        observers.append(workspace.addObserver(forName: NSWorkspace.screensDidSleepNotification, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in self?.sleeping = true; self?.hide() }
        })
        observers.append(workspace.addObserver(forName: NSWorkspace.screensDidWakeNotification, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in self?.sleeping = false; self?.refresh() }
        })
        observers.append(workspace.addObserver(forName: NSWorkspace.activeSpaceDidChangeNotification, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in self?.refresh() }
        })
    }
    func update(match: Match?, onClick: @escaping () -> Void) {
        NotchHSVFocus.shared.onChange = { [weak self] in self?.refresh() }
        NotchHSVFocus.shared.start()
        sourceMatch = NotchHSVFocus.shared.resolve(suggested: match)
        self.onClick = onClick
        refresh()
    }
    func revealForSelection() {
        hiddenForSession = false
        previewUntil = .distantPast
        refresh()
    }
    func showPreview() {
        previewUntil = Date().addingTimeInterval(10)
        hiddenForSession = false
        refresh()
    }
    var screenForDetails: NSScreen? {
        NSScreen.screens.first {
            $0.safeAreaInsets.top > 0 && $0.auxiliaryTopLeftArea != nil && $0.auxiliaryTopRightArea != nil
        }
    }
    func owns(window: NSWindow?) -> Bool {
        guard let window else { return false }
        return panels.contains { $0 === window } || connector === window
    }
    private func hide() {
        connector?.orderOut(nil)
        panels.forEach { $0.orderOut(nil) }
        onHide?()
    }
    private func hideSession() {
        hiddenForSession = true
        previewUntil = .distantPast
        refresh()
    }
    private static func makePanel() -> NSPanel {
        let panel = NotchSidePanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.hidesOnDeactivate = false
        panel.isFloatingPanel = true
        panel.becomesKeyOnlyIfNeeded = true
        panel.isMovable = false
        panel.isReleasedWhenClosed = false
        panel.animationBehavior = .none
        panel.level = .statusBar
        panel.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle]
        panel.appearance = NSAppearance(named: .darkAqua)
        return panel
    }
    static func makeConnectorPanel() -> NSPanel {
        let panel = makePanel()
        panel.isOpaque = true
        panel.backgroundColor = .black
        panel.ignoresMouseEvents = true
        let content = NSView(frame: .zero)
        content.setAccessibilityElement(false)
        panel.contentView = content
        return panel
    }
    private func refresh() {
        sourceMatch = NotchHSVFocus.shared.resolve(suggested: sourceMatch)
        if SBNotchEventFocus.shared.isPresenting { previewUntil = .distantPast }
        let config = MatchBoard.shared.config
        let wantsDisplay = isPreview || (!hiddenForSession && config.notchEnabled && sourceMatch != nil)
        guard wantsDisplay else {
            hide()
            timer?.invalidate()
            timer = nil
            return
        }
        if timer == nil {
            timer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
                Task { @MainActor in self?.refresh() }
            }
        }
        guard !sleeping, NSMenu.menuBarVisible(),
              let screen = NSScreen.screens.first(where: { $0.safeAreaInsets.top > 0 && $0.auxiliaryTopLeftArea != nil && $0.auxiliaryTopRightArea != nil }),
              let left = screen.auxiliaryTopLeftArea, let right = screen.auxiliaryTopRightArea,
              let frames = NotchSideLayout.frames(screen: screen.frame, leftArea: left, rightArea: right,
                topInset: screen.safeAreaInsets.top, preferredWidth: CGFloat(min(180, max(80, config.notchWidth))), gap: CGFloat(min(24, max(0, config.notchGap)))),
              let connectorFrame = NotchSideLayout.connectorFrame(for: frames, backingScale: screen.backingScaleFactor) else {
            hide()
            return
        }
        if panels.isEmpty { panels = [Self.makePanel(), Self.makePanel()] }
        if connector == nil { connector = Self.makeConnectorPanel() }
        if renderedMatch != sourceMatch || renderedConfig != config || renderedPreview != isPreview || renderedWingHeight != frames.left.height || renderedWingWidth != frames.left.width || panels[0].contentView == nil {
            renderedMatch = sourceMatch
            renderedConfig = config
            renderedPreview = isPreview
            renderedWingHeight = frames.left.height
            renderedWingWidth = frames.left.width
            for home in [true, false] {
                let view = NotchBoardWing(match: sourceMatch, home: home, preview: isPreview,
                    showCodes: config.showTeamCodes, wingWidth: frames.left.width, wingHeight: frames.left.height,
                    click: { [weak self] in
                        if self?.isPreview == true { MatchBoardWindow.shared.show(tab: 2) }
                        else { self?.onClick?() }
                    }, hide: { [weak self] in self?.hideSession() })
                let hosting = NSHostingView(rootView: view.id("\(sourceMatch?.matchID ?? "preview"):\(home):\(isPreview)"))
                hosting.sizingOptions = []
                hosting.autoresizingMask = [.width, .height]
                hosting.setFrameSize(NSSize(width: frames.left.width, height: frames.left.height))
                hosting.wantsLayer = true
                hosting.layer?.masksToBounds = true
                panels[home ? 0 : 1].contentView = hosting
            }
        }
        for (panel, frame) in zip(panels, [frames.left, frames.right]) {
            panel.setFrame(frame, display: true)
            if !panel.isVisible { panel.orderFrontRegardless() }
        }
        if let connector {
            connector.setFrame(connectorFrame, display: true)
            if !connector.isVisible { connector.order(.below, relativeTo: panels[0].windowNumber) }
        }
    }
    static func shortCode(_ name: String) -> String {
        let known: [String: String] = [
            "Hamburger SV": "HSV", "Hamburg SV": "HSV", "FC Bayern München": "FCB",
            "Borussia Dortmund": "BVB", "Bayer 04 Leverkusen": "B04",
            "RB Leipzig": "RBL", "SC Freiburg": "SCF", "FC Augsburg": "FCA",
            "TSG Hoffenheim": "TSG", "1. FC Köln": "KOE", "1. FC Union Berlin": "FCU",
            "1. FSV Mainz 05": "M05", "Borussia Mönchengladbach": "BMG",
            "Eintracht Frankfurt": "SGE", "SC Paderborn 07": "SCP",
            "SV 07 Elversberg": "ELV", "SV Elversberg": "ELV", "FC Schalke 04": "S04",
            "VfB Stuttgart": "VFB", "SV Werder Bremen": "SVW", "Werder Bremen": "SVW",
            "1. FC Heidenheim 1846": "HDH", "1. FC Magdeburg": "FCM",
            "1. FC Nürnberg": "FCN", "Arminia Bielefeld": "DSC", "Dynamo Dresden": "SGD",
            "Energie Cottbus": "COT", "Hannover 96": "H96", "Hertha BSC": "BSC",
            "Holstein Kiel": "KSV", "1. FC Kaiserslautern": "FCK", "Karlsruher SC": "KSC",
            "SV Darmstadt 98": "SVD", "SpVgg Greuther Fürth": "SGF", "FC St. Pauli": "STP",
            "Eintracht Braunschweig": "EBS", "VfL Bochum": "BOC", "VfL Osnabrück": "OSN",
            "VfL Wolfsburg": "WOB"
        ]
        if let code = known.first(where: { OpenLigaIdentity.same($0.key, name) })?.value { return code }
        if let abbreviation = TeamCatalog.all.first(where: { OpenLigaIdentity.same($0.name, name) })?.abbreviation,
           !abbreviation.isEmpty, abbreviation.count <= 4 { return abbreviation.uppercased() }
        let letters = name.folding(options: .diacriticInsensitive, locale: Locale(identifier: "de_DE"))
            .filter { $0.isLetter || $0.isNumber }
        return String(letters.prefix(3)).uppercased()
    }
}

@MainActor
private struct NotchBoardWing: View {
    @ObservedObject private var notchEvents = SBNotchEventFocus.shared
    @ObservedObject private var notchFocus = NotchHSVFocus.shared
    @State private var notchClock = Date()
    @ObservedObject private var fan = HSVFanCenter.shared
    let match: Match?
    let home: Bool
    let preview: Bool
    let showCodes: Bool
    let wingWidth: CGFloat
    let wingHeight: CGFloat
    private var notchScale: CGFloat { NotchFlushMetrics.scale(forHeight: wingHeight) }
    let click: () -> Void
    let hide: () -> Void
    private var name: String { guard let match, !preview else { return home ? "Heim" : "Gast" }; return home ? match.homeTeam : match.awayTeam }
    private var value: String {
        if let match, !preview,
           let countdown = NotchHSVPolicy.countdown(until: match.kickoff, final: match.isFinal, now: notchClock) {
            return home ? match.kickoff!.formatted(.dateTime.weekday(.abbreviated)) : countdown.text
        }
        if let match, !preview, MatchNoticeLogic.isStale(match) { return "–" }
        if let match, !preview, !match.hasReportedScore, !match.isFinal,
           let date = match.kickoff, date <= notchClock { return home ? "–" : "offen" }
        if fan.spoiler && !preview { return "–" }
        guard let match, !preview else { return "–" }
        if match.hasReportedScore { return String(home ? match.homeScore : match.awayScore) }
        if match.hasUnconfirmedStatus { return "–" }
        return match.kickoff.map { home ? $0.formatted(.dateTime.weekday(.abbreviated)) : $0.formatted(date: .omitted, time: .shortened) } ?? "–"
    }
    private var hint: String {
        if let match, !preview,
           let countdown = NotchHSVPolicy.countdown(until: match.kickoff, final: match.isFinal, now: notchClock) {
            return home ? match.kickoff!.formatted(date: .omitted, time: .shortened) : (SBPokalLogic.isCup(match.league) ? "Pokal · " + countdown.unit : countdown.unit)
        }
        if let match, !preview, MatchNoticeLogic.isStale(match) { return home ? "" : "ALT" }
        if let match, !preview, !match.hasReportedScore, !match.isFinal,
           let date = match.kickoff, date <= notchClock {
            if !home && !fan.spoiler, let plan = SBPlannedClockLogic.state(kickoff: date, finished: false,
                    stale: !UserPreferencesManager.shared.enabledLeagues.contains(match.league), now: notchClock).notch { return plan }
            return home ? "" : "STATUS"
        }
        if fan.spoiler && !preview { return "" }
        if preview { return "VORSCHAU" }
        if let eventHint = notchEvents.hint(for: match) { return home ? "" : eventHint }
        guard !home, let match else { return "" }
        if let plan = SBPlannedClockLogic.state(kickoff: match.kickoff, finished: match.isFinal,
                stale: MatchNoticeLogic.isStale(match) || !UserPreferencesManager.shared.enabledLeagues.contains(match.league), now: notchClock).notch { return plan }
        if SBPokalLogic.isCup(match.league) { return "Pokal · " + match.gameClock }
        return match.isFinal ? "FT" : (match.hasReportedScore ? "Stand" : (match.hasUnconfirmedStatus ? "offen" : ""))
    }
    var body: some View {
        Button(action: click) {
            HStack(spacing: 5) {
                if home { crest; code; Spacer(minLength: 1); score }
                else { score; Spacer(minLength: 1); code; crest }
            }
            .padding(.horizontal, 10)
            .frame(width: wingWidth, height: wingHeight)
            .foregroundStyle(.white)
            .background(Color.black)
            .clipShape(NotchFlushWingShape(home: home))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onReceive(Timer.publish(every: 1, on: .main, in: .common).autoconnect()) { notchClock = $0 }
        .help(fan.spoiler ? "HSV · Spoilerschutz aktiv" : (preview ? "VORSCHAU – keine echten Spielstände" : "\(name) · \(value)\n\(match?.detail ?? "")\nKlick: Spieldetail. Rechtsklick: weitere Aktionen."))
        .contextMenu {
            SBNotchPinQuickMenuItems()
            Divider()
            if !preview { Button("Spieldetails öffnen", action: click) }
            Button("Notch-Einstellungen …") { SBUnifiedWindow.shared.present(.notch) }
            Button("Bis zum Neustart ausblenden", action: hide)
        }
        .accessibilityLabel(preview ? "Notch-Vorschau" : "\(name), \(value), \(hint)")
    }
    @ViewBuilder private var code: some View {
        if showCodes { Text(preview ? name.uppercased() : NotchScoreController.shortCode(name)).font(.system(size: 13 * notchScale, weight: .semibold)).lineLimit(1).minimumScaleFactor(0.8) }
    }
    // StatBar: Wochentag und Uhrzeit gleich groß.
    private var notchValuePointSize: CGFloat {
        if let match, !preview, NotchHSVPolicy.countdown(until: match.kickoff, final: match.isFinal, now: notchClock) != nil { return 14 * notchScale }
        if !preview, let match,
           !match.hasReportedScore,
           !match.hasUnconfirmedStatus,
           match.kickoff != nil {
            return 14 * notchScale
        }
        return (value.count > 3 ? 14 : 21) * notchScale
    }

    private var score: some View {
        Text(value)
            .font(.system(size: notchValuePointSize, weight: .bold, design: .default))
            .monospacedDigit()
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            .frame(minWidth: max(18, CGFloat(hint.count) * 4.5) * notchScale)
            .frame(height: wingHeight)
            .overlay(alignment: .bottom) {
                if !hint.isEmpty {
                    Text(hint)
                        .font(.system(size: 8.5 * notchScale, weight: .medium))
                        .foregroundStyle(.white.opacity(0.82))
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                        .padding(.bottom, notchScale)
                }
            }
    }
    private var crest: some View {
        Group {
            if let match, !preview {
                LogoView(teamID: name, sport: match.sport, league: match.league, label: name, size: 18 * notchScale, overrideURL: home ? match.homeLogo : match.awayLogo)
            } else { Image(systemName: "soccerball").font(.system(size: 18 * notchScale)) }
        }
        .frame(width: 18 * notchScale, height: 18 * notchScale)
        .clipped()
        .fixedSize()
    }
}
