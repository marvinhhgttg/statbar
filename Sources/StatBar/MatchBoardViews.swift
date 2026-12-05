import SwiftUI
import AppKit
import Combine

@MainActor
final class MatchBoardWindow {
    static let shared = MatchBoardWindow()
    var isVisible: Bool { SBUnifiedWindow.shared.isVisible }
    func show(tab: Int = 0) {
        switch tab {
        case 1: SBUnifiedWindow.shared.show(section: .games, mode: .clubs)
        case 2: SBUnifiedWindow.shared.present(.notch)
        case 3: SBUnifiedWindow.shared.present(.data)
        case 4: SBUnifiedWindow.shared.show(section: .tables, leagueID: "ger.1")
        case 5: SBUnifiedWindow.shared.show(section: .tables, leagueID: "ger.2")
        case 6: SBUnifiedWindow.shared.show(section: .tables, leagueID: FrauenBundesliga.leagueID)
        default: SBUnifiedWindow.shared.show(section: .games, mode: .pinned)
        }
    }
}
@MainActor
struct MatchBoardView: View {
    var body: some View {
        if let controller = AppDelegate.unifiedPopupController { SBUnifiedRoot(controller: controller, compact: false) }
        else { Text("StatBar wird gestartet …") }
    }
}

@MainActor
struct PinnedGamesSection: View {
    @ObservedObject private var board = MatchBoard.shared
    @ObservedObject private var filters = SBCompetitionFilters.shared
    var compact = false
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Angeheftet").sbFont(17, weight: .semibold)
            ForEach(SBPinChronology.preview(board.pins, leagueID: filters.pinLeagueID, limit: compact ? 4 : nil)) { pin in
                BoardMatchRow(match: pin.match, compact: compact)
            }
            Button("Alle angehefteten Spiele …") { MatchBoardWindow.shared.show() }
        }
    }
}

