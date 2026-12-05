import SwiftUI
import AppKit
import Combine

@MainActor
final class MatchBoardWindow {
    static let shared = MatchBoardWindow()
    private var window: NSWindow?
    var isVisible: Bool { window?.isVisible ?? false }
    func show(tab: Int = 0) {
        AppDelegate.dismissTransientInterface()
        MatchBoard.shared.tab = tab
        if window == nil {
            let host = NSHostingController(rootView: MatchBoardView().matchdayScreen().hsvFanSpoilerShield())
            let window = NSWindow(contentViewController: host)
            window.title = "StatBar – Konferenz und Vereine"
            window.styleMask = [.titled, .closable, .miniaturizable, .resizable]
            window.isReleasedWhenClosed = false
            window.setContentSize(NSSize(width: 960, height: 760))
            window.minSize = NSSize(width: 720, height: 540)
            window.center()
            self.window = window
        }
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
    }
}

@MainActor
struct MatchBoardView: View {
    @ObservedObject private var board = MatchBoard.shared
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                AppLogoView(size: 36)
                VStack(alignment: .leading, spacing: 3) {
                    Text("Dein Spieltag").sbFont(25, weight: .bold)
                    Text("Konferenz und meine Vereine").sbFont(16).foregroundStyle(.secondary)
                }
                Spacer()
                Button { board.refresh() } label: { Label("Aktualisieren", systemImage: "arrow.clockwise") }.buttonStyle(SBButtonStyle())
            }
            SBCompetitionQuickSelection()
            if let message = board.message {
                HStack { Text(message).foregroundStyle(.orange); Spacer(); Button("Schließen") { board.message = nil } }
            }
            TabView(selection: $board.tab) {
                ScrollView {
                    VStack(alignment: .leading, spacing: 14) {
                        PinnedGamesSection(compact: false)
                        SourceFreshnessView(match: nil)
                        Text("Spielstände sind Quellenmeldungen, keine bestätigte Live-Spieluhr. Bei deaktivierter Liga bleiben Pins gespeichert, pausieren aber in der Rotation.")
                            .sbFont(16).foregroundStyle(.secondary)
                    }.padding()
                }.tabItem { Label("Konferenz", systemImage: "pin") }.tag(0)
                ClubBoardView().tabItem { Label("Meine Vereine", systemImage: "person.2") }.tag(1)
                ScrollView { NotchPreferencesView().padding() }.tabItem { Label("Notch", systemImage: "display") }.tag(2)
                SourceHealthView().tabItem { Label("Datenstand", systemImage: "clock") }.tag(3)
                MatchdayTablePane(leagueID: FrauenBundesliga.leagueID, scrollKey: "conference|ger.1.w")
                    .padding(10).tabItem { Label("Frauen-Bundesliga", systemImage: "list.number") }.tag(6)
                MatchdayTablePane(leagueID: "ger.1", scrollKey: "conference|ger.1")
                    .padding(10).tabItem { Label("Bundesliga-Tabelle", systemImage: "list.number") }.tag(4)
                MatchdayTablePane(leagueID: "ger.2", scrollKey: "conference|ger.2")
                    .padding(10).tabItem { Label("2. Bundesliga", systemImage: "list.number") }.tag(5)
            }
        }.padding(18)
        .onReceive(Timer.publish(every: 60, on: .main, in: .common).autoconnect()) { _ in
            guard MatchBoardWindow.shared.isVisible, [4, 5, 6].contains(board.tab) else { return }
            let leagueID = board.tab == 4 ? "ger.1" : (board.tab == 5 ? "ger.2" : FrauenBundesliga.leagueID)
            Task { await LiveLeagueTables.shared.refresh(leagueID: leagueID) }
        }
    }
}

