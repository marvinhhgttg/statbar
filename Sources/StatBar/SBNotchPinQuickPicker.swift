import SwiftUI

@MainActor
enum SBNotchPinQuickActions {
    private static func reveal() {
        if !MatchBoard.shared.config.notchEnabled { MatchBoard.shared.config.notchEnabled = true }
        NotchScoreController.shared.revealForSelection()
    }
    static func choose(_ match: Match) {
        let board = MatchBoard.shared
        guard SBNotchPinQuickLogic.canChoose(match, pins: board.pins, enabled: UserPreferencesManager.shared.enabledLeagues) else { return }
        board.select(match.matchID)
        NotchHSVFocus.shared.selectManual(match)
        reveal()
    }
    static func automatic() {
        let board = MatchBoard.shared
        if board.config.rotate { board.config.rotate = false }
        NotchHSVFocus.shared.useAutomatic()
        reveal()
    }
    static func rotate() {
        let board = MatchBoard.shared
        guard board.activePins.count > 1 else { return }
        NotchHSVFocus.shared.useAutomatic()
        if !board.config.rotate { board.config.rotate = true }
        reveal()
    }
    static func next() {
        let board = MatchBoard.shared
        if board.config.rotate { board.next(); reveal(); return }
        if let match = SBNotchPinQuickLogic.next(board.pins, current: NotchHSVFocus.shared.manualMatch?.matchID ?? board.selectedID,
                enabled: UserPreferencesManager.shared.enabledLeagues) { choose(match) }
    }
    static func isChosen(_ match: Match) -> Bool {
        guard !MatchBoard.shared.config.rotate, let manual = NotchHSVFocus.shared.manualMatch else { return false }
        return manual.matchID == match.matchID && manual.league == match.league
    }
}
@MainActor
struct SBNotchPinQuickMenuItems: View {
    @ObservedObject private var events = SBNotchEventFocus.shared
    @ObservedObject private var board = MatchBoard.shared
    @ObservedObject private var focus = NotchHSVFocus.shared
    init() {}
    private var mode: SBNotchPinQuickMode { SBNotchPinQuickLogic.mode(rotating: board.config.rotate && !board.activePins.isEmpty, manualID: focus.manualMatch?.matchID) }
    var body: some View {
        Group {
            if events.hasEvent {
                Button("Dieses Ereignis überspringen") { events.skip() }
                Button("Zur gewählten Anzeige zurück") { events.resumeNormal() }
                Divider()
            }
            Button { SBNotchPinQuickActions.automatic() } label: { Label("HSV-Automatik", systemImage: mode == .automatic ? "checkmark" : "soccerball") }
            Button { SBNotchPinQuickActions.rotate() } label: { Label("Pins abwechseln", systemImage: mode == .rotation ? "checkmark" : "arrow.triangle.2.circlepath") }
                .disabled(board.activePins.count < 2)
            Divider()
            if let manual = focus.manualMatch, !board.isPinned(manual) {
                Text("Fest gewählt: " + manual.homeTeam + " – " + manual.awayTeam)
                Button("Aktuelles Spiel zusätzlich anheften") { board.pin(manual) }.disabled(board.pins.count >= 30)
                Divider()
            }
            if board.pins.isEmpty { Text("Noch keine Spiele angeheftet") }
            ForEach(SBNotchPinQuickLogic.options(board.pins)) { pin in
                Button { SBNotchPinQuickActions.choose(pin.match) } label: {
                    Label(title(pin.match), systemImage: SBNotchPinQuickActions.isChosen(pin.match) ? "checkmark" : "display")
                }.disabled(!UserPreferencesManager.shared.enabledLeagues.contains(pin.match.league))
                    .accessibilityAddTraits(SBNotchPinQuickActions.isChosen(pin.match) ? .isSelected : [])
            }
        }
    }
    private func title(_ match: Match) -> String {
        let date = match.kickoff.map { $0.formatted(date: .abbreviated, time: .shortened) } ?? "Termin offen"
        let competition = LeagueCatalog.byID(match.league)?.displayName ?? match.league
        let paused = UserPreferencesManager.shared.enabledLeagues.contains(match.league) ? "" : " · Abruf pausiert"
        return "\(match.homeTeam) – \(match.awayTeam) · \(competition) · \(date)\(paused)"
    }
}
@MainActor
struct SBNotchPinQuickPicker: View {
    @ObservedObject private var board = MatchBoard.shared
    @ObservedObject private var focus = NotchHSVFocus.shared
    @ObservedObject private var center = HSVFanCenter.shared
    @ObservedObject private var events = SBNotchEventFocus.shared
    init() {}
    private var mode: SBNotchPinQuickMode { SBNotchPinQuickLogic.mode(rotating: board.config.rotate && !board.activePins.isEmpty, manualID: focus.manualMatch?.matchID) }
    private var selected: String {
        switch mode {
        case .automatic: return "HSV-Automatik"
        case .rotation: return "Pins abwechseln"
        case .fixed(_):
            guard let match = focus.manualMatch else { return "Festes Spiel" }
            return NotchScoreController.shortCode(match.homeTeam) + " – " + NotchScoreController.shortCode(match.awayTeam)
        }
    }
    private var explanation: String {
        if center.spoiler { return "Spoilerschutz aktiv · keine Ergebnisanzeige" }
        if !board.config.notchEnabled { return "Anzeige ausgeschaltet · Auswahl im Menü aktiviert die Notch" }
        switch mode {
        case .automatic: return "Automatisch das nächste HSV-Spiel"
        case .rotation: return board.activePins.count > 1 ? "Angeheftete Spiele wechseln automatisch" : "Ein aktiver Pin · weitere Spiele zum Wechseln anheften"
        case .fixed(_):
            if let manual = focus.manualMatch, !UserPreferencesManager.shared.enabledLeagues.contains(manual.league) { return "Fest gewählt · Abruf pausiert · gespeicherter Stand" }
            return "Fest gewählt · Rotation aus"
        }
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Menu { SBNotchPinQuickMenuItems() } label: {
                Label("Notch: " + (board.config.notchEnabled ? selected : "Aus"), systemImage: "display").lineLimit(1)
            }.menuStyle(.borderlessButton).sbFont(16, weight: .semibold)
                .help("Eine Notch-Auswahl für alle Ansichten. Die Pins sind unabhängig vom Listenfilter verfügbar.")
            TimelineView(.periodic(from: .now, by: 1)) { _ in
                if let actual = events.presentationDescription {
                    Text("Ereignis: " + actual + " · danach: " + selected).sbFont(14).foregroundStyle(.orange)
                        .fixedSize(horizontal: false, vertical: true)
                } else { Text(explanation).sbFont(14).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true) }
            }
        }
    }
}