@MainActor
struct BoardMatchRow: View {
    @ObservedObject private var board = MatchBoard.shared
    let match: Match
    var compact = false
    var removable = false
    var open: ((Match) -> Void)? = nil
    @Environment(\.sbPopupOpacity) private var surface
    @Environment(\.sbStandaloneWindow) private var standalone
    @State private var dataShown = false
    private var enabled: Bool { UserPreferencesManager.shared.enabledLeagues.contains(match.league) }
    private var chosen: Bool { SBNotchPinQuickActions.isChosen(match) }
    private func details() { if let open { open(match) } else { board.open(match) } }
    private var date: String {
        guard let date = match.kickoff else { return "Termin offen" }
        let calendar = Calendar.current
        let day = calendar.isDateInToday(date) ? "Heute" : (calendar.isDateInTomorrow(date) ? "Morgen" : date.formatted(date: .abbreviated, time: .omitted))
        return day + " · " + date.formatted(date: .omitted, time: .shortened)
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            Button(action: details) {
                VStack(alignment: .leading, spacing: 7) {
                    HStack(alignment: .top) {
                        Text((LeagueCatalog.byID(match.league)?.displayName ?? match.league) + (match.stage.map { " · " + $0 } ?? ""))
                        Spacer(minLength: 4)
                        Text(date).multilineTextAlignment(.trailing)
                    }.sbFont(14).foregroundStyle(.secondary)
                    HStack(spacing: 8) {
                        LogoView(teamID: match.homeTeam, sport: match.sport, league: match.league, label: match.homeTeam, size: 22, overrideURL: match.homeLogo)
                        Text(match.homeTeam).sbFont(16, weight: .semibold).lineLimit(2).frame(maxWidth: .infinity, alignment: .leading)
                        Text(MatchdayPresentation.score(match)).sbFont(21, weight: .bold).monospacedDigit().fixedSize()
                        Text(match.awayTeam).sbFont(16, weight: .semibold).lineLimit(2).frame(maxWidth: .infinity, alignment: .trailing)
                        LogoView(teamID: match.awayTeam, sport: match.sport, league: match.league, label: match.awayTeam, size: 22, overrideURL: match.awayLogo)
                    }
                    Text(MatchBoardLogic.state(match) + (SBPokalLogic.isCup(match.league) && !match.gameClock.isEmpty ? " · " + match.gameClock : ""))
                        .sbFont(14).foregroundStyle(.secondary)
                }.frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle())
            }.buttonStyle(.plain).help("Spieldetails öffnen – die Notch-Auswahl bleibt unverändert")
            SBPlannedClockBadge(match: match)
            if !enabled { Text("Abruf pausiert · gespeicherter Stand").sbFont(14).foregroundStyle(.orange) }
            if match.detail.contains("Abruf fehlgeschlagen") { Text("Abruf fehlgeschlagen · gespeicherter Stand").sbFont(14).foregroundStyle(.orange) }
            if board.isPinned(match) && !board.matches.contains(where: { $0.matchID == match.matchID }) {
                Text("Gespeicherter Pin · nicht im aktuellen Abruffenster").sbFont(14).foregroundStyle(.secondary)
            }
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 7) { actions }
                VStack(alignment: .leading, spacing: 7) { actions }
            }
        }
        .padding(12)
        .background(standalone ? Theme.surface.opacity(surface) : (chosen ? Theme.accent.opacity(0.10 * surface) : Color.secondary.opacity(0.045 * surface)), in: RoundedRectangle(cornerRadius: 10))
        .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(chosen ? Theme.accent.opacity(0.35 * (standalone ? 1 : surface)) : Color.secondary.opacity(0.16 * (standalone ? 1 : surface))))
        .popover(isPresented: $dataShown) { SourceFreshnessView(match: match).padding(18).frame(width: 420) }
        .accessibilityElement(children: .contain)
    }
    @ViewBuilder private var actions: some View {
        Button("Details", action: details)
        Button { SBUnifiedNotchActions.show(match) } label: { Label(chosen ? "In Notch gewählt" : "In Notch", systemImage: chosen ? "checkmark.circle.fill" : "display") }
            .disabled(!enabled).help("Dieses Spiel fest anzeigen; automatische Rotation pausieren")
        Button { board.toggle(match) } label: { Label(board.isPinned(match) ? "Angeheftet" : "Anheften", systemImage: board.isPinned(match) ? "pin.fill" : "pin") }
            .help("Ändert nur die Merkliste, nicht die Notch-Auswahl")
        Menu {
            Button("Kalenderdatei exportieren …") { MatchCalendarExport.save(matches: [match]) }
                .disabled(match.isFinal || (match.kickoff ?? .distantPast) <= Date())
            Button("Dateninfo …") { dataShown = true }
        } label: { Image(systemName: "ellipsis.circle") }.menuStyle(.borderlessButton).fixedSize().help("Weitere Spielaktionen")
    }
}

@MainActor
struct SourceFreshnessView: View {
    @ObservedObject private var board = MatchBoard.shared
    @ObservedObject private var network = NetworkMonitor.shared
    let match: Match?
    @State private var expanded = false
    private var lastSuccess: Date? {
        let shortcut = match.flatMap { OpenLigaDBProvider.leagues[$0.league] }
        return board.health.filter { health in
            health.path.hasPrefix("getmatchdata/") && (shortcut == nil || health.path.contains("/\(shortcut!)/"))
        }.compactMap(\.lastSuccess).max()
    }
    var body: some View {
        DisclosureGroup(isExpanded: $expanded) { fullDetails } label: {
            Text((!network.isOnline ? "Offline · " : "") + (lastSuccess.map {
                "Ligaspieldaten · Netzabruf " + $0.formatted(date: .omitted, time: .standard)
            } ?? "Ligaspieldaten · noch kein Netzabruf"))
                .sbFont(14).foregroundStyle(.secondary)
        }.sbFont(14).fixedSize(horizontal: false, vertical: true)
    }
    private var fullDetails: some View {
        VStack(alignment: .leading, spacing: 2) {
            if !network.isOnline { Text("Offline · gespeicherte Daten").foregroundStyle(.orange) }
            if match?.detail.contains("Abruf fehlgeschlagen") == true {
                Text("Abruf fehlgeschlagen · gespeicherter Stand").foregroundStyle(.orange)
            }
            Text(lastSuccess.map { "Netzabruf von Ligaspieldaten: \($0.formatted(date: .abbreviated, time: .standard))" }
                 ?? "Noch kein erfolgreicher Spiel-Datenabruf erfasst · ggf. gespeicherter Stand")
            if let match, let update = MatchBoardLogic.sourceUpdate(match) { Text("Quellenstand: \(update)") }
        }
        .sbFont(14).foregroundStyle(.secondary)
        .fixedSize(horizontal: false, vertical: true)
    }
}