@MainActor
struct PinnedGamesSection: View {
    @ObservedObject private var competitionFilters = SBCompetitionFilters.shared
    @ObservedObject private var board = MatchBoard.shared
    var compact = false
    private var filtered: [PinnedGame] { SBPinChronology.ordered(board.pins, leagueID: competitionFilters.pinLeagueID) }
    private var shown: [PinnedGame] { compact ? Array(filtered.prefix(4)) : filtered }
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("ANGEHEFTET · \(filtered.count)/\(board.pins.count) · \(filtered.filter { $0.match.isFinal }.count) beendet").sbFont(14, weight: .semibold)
                Spacer()
                if !board.activePins.isEmpty {
                    Button { SBNotchPinQuickActions.next() } label: { Image(systemName: "forward.end") }
                        .disabled(board.activePins.count < 2).help("Nächstes Spiel für Menüleiste und Notch")
                }
                if !compact && !board.pins.isEmpty {
                    Button("Kalender …") { MatchCalendarExport.save(matches: filtered.map(\.match)) }.disabled(filtered.isEmpty).help("Exportiert die Pins des gewählten Anzeigefilters")
                    Menu("Pins verwalten") {
                        Button("Alle Pins entfernen – auch ausgeblendete") { board.removeAll() }
                    }.fixedSize()
                }
            }
            Text("Anstoß aufsteigend · Termine offen zuletzt").sbFont(14).foregroundStyle(.secondary)
            SBPinCompetitionFilter(pins: board.pins, compact: compact)
            SBNotchPinQuickPicker()
            if shown.isEmpty {
                Text(board.pins.isEmpty ? "Mit dem Pin-Symbol neben einer Begegnung mehrere Spiele hinzufügen." : "Keine Pins für diesen Wettbewerb. Die anderen Pins bleiben gespeichert – mit Alle wieder einblenden.")
                    .sbFont(16).foregroundStyle(.secondary)
            }
            ForEach(shown) { pin in
                BoardMatchRow(match: pin.match, compact: compact, removable: true)
            }
            if compact && filtered.count > shown.count {
                Text("\(shown.count) von \(filtered.count) gefilterten Pins angezeigt").sbFont(14).foregroundStyle(.secondary)
            }
            if compact && !board.pins.isEmpty {
                Button("Alle Pins / Konferenz öffnen …") { MatchBoardWindow.shared.show() }
                    .sbFont(16)
            }
        }
    }
}

