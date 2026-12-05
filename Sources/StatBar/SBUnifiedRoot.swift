import SwiftUI

@MainActor
struct SBUnifiedRoot: View {
    @ObservedObject var controller: PopupController
    var compact: Bool
    @ObservedObject private var nav = SBUnifiedNavigation.shared
    @ObservedObject private var filters = SBCompetitionFilters.shared
    @ObservedObject private var center = HSVFanCenter.shared
    @ObservedObject private var board = MatchBoard.shared
    @ObservedObject private var network = NetworkMonitor.shared
    @ObservedObject private var store = SBUnifiedGamesStore.shared
    @ObservedObject private var events = SBNotchEventFocus.shared
    @AppStorage(SBUnifiedWindowPinPolicy.key) private var pinned = false
    private var key: String { nav.signature + "|" + String(center.spoiler) }
    private var scrollContext: String { SBScrollViewportGeometry.context(compact: compact, notch: controller.isNotchPresentation) }
    var body: some View {
        HStack(spacing: 0) {
            if !compact { sidebar; Divider() }
            VStack(alignment: .leading, spacing: 10) {
                chrome.fixedSize(horizontal: false, vertical: true).layoutPriority(1).zIndex(1)
                    .background(PopupHeightReporter(extra: PopupVerticalSizing.gripHeight))
                    .background(SBWindowContrastBackdrop())
                content.frame(minWidth: 0, maxWidth: .infinity, minHeight: 0, maxHeight: .infinity, alignment: .topLeading).clipped()
            }.padding(compact ? 14 : 18)
        }
        .background { SBHSVWatermarkBackdrop() }
        .background {
            HStack {
                Button("Mein HSV") { navigate(.home) }.keyboardShortcut("1", modifiers: .command)
                Button("Spiele") { navigate(.games) }.keyboardShortcut("2", modifiers: .command)
                Button("Tabellen") { navigate(.tables) }.keyboardShortcut("3", modifiers: .command)
            }.hidden().accessibilityHidden(true)
        }
        .onChange(of: pinned) { value in if !compact { SBUnifiedWindow.shared.setPinned(value) } }
        .onChange(of: key) { _ in controller.unifiedViewChanged() }
        .onChange(of: board.pins.count) { _ in controller.unifiedViewChanged() }
        .onChange(of: filters.pinLeagueID) { id in
            if nav.round != nil && id != nav.roundLeague?.rawValue { nav.clearRound() }
        }
        .sheet(item: Binding(get: { compact ? nil : nav.sheet }, set: { nav.sheet = $0 })) { item in
            VStack(alignment: .leading, spacing: 14) {
                HStack { Text(sheetTitle(item)).sbFont(22, weight: .semibold); Spacer(); Button("Fertig") { nav.sheet = nil } }
                sheetContent(item)
            }.padding(20).frame(minWidth: 620, idealWidth: 720, minHeight: 420, idealHeight: 640)
        }
        .task(id: compact) {
            guard !compact else { return }
            while !Task.isCancelled {
                if SBUnifiedWindow.shared.isVisible && !center.spoiler && !controller.isShown {
                    if nav.section == .tables && UserPreferencesManager.shared.enabledLeagues.contains(nav.tableLeagueID) {
                        await LiveLeagueTables.shared.refresh(leagueID: nav.tableLeagueID)
                    }
                    controller.refreshUnifiedDetail()
                }
                do { try await Task.sleep(for: .seconds(60)) } catch { break }
            }
        }
    }
    private var sidebar: some View {
        VStack(alignment: .leading, spacing: 10) {
            AppLogoView(size: 34).padding(.bottom, 8)
            ForEach(SBUnifiedSection.allCases) { section in
                Button { navigate(section) } label: {
                    Label(section.title, systemImage: section.symbol).sbFont(16, weight: nav.section == section ? .semibold : .regular)
                        .frame(maxWidth: .infinity, alignment: .leading).padding(10)
                        .background(nav.section == section ? Theme.accent.opacity(0.13) : Color.clear, in: RoundedRectangle(cornerRadius: 9))
                }.buttonStyle(.plain).accessibilityAddTraits(nav.section == section ? .isSelected : [])
            }
            Spacer()
            Button("Einstellungen …") { controller.openSettings() }.buttonStyle(.plain)
        }.padding(12).frame(width: 155).background(SBWindowSidebarBackdrop())
    }
    private var chrome: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(controller.teamPage?.teamName ?? (controller.detailMatch == nil ? nav.section.title : "Spieldetails")).sbFont(22, weight: .bold)
                Spacer(minLength: 4)
                if compact {
                    Button { SBUnifiedWindow.shared.show() } label: { Image(systemName: "arrow.up.left.and.arrow.down.right") }
                        .buttonStyle(.borderless).help("Diese Ansicht im großen Fenster öffnen")
                }
                Button { refresh() } label: { Image(systemName: "arrow.clockwise") }
                    .buttonStyle(.borderless).disabled(controller.isRefreshing || center.loading).help("Daten aktualisieren")
                Menu {
                    if !compact {
                        Button(pinned ? "Vordergrundmodus ausschalten" : "Fenster im Vordergrund halten") {
                            let next = !pinned
                            pinned = next
                            SBUnifiedWindow.shared.setPinned(next)
                        }.disabled(false)
                    }
                    Button("HSV-Wasserzeichen …") { SBHSVWatermarkWindow.shared.show() }
                    Button("Notch-Einstellungen …") { SBUnifiedWindow.shared.present(.notch) }
                    Button("Dateninfo …") { SBUnifiedWindow.shared.present(.data) }
                    Button("Wettbewerbe verwalten …") { SBUnifiedWindow.shared.present(.competitions) }
                    Divider()
                    SBMainMenu()
                } label: { Image(systemName: "ellipsis.circle") }.menuStyle(.borderlessButton).fixedSize().help("Weitere Aktionen")
            }
            if compact {
                Picker("Bereich", selection: Binding(get: { nav.section }, set: { navigate($0) })) {
                    ForEach(SBUnifiedSection.allCases) { Text($0.title).tag($0) }
                }.pickerStyle(.segmented)
            }
            SBNotchPinQuickPicker()
            if !network.isOnline { Label("Offline · gespeicherte Daten", systemImage: "wifi.slash").sbFont(14).foregroundStyle(.orange) }
            if let message = board.message {
                HStack { Text(message).sbFont(14).foregroundStyle(.orange); Spacer(); Button("Schließen") { board.message = nil } }
            }
            Divider()
        }
    }
    @ViewBuilder private var content: some View {
        if center.spoiler {
            RememberedScroll(key: "unified|" + scrollContext + "|spoiler") {
                VStack(alignment: .leading, spacing: 12) {
                    HSVFanHomeView(open: openFixture)
                    Text("Spiele, Tabellen und Berichte bleiben im Spoilerschutz verborgen.").sbFont(14).foregroundStyle(.secondary)
                }.padding(.vertical, 4)
            }
        } else if let team = controller.teamPage {
            TeamPageScene(controller: controller, context: team)
        } else if let detail = controller.detailMatch {
            MatchDetailScene(controller: controller, match: detail, inUnifiedWindow: !compact)
        } else {
            switch nav.section {
            case .home:
                RememberedScroll(key: "unified|" + scrollContext + "|home|" + center.settings.effectiveLeague.rawValue) {
                    HSVFanHomeView(open: openFixture).padding(.vertical, 4)
                }
            case .games: SBUnifiedGamesPane(open: controller.openDetail, scrollContext: scrollContext)
            case .tables:
                VStack(alignment: .leading, spacing: 10) {
                    Picker("Liga", selection: $nav.tableLeagueID) {
                        ForEach(LeagueCatalog.all.filter { !SBPokalLogic.isCup($0.id) }) { Text($0.displayName).tag($0.id) }
                    }.pickerStyle(.menu)
                    if !UserPreferencesManager.shared.enabledLeagues.contains(nav.tableLeagueID) {
                        paused(nav.tableLeagueID)
                    }
                    MatchdayTablePane(leagueID: nav.tableLeagueID, scrollKey: "unified|" + scrollContext + "|table|" + nav.tableLeagueID,
                        inWindow: !compact, allowRefresh: UserPreferencesManager.shared.enabledLeagues.contains(nav.tableLeagueID),
                        openWindow: { SBUnifiedWindow.shared.show() })
                        .id(nav.tableLeagueID).background(SBWindowContrastBackdrop())
                }
            }
        }
    }
    private func navigate(_ section: SBUnifiedSection) { controller.closeDetail(); nav.section = section }
    private func openFixture(_ fixture: HSVFixture, _ league: HSVSimLeague) {
        if let match = center.match(fixture, league: league) { controller.openDetail(match) }
    }
    private func refresh() {
        SBCommandRouter.perform(.refresh)
        if nav.section == .games {
            let ids = filters.pinLeagueID.map { [$0] } ?? UserPreferencesManager.shared.activeLeagues.map(\.id)
            if nav.mode == .all, let id = filters.pinLeagueID, let cup = SBPokalCompetition(rawValue: id) {
                Task { await SBPokalStore.shared.refresh(cup) }
            } else { Task { await store.load(ids) } }
        }
        if nav.section == .tables && UserPreferencesManager.shared.enabledLeagues.contains(nav.tableLeagueID) {
            Task { await LiveLeagueTables.shared.refresh(leagueID: nav.tableLeagueID) }
        }
    }
    private func paused(_ id: String) -> some View {
        HStack { Text("Abruf pausiert · ggf. gespeicherter Stand").sbFont(14).foregroundStyle(.orange); Spacer()
            Button("Aktivieren") { filters.setEnabled(id, on: true) }
        }
    }
    private func sheetTitle(_ sheet: SBUnifiedSheet) -> String {
        switch sheet { case .notch: return "Notch"; case .data: return "Dateninfo"; case .competitions: return "Wettbewerbe verwalten"; case .clubs: return "Vereinsübersichten & Form" }
    }
    @ViewBuilder private func sheetContent(_ sheet: SBUnifiedSheet) -> some View {
        if center.spoiler && sheet == .clubs { Text("Vereinsform bleibt im Spoilerschutz verborgen.") }
        else {
            switch sheet {
            case .notch: ScrollView { NotchPreferencesView() }
            case .data: SourceHealthView()
            case .clubs: ClubBoardView(open: { nav.sheet = nil; controller.openDetail($0) })
            case .competitions:
                VStack(alignment: .leading, spacing: 14) {
                    Text("Ändert Datenabrufe, nicht den Listenfilter. Pins bleiben erhalten.").foregroundStyle(.secondary)
                    ForEach(LeagueCatalog.all) { league in
                        Toggle(league.displayName, isOn: Binding(get: { UserPreferencesManager.shared.enabledLeagues.contains(league.id) }, set: { filters.setEnabled(league.id, on: $0) }))
                            .disabled(UserPreferencesManager.shared.enabledLeagues.count == 1 && UserPreferencesManager.shared.enabledLeagues.contains(league.id))
                    }
                    Spacer()
                }
            }
        }
    }
}