@MainActor
struct SourceHealthView: View {
    @ObservedObject private var board = MatchBoard.shared
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                Text("Abrufzeit ist nicht Änderungszeit der Quelle. Ein Cache-Zugriff zählt hier nicht als erfolgreicher Netzabruf.")
                    .sbFont(16)
                SourceFreshnessView(match: nil)
                if board.health.isEmpty { Text("Noch keine Abrufdiagnose in dieser Sitzung.") }
                ForEach(board.health) { item in
                    VStack(alignment: .leading, spacing: 3) {
                        Text(item.path).font(.system(.caption, design: .monospaced)).textSelection(.enabled)
                        Text("Letzter Netzabrufversuch: \(formatted(item.lastAttempt))")
                        Text("Letzter erfolgreicher Netzabruf: \(formatted(item.lastSuccess))")
                        if item.stale { Text("Dieser Abruf nutzt ggf. gespeicherte Daten / ist fehlgeschlagen.").foregroundStyle(.orange) }
                    }.sbFont(16)
                    Divider()
                }
            }.padding()
        }.task { board.healthRefresh() }
    }
    private func formatted(_ date: Date?) -> String { date?.formatted(date: .abbreviated, time: .standard) ?? "nicht erfasst" }
}

@MainActor
struct ClubBoardView: View {
    var open: ((Match) -> Void)? = nil
    private func show(_ match: Match) { if let open { open(match) } else { MatchBoard.shared.open(match) } }
    @ObservedObject private var board = MatchBoard.shared
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text("Deine gefolgten Vereine · Daten der aktivierten Ligen").sbFont(17)
                if board.clubsLoading { ProgressView("Vereinsdaten laden …") }
                if !board.clubsLoading && board.clubs.isEmpty { Text("Noch keine Vereine gefolgt. Wähle sie in den StatBar-Einstellungen aus.").foregroundStyle(.secondary) }
                ForEach(board.clubs) { club in
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            LogoView(team: club.team, size: 30)
                            Text(club.team.name).sbFont(17)
                            Spacer()
                            Button("Spielplan exportieren …") { MatchCalendarExport.save(matches: club.fixtures, filename: "StatBar-" + club.team.name) }
                                .disabled(club.fixtures.isEmpty)
                        }
                        if OpenLigaIdentity.same(club.team.name, "Hamburger SV") { HSVQuickAnalysisButton() }
                        if let row = club.row {
                            Text("Platz \(row.rank) · \(row.points) Punkte · \(row.played) Spiele · Tordifferenz \(row.goalDiff)")
                                .sbFont(16).foregroundStyle(.secondary)
                        }
                        if club.leagueID == nil { Text("Keine passenden Daten in den aktivierten Ligen gefunden.").sbFont(16).foregroundStyle(.secondary) }
                        HStack {
                            Text("Form:").sbFont(16)
                            ForEach(Array(club.results.prefix(5)), id: \.matchID) { match in
                                Button { show(match) } label: {
                                    Text(letter(club.outcome(match)))
                                        .sbFont(14, weight: .bold)
                                        .foregroundStyle(.white)
                                        .frame(width: 22, height: 22)
                                        .background(
                                            club.outcome(match) == .win ? Color.green :
                                            club.outcome(match) == .loss ? Color.red :
                                            Color.gray,
                                            in: RoundedRectangle(cornerRadius: 5)
                                        )
                                        .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)
                                    .help("\(match.homeTeam) \(MatchBoardLogic.label(match)) \(match.awayTeam) · \(match.kickoff?.formatted(date: .abbreviated, time: .omitted) ?? "")")
                            }
                        }
                        if let last = club.results.first {
                            Text("JÜNGSTES ERGEBNIS").sbFont(14).foregroundStyle(.secondary)
                            BoardMatchRow(match: last, open: open)
                        }
                        if !club.fixtures.isEmpty {
                            Text("NÄCHSTE TERMINE · GEPLANT").sbFont(14).foregroundStyle(.secondary)
                            ForEach(Array(club.fixtures.prefix(6)), id: \.matchID) { BoardMatchRow(match: $0, open: open) }
                        }
                    }.statCard(padding: 18)
                }
                Text("Form nur aus verfügbaren abgeschlossenen Ligaspielen dieser Saison; keine erfundenen Ergebnisse. Kalenderexport umfasst die verfügbaren zukünftigen Saisontermine, nicht nur die sechs angezeigten.")
                    .sbFont(16).foregroundStyle(.secondary)
            }.padding()
        }.task(id: board.followedSignature) { await board.loadClubs() }
    }
    private func letter(_ outcome: FormResult.Outcome) -> String {
        switch outcome { case .win: return "S"; case .draw: return "U"; case .loss: return "N"; case .unknown: return "–" }
    }
}