@MainActor
struct BoardMatchRow: View {
    @ObservedObject private var board = MatchBoard.shared
    let match: Match
    var compact = false
    var removable = false
    private var enabled: Bool { UserPreferencesManager.shared.enabledLeagues.contains(match.league) }
    var body: some View {
        HStack(spacing: 10) {
            Button {
                if board.isPinned(match), enabled { board.select(match.matchID) }
                board.open(match)
            } label: {
                VStack(alignment: .leading, spacing: 7) {
                    if compact {

                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 7) {
                        LogoView(teamID: match.homeTeam, sport: match.sport, league: match.league, label: match.homeTeam, size: 16, overrideURL: match.homeLogo)
                        Text(compact ? NotchScoreController.shortCode(match.homeTeam) : match.homeTeam).lineLimit(1)
                        Text(MatchBoardLogic.label(match)).fontWeight(.semibold).monospacedDigit().lineLimit(1)
                        Text(compact ? NotchScoreController.shortCode(match.awayTeam) : match.awayTeam).lineLimit(1)
                        LogoView(teamID: match.awayTeam, sport: match.sport, league: match.league, label: match.awayTeam, size: 16, overrideURL: match.awayLogo)
                    }
                    Text(enabled ? MatchBoardLogic.state(match) : "Liga deaktiviert · Rotation pausiert")
                        .sbFont(14).foregroundStyle(.secondary)
                    if board.isPinned(match) && !board.matches.contains(where: { $0.matchID == match.matchID }) {
                        Text("Gespeicherter Pin · nicht im aktuellen Abruffenster").sbFont(14).foregroundStyle(.secondary)
                    }
                    if !compact { SourceFreshnessView(match: match) }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            
                    } else {
                        MatchdayScoreCard(match: match, selected: board.selectedMatch?.matchID == match.matchID,
                            largeText: UserPreferencesManager.shared.largeText,
                            followedName: MatchFocus.followedSide(match, followedTeams: UserPreferencesManager.shared.followedTeams))
                        if !enabled { Text("Liga deaktiviert · Rotation pausiert").sbFont(16).foregroundStyle(.secondary) }
                        if board.isPinned(match) && !board.matches.contains(where: { $0.matchID == match.matchID }) {
                            Text("Gespeicherter Pin · nicht im aktuellen Abruffenster").sbFont(16).foregroundStyle(.secondary)
                        }
                        SourceFreshnessView(match: match)
                    }
                }.frame(maxWidth: .infinity, alignment: .leading)
            }.buttonStyle(.plain)
            VStack(spacing: 8) {
                if board.isPinned(match) {
                    Button { SBNotchPinQuickActions.choose(match) } label: {
                        HStack(spacing: 4) {
                            Image(systemName: SBNotchPinQuickActions.isChosen(match) ? "checkmark.circle.fill" : "display")
                            if !compact { Text("In Notch") }
                        }
                    }.disabled(!enabled).help("Dieses Spiel fest in der Notch anzeigen; normale Rotation pausieren")
                }
                Button { board.toggle(match) } label: { Image(systemName: board.isPinned(match) ? "pin.fill" : "pin") }
                    .help(board.isPinned(match) ? "Pin entfernen" : "Zusätzlich anheften")
                if !compact {
                    Button { MatchCalendarExport.save(matches: [match]) } label: { Image(systemName: "calendar.badge.plus") }
                        .disabled(match.isFinal || (match.kickoff ?? .distantPast) <= Date())
                }
            }.buttonStyle(.plain)
        }
        .font(compact ? .caption : .callout)
        .padding(9)
        .background(board.selectedMatch?.matchID == match.matchID ? Color.accentColor.opacity(0.12) : Color.secondary.opacity(0.06), in: RoundedRectangle(cornerRadius: 8))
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
                                Button { board.open(match) } label: {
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
                            BoardMatchRow(match: last)
                        }
                        if !club.fixtures.isEmpty {
                            Text("NÄCHSTE TERMINE · GEPLANT").sbFont(14).foregroundStyle(.secondary)
                            ForEach(Array(club.fixtures.prefix(6)), id: \.matchID) { BoardMatchRow(match: $0) }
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
            Text("Notch und Mehrfach-Pins").sbFont(17)
            Toggle("Notch-Anzeige dauerhaft aktivieren", isOn: $board.config.notchEnabled)
            Toggle("Vereinskürzel zusätzlich zu Wappen und Ergebnis", isOn: $board.config.showTeamCodes)
            HStack {
                Text("Breite je Seite: \(Int(board.config.notchWidth)) pt").frame(width: 185, alignment: .leading)
                Slider(value: $board.config.notchWidth, in: 80...180, step: 2)
            }
            HStack {
                Text("Abstand zur Kamera: \(Int(board.config.notchGap)) pt").frame(width: 185, alignment: .leading)
                Slider(value: $board.config.notchGap, in: 0...24, step: 1)
            }
            Button("Markierte Vorschau für 10 Sekunden") { NotchScoreController.shared.showPreview() }
            Text("Vorschau zeigt keine echten Spielstände. Auf Macs ohne erkannte Kamera-Notch bleibt sie unsichtbar. Keine Fläche unter der Kamera; kein reservierter Menüleistenplatz.")
                .sbFont(16).foregroundStyle(.secondary)
            Divider()
            Toggle("Angeheftete Spiele automatisch wechseln", isOn: $board.config.rotate)
            Picker("Wechselintervall", selection: $board.config.rotationSeconds) {
                ForEach([5.0, 10, 15, 30, 60], id: \.self) { Text("\(Int($0)) Sekunden").tag($0) }
            }.disabled(!board.config.rotate)
            Toggle("Bei gemeldeter Spielstandänderung 10 Sekunden Vorrang", isOn: $board.config.prioritizeChanges)
            Text("Manuell wechseln: Pfeil im Popup oder Rechtsklick auf eine Notch-Seite. Menüleiste und Notch zeigen dieselbe ausgewählte Partie. Mehrfach-Pins haben Vorrang vor Smart Focus.")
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
