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
    @ObservedObject private var board = MatchBoard.shared
    @ObservedObject private var focus = NotchHSVFocus.shared
    init() {}
    private var mode: SBNotchPinQuickMode { SBNotchPinQuickLogic.mode(rotating: board.config.rotate && !board.activePins.isEmpty, manualID: focus.manualMatch?.matchID) }
    var body: some View {
        Group {
            Button { SBNotchPinQuickActions.automatic() } label: { Label("HSV-Automatik", systemImage: mode == .automatic ? "checkmark" : "soccerball") }
            Button { SBNotchPinQuickActions.rotate() } label: { Label("Pins abwechseln", systemImage: mode == .rotation ? "checkmark" : "arrow.triangle.2.circlepath") }
                .disabled(board.activePins.count < 2)
            Divider()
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
    init() {}
    private var mode: SBNotchPinQuickMode { SBNotchPinQuickLogic.mode(rotating: board.config.rotate && !board.activePins.isEmpty, manualID: focus.manualMatch?.matchID) }
    private var label: String {
        switch mode {
        case .automatic: return "Spiel für die Notch: HSV-Automatik"
        case .rotation: return "Spiel für die Notch: Pins abwechseln"
        case .fixed(_):
            if let match = focus.manualMatch { return "Notch: \(NotchScoreController.shortCode(match.homeTeam)) – \(NotchScoreController.shortCode(match.awayTeam))" }
            return "Spiel für die Notch wählen"
        }
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            Menu { SBNotchPinQuickMenuItems() } label: { Label(label, systemImage: "display").lineLimit(1) }
                .menuStyle(.borderlessButton).sbFont(16, weight: .semibold)
                .help("Aus allen angehefteten Spielen wählen, unabhängig vom Listenfilter")
            Text(mode == .rotation ? "Pins wechseln automatisch. Ein Ereignis-Vorrang pausiert den Wechsel vorübergehend." : (focus.manualMatch == nil ? "Standardmäßig das nächste HSV-Spiel. Ein Spiel aus dem Menü bleibt fest gewählt." : "Fest gewählt · Rotation pausiert. Bei Ereignis-Vorrang folgt deine Auswahl danach."))
                .sbFont(14).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        }
    }
}