@MainActor
struct NotchPreferencesView: View {
    @ObservedObject private var board = MatchBoard.shared
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Anzeige und angeheftete Spiele").sbFont(17)
            SBNotchPinQuickPicker()
            Toggle("Notch-Anzeige dauerhaft aktivieren", isOn: $board.config.notchEnabled)
            Toggle("Vereinskürzel zusätzlich zu Wappen und Ergebnis", isOn: $board.config.showTeamCodes)
            HStack {
                Text("Breite je Seite: \(Int(board.config.notchWidth)) pt").frame(width: 185, alignment: .leading)
                Slider(value: $board.config.notchWidth, in: 80...180, step: 2)
            }
            HStack {
                Text("Inhaltsabstand: \(Int(board.config.notchGap)) pt").frame(width: 185, alignment: .leading)
                Slider(value: $board.config.notchGap, in: 0...24, step: 1)
            }
            Button("Markierte Vorschau für 10 Sekunden") { NotchScoreController.shared.showPreview() }
            Text("Vorschau zeigt keine echten Spielstände. Auf Macs ohne erkannte Kamera-Notch bleibt sie unsichtbar. Der schwarze Hintergrund verbindet beide Seiten innerhalb des oberen Notch-/Menüleistenbands. Der Inhaltsabstand verschiebt nur Wappen, Text und Zahlen; diese bleiben außerhalb des Kamerabereichs. Kein reservierter Menüleistenplatz.")
                .sbFont(16).foregroundStyle(.secondary)
            Divider()
            Picker("Wechselintervall", selection: $board.config.rotationSeconds) {
                ForEach([5.0, 10, 15, 30, 60], id: \.self) { Text("\(Int($0)) Sekunden").tag($0) }
            }.disabled(!board.config.rotate)
            Toggle("Zusätzlicher Menüleisten-Vorrang bei Standänderung (10 Sekunden)", isOn: $board.config.prioritizeChanges)
            Text("Die Notch-Auswahl erfolgt zentral über HSV-Automatik, Pins abwechseln oder ein festes Spiel. Ereignisse haben vorübergehend Vorrang; danach gilt wieder deine Auswahl. Das Wechselintervall ist kein Datenabrufintervall.")
                .sbFont(16).foregroundStyle(.secondary)
            Divider()
            Toggle("Beendete Pins automatisch entfernen", isOn: $board.config.cleanupFinished)
            Picker("Nach erstmals beobachtetem Endstand", selection: $board.config.retentionMinutes) {
                ForEach([5.0, 10, 30, 60], id: \.self) { Text("\(Int($0)) Minuten").tag($0) }
            }.disabled(!board.config.cleanupFinished)
            Text("Standardmäßig bleiben Pins erhalten. Die Frist zählt ab lokaler Beobachtung, nicht ab einem unbekannten tatsächlichen Abpfiff.")
                .sbFont(16).foregroundStyle(.secondary)
        }
    }
}