@MainActor
struct SBUnifiedGamesPane: View {
    let open: (Match) -> Void
    var scrollContext = "standalone"
    init(open: @escaping (Match) -> Void, scrollContext: String = "standalone") {
        self.open = open; self.scrollContext = scrollContext
    }
    @ObservedObject private var nav = SBUnifiedNavigation.shared
    @ObservedObject private var filters = SBCompetitionFilters.shared
    @ObservedObject private var board = MatchBoard.shared
    @ObservedObject private var store = SBUnifiedGamesStore.shared
    @State private var confirmClear = false
    private var ids: [String] {
        if let id = filters.pinLeagueID { return [id] }
        return nav.period == .today ? LeagueCatalog.all.map(\.id) : UserPreferencesManager.shared.activeLeagues.map(\.id)
    }
    private var request: String {
        let parts: [String] = [nav.mode.rawValue, ids.joined(separator: "|"),
            nav.round.map(String.init) ?? "all",
            UserPreferencesManager.shared.enabledLeagues.sorted().joined(separator: "|"),
            String(OpenLigaDBProvider.season())]
        return parts.joined(separator: "|")
    }
    private var unfilteredGames: [Match] {
        var games = nav.mode == .pinned ? board.pins.map(\.match) : store.games(ids)
        if nav.mode == .clubs {
            let teams = UserPreferencesManager.shared.followedTeams.map(\.name)
            games = games.filter { game in teams.contains { OpenLigaIdentity.same($0,game.homeTeam) || OpenLigaIdentity.same($0,game.awayTeam) } }
        }
        return games
    }
    private var games: [Match] {
        SBUnifiedLogic.filtered(unfilteredGames, leagueID: filters.pinLeagueID, period: nav.period, query: nav.search, day: nav.selectedGameDay)
    }
    private var undatedGames: [Match] {
        let scoped = SBUnifiedLogic.filtered(unfilteredGames, leagueID: filters.pinLeagueID, period: .all, query: nav.search)
        return scoped.filter { $0.kickoff == nil }
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            controls.fixedSize(horizontal: false, vertical: true).layoutPriority(1).zIndex(1).background(PopupHeightReporter(extra: 8)).background(SBWindowContrastBackdrop())
            if let round = nav.round, let league = nav.roundLeague, nav.mode == .all {
                HStack { Text("Spieltag \(round) · andere Partien").sbFont(14); Spacer(); Button("Rundenfilter aufheben") { nav.clearRound() } }
                SBMatchdayGamesView(league: league, round: round, open: open)
            } else if nav.mode == .all, let id = filters.pinLeagueID, let cup = SBPokalCompetition(rawValue: id) {
                if UserPreferencesManager.shared.enabledLeagues.contains(id) {
                    SBPokalView(cup, embedded: true, query: nav.search, period: nav.period, day: nav.selectedGameDay, open: open).id(cup.rawValue)
                } else { empty("Pokal-Abruf pausiert", "Wettbewerb über „Wettbewerbe verwalten“ aktivieren. Angeheftete Partien bleiben unter Angeheftet verfügbar.") }
            } else {
                RememberedScroll(key: "unified|" + scrollContext + "|games|" + nav.signature) {
                    VStack(alignment: .leading, spacing: 10) {
                        if games.isEmpty {
                            empty(store.loading.isEmpty ? "Keine passenden Partien" : "Spiele werden geladen …", nav.mode == .pinned && board.pins.isEmpty ? "Unter Alle Spiele eine Begegnung anheften. Das ändert die Notch nicht." : "Wettbewerb, Zeitraum oder Suche anpassen. Fehlende Partien sind kein Beleg für ein Ausscheiden.")
                        }
                        ForEach(games.map { SBGameDayEntry(match: $0) }) { entry in BoardMatchRow(match: entry.match, compact: false, open: open) }
                        if nav.period == .today && !undatedGames.isEmpty {
                            DisclosureGroup("Termin offen · \(undatedGames.count) Partien keinem Tag zugeordnet") {
                                ForEach(undatedGames.map { SBGameDayEntry(match: $0) }) { entry in
                                    BoardMatchRow(match: entry.match, compact: false, open: open)
                                }
                            }.sbFont(14)
                        }
                        Text(nav.period == .today ? "Anstoß aufsteigend · Partien ohne Termin sind keinem Tag zugeordnet" : "Anstoß aufsteigend · Termine offen zuletzt").sbFont(14).foregroundStyle(.secondary)
                        DisclosureGroup("Dateninfo") { SourceFreshnessView(match: filters.pinLeagueID.flatMap { id in games.first { $0.league == id } }) }
                        Link("Quelle: OpenLigaDB · ODbL 1.0", destination: URL(string: "https://www.openligadb.de/lizenz")!).sbFont(14)
                    }.padding(.vertical, 4)
                }
            }
        }
        .task(id: request) {
            if nav.mode != .pinned && nav.round == nil && !(nav.mode == .all && ids.count == 1 && SBPokalLogic.isCup(ids[0])) { await store.load(ids) }
        }
        .task {
            nav.updateDayBoundary()
            while !Task.isCancelled {
                do { try await Task.sleep(for: .seconds(30)) } catch { break }
                nav.updateDayBoundary()
            }
        }
        .confirmationDialog("Alle Pins entfernen – auch ausgeblendete?", isPresented: $confirmClear) {
            Button("Alle Pins entfernen", role: .destructive) { board.removeAll() }
            Button("Abbrechen", role: .cancel) {}
        } message: { Text("Eine fest gewählte Notch-Partie bleibt unabhängig von der Merkliste ausgewählt.") }
    }
    private var controls: some View {
        VStack(alignment: .leading, spacing: 9) {
            Picker("Spieleansicht", selection: Binding(get: { nav.mode }, set: { nav.mode = $0; nav.clearRound() })) {
                ForEach(SBUnifiedGamesMode.allCases) { Text($0.title).tag($0) }
            }.pickerStyle(.segmented)
            Button { nav.todayAcrossCompetitions() } label: {
                Label("Heute · alle Wettbewerbe", systemImage: "calendar")
            }.buttonStyle(.bordered).help("Alle Spielzustände; hebt Wettbewerb, Vereinssuche und Rundenfilter auf. Pins und Notch-Auswahl bleiben erhalten.")
            if nav.period == .today && nav.round == nil { dayControls }
            ViewThatFits(in: .horizontal) {
                HStack { competition; period; Spacer(minLength: 0); more }
                VStack(alignment: .leading, spacing: 7) { competition; HStack { period; Spacer(); more } }
            }
            if nav.round == nil {
                HStack {
                    Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                    TextField("Vereine oder Wettbewerbe suchen", text: $nav.search).textFieldStyle(.roundedBorder)
                    if !nav.search.isEmpty { Button("Löschen") { nav.search = "" }.buttonStyle(.plain) }
                }.sbFont(14)
            }
            if nav.mode == .pinned { Text("\(games.count) von \(board.pins.count) Pins · Anstoß aufsteigend").sbFont(14).foregroundStyle(.secondary) }
            if let id = filters.pinLeagueID, !UserPreferencesManager.shared.enabledLeagues.contains(id) {
                Text("Abruf pausiert · gespeicherte Pins bleiben sichtbar").sbFont(14).foregroundStyle(.orange)
            }
            if board.health.contains(where: { health in health.stale && ids.contains { id in OpenLigaDBProvider.leagues[id].map { health.path.contains("/" + $0 + "/") } ?? false } }) {
                HStack {
                    Text("Ein Datenabruf ist fehlgeschlagen oder nutzt gespeicherte Daten.").sbFont(14).foregroundStyle(.orange)
                    Button("Dateninfo") { SBUnifiedWindow.shared.present(.data) }.buttonStyle(.plain)
                }
            }
        }
    }
    private var dayControls: some View {
        VStack(alignment: .leading, spacing: 7) {
            ViewThatFits(in: .horizontal) {
                HStack { relativeDays; datePicker }
                VStack(alignment: .leading, spacing: 7) { relativeDays; datePicker }
            }
            Text((nav.gameDay == nil ? "Heute · " : "Ausgewählter Tag · ") + nav.selectedGameDay.formatted(date: .complete, time: .omitted))
                .sbFont(14, weight: .semibold)
            Text("Kalendertag in \(TimeZone.current.identifier) · Datenbestand: Saison \(OpenLigaDBProvider.season())/\(OpenLigaDBProvider.season() + 1)")
                .sbFont(14).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            if OpenLigaDBProvider.season(at: nav.selectedGameDay) != OpenLigaDBProvider.season() {
                Text("Dieser Tag liegt außerhalb der aktuell geladenen Saison. Keine vollständige Tagesliste verfügbar.")
                    .sbFont(14).foregroundStyle(.orange)
            }
            if filters.pinLeagueID == nil {
                let paused = LeagueCatalog.all.filter { !UserPreferencesManager.shared.enabledLeagues.contains($0.id) }
                if !paused.isEmpty {
                    Text("Abruf pausiert: " + paused.map(\.displayName).joined(separator: ", ") + ". Hier nur gegebenenfalls gespeicherte Partien.")
                        .sbFont(14).foregroundStyle(.orange).fixedSize(horizontal: false, vertical: true)
                    Button("Alle Wettbewerbe für Datenabrufe aktivieren") {
                        for league in paused { filters.setEnabled(league.id, on: true) }
                    }.buttonStyle(.bordered)
                }
                if nav.mode != .pinned {
                    let missing = ids.filter { store.seasons[$0] == nil }
                    if !missing.isEmpty {
                        Text("Saisonbestand noch nicht geladen: " + missing.map { LeagueCatalog.byID($0)?.displayName ?? $0 }.joined(separator: ", "))
                            .sbFont(14).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
            if !store.loading.isEmpty { ProgressView("Wettbewerbsdaten laden …").controlSize(.small) }
        }
    }
    private var relativeDays: some View {
        HStack(spacing: 8) {
            Button { nav.selectGameDay(SBGameDayFilter.shifted(nav.selectedGameDay, by: -1)) } label: {
                Image(systemName: "chevron.left")
            }.help("Vorheriger Kalendertag").accessibilityLabel("Vorheriger Tag")
            Button("Gestern") { nav.selectGameDay(SBGameDayFilter.shifted(Date(), by: -1)) }
            Button("Heute") { nav.selectGameDay(nil) }
            Button("Morgen") { nav.selectGameDay(SBGameDayFilter.shifted(Date(), by: 1)) }
            Button { nav.selectGameDay(SBGameDayFilter.shifted(nav.selectedGameDay, by: 1)) } label: {
                Image(systemName: "chevron.right")
            }.help("Nächster Kalendertag").accessibilityLabel("Nächster Tag")
        }.fixedSize()
    }
    private var datePicker: some View {
        DatePicker("Datum", selection: Binding(get: { nav.selectedGameDay }, set: { nav.selectGameDay($0) }), displayedComponents: .date)
            .datePickerStyle(.field).fixedSize()
    }
    private var competition: some View {
        Picker("Wettbewerb", selection: Binding<String?>(get: { filters.pinLeagueID }, set: { filters.pinLeagueID = $0; nav.clearRound() })) {
            Text("Alle Wettbewerbe").tag(String?.none)
            ForEach(LeagueCatalog.all) { league in Text(league.displayName).tag(Optional(league.id)) }
        }.pickerStyle(.menu)
    }
    @ViewBuilder private var period: some View {
        if nav.round == nil {
            Picker("Zeitraum", selection: Binding(get: { nav.period }, set: { nav.period = $0 })) {
                ForEach(SBUnifiedPeriod.allCases) { Text($0.title).tag($0) }
            }.pickerStyle(.menu)
        }
    }
    private var more: some View {
        Menu {
            if nav.round == nil && !(nav.mode == .all && SBPokalLogic.isCup(filters.pinLeagueID ?? "")) {
                Button("Gefilterte Termine exportieren …") { MatchCalendarExport.save(matches: games) }.disabled(games.isEmpty)
            }
            Button("Listenfilter zurücksetzen") {
                filters.pinLeagueID = nil; nav.search = ""; nav.gameDay = nil; nav.period = SBUnifiedLogic.defaultPeriod(nav.mode); nav.clearRound()
            }
            Button("Vereinsübersichten & Form …") { SBUnifiedWindow.shared.present(.clubs) }
            Button("Wettbewerbe verwalten …") { SBUnifiedWindow.shared.present(.competitions) }
            if nav.mode == .pinned {
                Divider(); Button("Alle Pins entfernen …", role: .destructive) { confirmClear = true }.disabled(board.pins.isEmpty)
            }
        } label: { Image(systemName: "ellipsis.circle") }.menuStyle(.borderlessButton).fixedSize().help("Weitere Spieleaktionen")
    }
    private func empty(_ title: String, _ detail: String) -> some View {
        VStack(alignment: .leading, spacing: 8) { Text(title).sbFont(18, weight: .semibold); Text(detail).sbFont(14).foregroundStyle(.secondary) }
            .padding(.vertical, 16).frame(maxWidth: .infinity, alignment: .leading)
    }
}
