import SwiftUI
import AppKit

/// The expanded match view: a back bar, the live score header, then a tabbed
/// deep-dive — Timeline (key events + minute commentary), Stats (side-by-side
/// team stats), Lineups (formations + XI/bench), and Info (venue/referee).
/// Reached by clicking the menu bar (jumps straight here for the pinned game)
/// or tapping a game in the list.
///
/// The tab content lives in a fixed-height internal scroller on purpose: the
/// popup panel measures its height once, at open, but the detail is fetched async
/// a beat later — a fixed area keeps the panel correctly sized whether the data
/// has landed or not, and lets a long tab scroll without resizing the panel.
struct MatchDetailScene: View {
    @ObservedObject var controller: PopupController
    @ObservedObject private var liveTables = LiveLeagueTables.shared
    let match: Match
    @State private var selectedTab: DetailTab = .table
    @State private var userSelectedDetailTab = false
    @State private var showFormDetails = false
    @State private var currentForm = false
    @State private var currentFormData: MatchDetail?
    @State private var formLoading = false
    @ObservedObject private var board = MatchBoard.shared

    /// Prefer the controller's live snapshot (refreshed on each poll) so the
    /// score header updates while the scene is open.
    private var live: Match { controller.detailMatch ?? match }
    private var detail: MatchDetail? { currentForm ? (currentFormData?.matchID == live.matchID ? currentFormData : nil) : controller.detailData }

    private let contentHeight: CGFloat = 300

    enum DetailTab: String, CaseIterable {
        case timeline = "Tore"
        case stats = "Statistik"
        case lineups = "Aufstellungen"
        case shots = "Schüsse"
        case table = "Tabelle / Form"
        case odds = "Quoten"
        case info = "Info"
    }

    /// Tabs that actually have content, in fixed order. Empty tabs are hidden so
    /// there is never a dead control.
    private var availableTabs: [DetailTab] {
        guard let d = detail else { return [] }
        var tabs: [DetailTab] = []
        if !d.events.isEmpty || !d.commentary.isEmpty { tabs.append(.timeline) }
        if !d.teamStats.isEmpty { tabs.append(.stats) }
        if d.homeLineup != nil || d.awayLineup != nil { tabs.append(.lineups) }
        if !d.shots.isEmpty { tabs.append(.shots) }
        if !liveTables.rows(leagueID: live.league, fallback: d.standings).isEmpty || !d.form.isEmpty || !d.headToHead.isEmpty { tabs.append(.table) }
        if d.odds != nil { tabs.append(.odds) }
        if !d.info.isEmpty { tabs.append(.info) }
        return tabs
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.md) {
            VStack(alignment: .leading, spacing: Theme.Spacing.md) {
            backBar
            scoreHeader
            HStack {
                Button(board.isPinned(live) ? "Pin entfernen" : "Zusätzlich anheften") { board.toggle(live) }
                Spacer()
                Button("Kalender …") { MatchCalendarExport.save(matches: [live]) }
                    .disabled(live.isFinal || (live.kickoff ?? .distantPast) <= Date())
            }
            .font(.system(size: 14))
            SourceFreshnessView(match: live)
            Picker("Form", selection: $currentForm) {
                Text("Vor dieser Partie").tag(false)
                Text("Aktuelle Vereinsform").tag(true)
            }
            .pickerStyle(.segmented)
            Divider()
            }
            .fixedSize(horizontal: false, vertical: true)
            .background(PopupHeightReporter(extra: 2 * Theme.Spacing.lg + Theme.Spacing.md + PopupVerticalSizing.gripHeight))
            tabbedContent
                .frame(maxHeight: .infinity, alignment: .top)
        }
        .frame(maxHeight: .infinity, alignment: .top)
        .padding(Theme.Spacing.lg)
        .transformPreference(PopupMeasuredHeightKey.self) { [loading = controller.detailLoading || formLoading] height in
            if loading { height = 0 }
        }
        .task(id: live.league) { await liveTables.refresh(leagueID: live.league) }
        .task(id: "\(live.matchID)|\(currentForm)|\(live.detail)") {
            guard currentForm else { return }
            formLoading = true
            let fetched = await OpenLigaDBProvider.shared.fetchMatchDetail(for: live, currentForm: true)
            guard !Task.isCancelled else { return }
            currentFormData = fetched
            formLoading = false
        }
        .onChange(of: controller.detailData) { _ in
            if currentForm {
                Task {
                    let id = live.matchID
                    let fetched = await OpenLigaDBProvider.shared.fetchMatchDetail(for: live, currentForm: true)
                    if live.matchID == id { currentFormData = fetched }
                }
            }
        }
        .onChange(of: availableTabs) { tabs in
            if let raw = MatchDetailTabPolicy.preferred(available: tabs.map(\.rawValue),
                current: selectedTab.rawValue, table: DetailTab.table.rawValue,
                userSelected: userSelectedDetailTab), let tab = DetailTab(rawValue: raw) {
                selectedTab = tab
            }
        }
        .onChange(of: live.matchID) { _ in
            userSelectedDetailTab = false
            let raw = MatchDetailTabPolicy.preferred(available: availableTabs.map(\.rawValue),
                current: DetailTab.table.rawValue, table: DetailTab.table.rawValue, userSelected: false)
            selectedTab = raw.flatMap { DetailTab(rawValue: $0) } ?? .table
        }
    }

    // MARK: - Back bar

    private var backBar: some View {
        Button {
            if controller.isNotchPresentation { controller.dismiss() }
            else { controller.closeDetail() }
        } label: {
            HStack(spacing: 3) {
                Image(systemName: controller.isNotchPresentation ? "chevron.up" : "chevron.left")
                    .font(.system(size: 14).weight(.bold))
                Text(controller.isNotchPresentation ? "Schließen" : "Alle Spiele")
                    .font(.system(size: 15).weight(.semibold))
            }
            .foregroundStyle(Color.accentColor)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(controller.isNotchPresentation ? "Notch-Spielinfos schließen" : "Zur Spielübersicht")
    }

    // MARK: - Score header

    private var scoreHeader: some View {
        VStack(spacing: Theme.Spacing.sm) {
            teamRow(name: live.homeTeam, score: live.homeScore, logo: live.homeLogo, home: true)
            teamRow(name: live.awayTeam, score: live.awayScore, logo: live.awayLogo, home: false)
            HStack(spacing: 4) {
                if live.isLive { LiveDot(size: 5) }
                Text(stateText)
                    .font(.system(size: 12).weight(.semibold))
                    .foregroundStyle(live.isLive ? Theme.live : .secondary)
                if let stage = live.stage {
                    Text("·").font(.system(size: 12)).foregroundStyle(.tertiary)
                    Text(stage)
                        .font(.system(size: 12).weight(.medium))
                        .foregroundStyle(.secondary)
                }
                Spacer()
            }
        }
        .statCard(padding: 12, selected: true)
    }

    private func teamRow(name: String, score: Int, logo: String?, home: Bool) -> some View {
        let tappable = controller.hasTeamPage(live, home: home)
        return Button {
            if tappable { controller.openTeamPage(live, home: home) }
        } label: {
            HStack(spacing: Theme.Spacing.sm) {
                LogoView(teamID: name, sport: live.sport, league: live.league,
                         label: name, size: 20, overrideURL: logo)
                Text(name)
                    .font(.system(size: 17, weight: .semibold))
                    .lineLimit(1)
                if tappable {
                    Image(systemName: "chevron.right")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(.tertiary)
                }
                Spacer(minLength: 8)
                if live.hasReportedScore {
                    Text("\(score)")
                        .font(.system(size: 20, weight: .heavy, design: .rounded))
                        .monospacedDigit()
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!tappable)
        .help(tappable ? "View \(name)’s fixtures & form" : "")
    }

    private var stateText: String {
        if live.isFinal { return "Endstand" }
        if live.hasUnconfirmedStatus {
            return live.hasReportedScore ? "Gemeldeter Stand · Live-Status unbestätigt" : "Spielstand / Status offen"
        }
        if live.isLive { return live.gameClock.isEmpty ? "Live" : live.gameClock }
        return live.scheduledTimeText
    }

    // MARK: - Tabbed content

    @ViewBuilder
    private var tabbedContent: some View {
        if (controller.detailLoading || formLoading) && detail == nil {
            centered {
                ProgressView().controlSize(.small)
                Text("Spieldetail wird geladen …")
                    .font(.system(size: 14))
                    .foregroundStyle(.secondary)
            }
        } else if availableTabs.isEmpty {
            centered {
                Image(systemName: "soccerball")
                    .font(.title2)
                    .foregroundStyle(.tertiary)
                Text(live.isLive ? "Noch keine Spieldetails vorhanden" : "Keine Spieldetails erfasst")
                    .font(.system(size: 14))
                    .foregroundStyle(.secondary)
                Text("Daten: OpenLigaDB – Umfang je nach Community-Pflege")
                    .font(.system(size: 12))
                    .foregroundStyle(.tertiary)
            }
        } else {
            VStack(alignment: .leading, spacing: Theme.Spacing.sm) {
                if availableTabs.count > 1 {
                    tabStrip.fixedSize(horizontal: false, vertical: true)
                        .background(PopupHeightReporter(extra: Theme.Spacing.sm))
                }
                if (availableTabs.contains(selectedTab) ? selectedTab : (availableTabs.first ?? .timeline)) == .table {
                    tableTab
                } else {
                    RememberedScroll(key: controller.popupSceneKey + "|" + selectedTab.rawValue) {
                        tabBody(availableTabs.contains(selectedTab) ? selectedTab : (availableTabs.first ?? .timeline))
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
        }
    }

    /// Horizontally-scrollable pill tab bar. A `.segmented` Picker can't fit the
    /// six/seven detail tabs in the 320pt popup — "Spielverlauf" truncated to "…line"
    /// and the row overflowed. A scrolling chip row never truncates at any tab
    /// count and reads like Stocks / News. The selected chip auto-centers.
    private var tabStrip: some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: Theme.Spacing.xs) {
                    ForEach(availableTabs, id: \.self) { tab in
                        tabChip(tab)
                    }
                }
                .padding(.horizontal, 1)
                .padding(.bottom, 2)
            }
            .onChange(of: selectedTab) { tab in
                withAnimation(.easeInOut(duration: 0.2)) { proxy.scrollTo(tab, anchor: .center) }
            }
        }
    }

    private func tabChip(_ tab: DetailTab) -> some View {
        let selected = tab == selectedTab
        return Button {
            userSelectedDetailTab = true
            withAnimation(.easeInOut(duration: 0.15)) { selectedTab = tab }
        } label: {
            Text(tab.rawValue)
                .font(.system(size: 14).weight(selected ? .semibold : .medium))
                .foregroundStyle(selected ? Color.white : Color.secondary)
                .padding(.horizontal, Theme.Spacing.md)
                .padding(.vertical, Theme.Spacing.xs + 1)
                .background(
                    Capsule().fill(selected ? Color.accentColor : Theme.rowFill)
                )
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .id(tab)
    }

    @ViewBuilder
    private func tabBody(_ tab: DetailTab) -> some View {
        switch tab {
        case .timeline: timelineTab
        case .stats: statsTab
        case .lineups: lineupsTab
        case .shots: shotsTab
        case .table: tableTab
        case .odds: oddsTab
        case .info: infoTab
        }
    }

    // MARK: - Timeline tab

    @ViewBuilder
    private var timelineTab: some View {
        let events = detail?.events ?? []
        let commentary = detail?.commentary ?? []
        VStack(alignment: .leading, spacing: Theme.Spacing.sm) {
            ForEach(events) { eventRow($0) }
            if !commentary.isEmpty {
                if !events.isEmpty {
                    Text("KOMMENTAR")
                        .font(.system(size: 12).weight(.bold))
                        .foregroundStyle(.tertiary)
                        .padding(.top, Theme.Spacing.sm)
                }
                ForEach(commentary) { commentaryRow($0) }
            }
        }
    }

    private func eventRow(_ event: KeyEvent) -> some View {
        let emphasised = event.kind == .goal
        return HStack(alignment: .top, spacing: Theme.Spacing.md) {
            Text(event.clock.isEmpty ? "·" : event.clock)
                .font(.system(size: 12).weight(.bold))
                .monospacedDigit()
                .foregroundStyle(.secondary)
                .frame(width: 40, alignment: .leading)
            Image(systemName: event.kind.symbol)
                .font(.system(size: 14))
                .foregroundStyle(glyphTint(event.kind))
                .frame(width: 16)
            Text(event.text)
                .font(.system(size: 14))
                .foregroundStyle(emphasised ? .primary : .secondary)
                .fontWeight(emphasised ? .semibold : .regular)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 4)
        }
        .padding(.vertical, 4)
    }

    private func commentaryRow(_ item: CommentaryItem) -> some View {
        HStack(alignment: .top, spacing: Theme.Spacing.md) {
            Text(item.clock.isEmpty ? "·" : item.clock)
                .font(.system(size: 12).weight(.bold))
                .monospacedDigit()
                .foregroundStyle(.tertiary)
                .frame(width: 40, alignment: .leading)
            Text(item.text)
                .font(.system(size: 14))
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 4)
        }
        .padding(.vertical, 3)
    }

    private func glyphTint(_ kind: KeyEvent.Kind) -> Color {
        switch kind {
        case .goal: return Color.accentColor
        case .yellowCard: return .yellow
        case .redCard: return .red
        case .substitution: return .green
        case .other: return .secondary
        }
    }

    // MARK: - Stats tab

    @ViewBuilder
    private var statsTab: some View {
        let stats = detail?.teamStats ?? []
        VStack(alignment: .leading, spacing: Theme.Spacing.sm) {
            HStack {
                Text(live.homeTeam).font(.system(size: 12).weight(.bold))
                Spacer()
                Text(live.awayTeam).font(.system(size: 12).weight(.bold))
            }
            .foregroundStyle(.secondary)
            ForEach(stats) { statRow($0) }
        }
    }

    private func statRow(_ stat: TeamStat) -> some View {
        VStack(spacing: 3) {
            HStack {
                Text(stat.home)
                    .font(.system(size: 14).weight(.semibold))
                    .monospacedDigit()
                Spacer()
                Text(stat.label)
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                Spacer()
                Text(stat.away)
                    .font(.system(size: 14).weight(.semibold))
                    .monospacedDigit()
            }
            if let split = stat.split {
                GeometryReader { geo in
                    HStack(spacing: 2) {
                        Capsule().fill(Color.accentColor)
                            .frame(width: max(2, geo.size.width * split.home - 1))
                        Capsule().fill(Color.secondary.opacity(0.4))
                            .frame(width: max(2, geo.size.width * split.away - 1))
                    }
                }
                .frame(height: 4)
            }
        }
        .padding(.vertical, 1)
    }

    // MARK: - Lineups tab

    @ViewBuilder
    private var lineupsTab: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.md) {
            if let home = detail?.homeLineup {
                lineupSection(team: live.homeTeam, lineup: home)
            }
            if let away = detail?.awayLineup {
                lineupSection(team: live.awayTeam, lineup: away)
            }
        }
    }

    private func lineupSection(team: String, lineup: Lineup) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 6) {
                Text(team).font(.system(size: 14).weight(.bold))
                if !lineup.formation.isEmpty {
                    Text(lineup.formation)
                        .font(.system(size: 12).weight(.semibold))
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 1)
                        .background(Color.secondary.opacity(0.15), in: Capsule())
                }
            }
            ForEach(lineup.starters) { playerRow($0) }
            if !lineup.subs.isEmpty {
                Text("ERSATZBANK")
                    .font(.system(size: 12).weight(.bold))
                    .foregroundStyle(.tertiary)
                    .padding(.top, 2)
                ForEach(lineup.subs) { playerRow($0) }
            }
        }
    }

    private func playerRow(_ p: LineupPlayer) -> some View {
        HStack(spacing: Theme.Spacing.sm) {
            Text(p.jersey.isEmpty ? "–" : p.jersey)
                .font(.system(size: 12).weight(.bold))
                .monospacedDigit()
                .foregroundStyle(.secondary)
                .frame(width: 18, alignment: .trailing)
            Text(p.name)
                .font(.system(size: 14))
                .lineLimit(1)
            if p.subbedOut {
                Image(systemName: "arrow.down.circle.fill")
                    .font(.system(size: 12))
                    .foregroundStyle(.red)
            }
            if p.subbedIn {
                Image(systemName: "arrow.up.circle.fill")
                    .font(.system(size: 12))
                    .foregroundStyle(.green)
            }
            Spacer(minLength: 4)
            if !p.position.isEmpty {
                Text(p.position)
                    .font(.system(size: 12))
                    .foregroundStyle(.tertiary)
            }
        }
        .padding(.vertical, 1)
    }

    // MARK: - Shots tab (team shot funnel + top shooters)

    @ViewBuilder
    private var shotsTab: some View {
        let teamShots = detail?.shots.teamShots ?? []
        let shooters = detail?.shots.shooters ?? []
        VStack(alignment: .leading, spacing: Theme.Spacing.md) {
            if !teamShots.isEmpty {
                HStack {
                    Text(live.homeTeam).font(.system(size: 12).weight(.bold))
                    Spacer()
                    Text(live.awayTeam).font(.system(size: 12).weight(.bold))
                }
                .foregroundStyle(.secondary)
                ForEach(teamShots) { statRow($0) }
            }
            if !shooters.isEmpty {
                sectionHeader("SCHÜSSE")
                shootersHeaderRow
                ForEach(shooters) { shooterRow($0) }
            }
        }
    }

    /// Column headings for the shooters list.
    private var shootersHeaderRow: some View {
        HStack(spacing: 0) {
            Text("Spieler").frame(maxWidth: .infinity, alignment: .leading)
            Text("Sh").frame(width: 28, alignment: .trailing)
            Text("SOG").frame(width: 36, alignment: .trailing)
            Text("G").frame(width: 24, alignment: .trailing)
        }
        .font(.system(size: 12, weight: .bold))
        .foregroundStyle(.tertiary)
    }

    private func shooterRow(_ s: Shooter) -> some View {
        HStack(spacing: 0) {
            HStack(spacing: 4) {
                Text(s.name).font(.system(size: 14)).lineLimit(1)
                if !s.team.isEmpty {
                    Text(s.team)
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(.tertiary)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Text("\(s.shots)").frame(width: 28, alignment: .trailing)
            Text("\(s.onTarget)").frame(width: 36, alignment: .trailing)
            Text("\(s.goals)")
                .fontWeight(s.goals > 0 ? .bold : .regular)
                .foregroundStyle(s.goals > 0 ? Color.accentColor : .primary)
                .frame(width: 24, alignment: .trailing)
        }
        .font(.system(size: 13))
        .monospacedDigit()
        .padding(.vertical, 1)
    }

    // MARK: - Table tab (form + head-to-head + standings)

    @ViewBuilder
    private var tableTab: some View {
        let form = detail?.form ?? []
        let h2h = detail?.headToHead ?? []
        VStack(alignment: .leading, spacing: Theme.Spacing.md) {
            DisclosureGroup("Form und direkte Duelle", isExpanded: $showFormDetails) {
                RememberedScroll(key: controller.popupSceneKey + "|form", reportHeight: false) {
                    VStack(alignment: .leading, spacing: 8) {
                        Text(currentForm ? "Abgeschlossene Ligaspiele bis heute, jüngstes zuerst." : "Verfügbare abgeschlossene Ligaspiele vor dieser Partie, jüngstes zuerst.")
                            .font(.system(size: 11)).foregroundStyle(.secondary)
                        ForEach(form) { formRow($0) }
                        ForEach(h2h) { h2hRow($0) }
                    }.frame(maxWidth: .infinity, alignment: .leading).fixedSize(horizontal: false, vertical: true)
                }.frame(height: 150)
            }
            .font(.system(size: 12))
            .fixedSize(horizontal: false, vertical: true)
            .background(PopupHeightReporter(extra: Theme.Spacing.md))
            MatchdayTablePane(leagueID: live.league, fallback: detail?.standings ?? [],
                highlighted: [live.homeTeam, live.awayTeam], scrollKey: controller.popupSceneKey + "|table",
                openWindow: { controller.dismiss(); TablesWindow.shared.show(leagueID: live.league) })
        }
    }

    private func sectionHeader(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 12).weight(.bold))
            .foregroundStyle(.tertiary)
            .padding(.top, 2)
    }

    /// A team's last-five strip: abbreviation then newest-first W/D/L chips.
    private func formRow(_ guide: FormGuide) -> some View {
        HStack(spacing: Theme.Spacing.sm) {
            Text(guide.team)
                .font(.system(size: 14).weight(.bold))
                .lineLimit(1)
                .frame(width: 118, alignment: .leading)
                .help(guide.team)
            ForEach(guide.results) { result in
                Button { board.openEvent(id: result.id, leagueID: live.league) } label: {
                    Text(outcomeLetter(result.outcome))
                        .font(.system(size: 12, weight: .heavy))
                        .foregroundStyle(.white)
                        .frame(width: 20, height: 20)
                        .background(outcomeColor(result.outcome), in: RoundedRectangle(cornerRadius: 4))
                }
                .buttonStyle(.plain)
                .help(result.summary + " · Klick: Spieldetail öffnen")
            }
            Spacer(minLength: 4)
        }
        .padding(.vertical, 1)
    }

    private func h2hRow(_ game: HeadToHeadGame) -> some View {
        HStack(spacing: Theme.Spacing.sm) {
            Circle()
                .fill(outcomeColor(game.outcome))
                .frame(width: 6, height: 6)
            Text(game.line)
                .font(.system(size: 14).weight(.semibold))
                .monospacedDigit()
                .lineLimit(2)
                .help(game.line)
            Spacer(minLength: 4)
            Text(game.date)
                .font(.system(size: 12))
                .foregroundStyle(.tertiary)
                .monospacedDigit()
        }
        .padding(.vertical, 1)
    }

    /// Column headings for the league table.
    private var standingsHeaderRow: some View {
        HStack(spacing: 0) {
            Text("#").frame(width: 20, alignment: .leading)
            Text("Team").frame(maxWidth: .infinity, alignment: .leading)
            Text("Live").frame(width: 52, alignment: .center)
            Text("Sp.").frame(width: 26, alignment: .trailing)
            Text("S-U-N").frame(width: 52, alignment: .trailing)
            Text("TD").frame(width: 34, alignment: .trailing)
            Text("Pkt.").frame(width: 30, alignment: .trailing)
        }
        .font(.system(size: 12, weight: .bold))
        .foregroundStyle(.tertiary)
    }

    private func standingsRow(_ row: StandingsRow) -> some View {
        HStack(spacing: 0) {
            Text(row.rank)
                .frame(width: 20, alignment: .leading)
                .foregroundStyle(.secondary)
            ProvisionalTableTeam(name: row.team, active: row.isProvisionalLive, liveScore: row.liveScore)
                .fontWeight(row.isMatchTeam ? .bold : .regular)
            ProvisionalLiveScoreBadge(score: row.liveScore, active: row.isProvisionalLive, teamName: row.team)
            Text(row.played).frame(width: 26, alignment: .trailing)
            Text(row.record).frame(width: 52, alignment: .trailing)
            Text(row.goalDiff).frame(width: 34, alignment: .trailing)
            Text(row.points)
                .fontWeight(.semibold)
                .frame(width: 30, alignment: .trailing)
        }
        .font(.system(size: 13))
        .monospacedDigit()
        .padding(.vertical, 2)
        .padding(.horizontal, 4)
        .background(
            row.isMatchTeam ? Color.accentColor.opacity(0.12) : .clear,
            in: RoundedRectangle(cornerRadius: 4, style: .continuous)
        )
    }

    private func outcomeLetter(_ o: FormResult.Outcome) -> String {
        switch o {
        case .win: return "S"
        case .draw: return "U"
        case .loss: return "N"
        case .unknown: return "–"
        }
    }

    private func outcomeColor(_ o: FormResult.Outcome) -> Color {
        switch o {
        case .win: return .green
        case .draw: return .gray
        case .loss: return .red
        case .unknown: return .secondary
        }
    }

    // MARK: - Odds tab (moneyline 3-way + spread + over/under)

    @ViewBuilder
    private var oddsTab: some View {
        if let odds = detail?.odds {
            VStack(alignment: .leading, spacing: Theme.Spacing.md) {
                sectionHeader("MONEYLINE")
                oddsRow(odds.homeTeam, odds.homeMoneyline)
                if !odds.drawMoneyline.isEmpty {
                    oddsRow("Unentschieden", odds.drawMoneyline)
                }
                oddsRow(odds.awayTeam, odds.awayMoneyline)

                if !odds.spread.isEmpty || !odds.overUnder.isEmpty {
                    sectionHeader("LINES")
                    if !odds.spread.isEmpty {
                        oddsLine("Spread", odds.spread)
                    }
                    if !odds.overUnder.isEmpty {
                        oddsLine("Over / Under", odds.overUnder)
                    }
                }

                if !odds.provider.isEmpty {
                    Text("Odds via \(odds.provider)")
                        .font(.system(size: 12))
                        .foregroundStyle(.tertiary)
                        .padding(.top, 2)
                }
            }
        }
    }

    /// One moneyline row: team (or "Unentschieden") on the left, American price on the
    /// right. An empty price reads as "—" rather than a blank gap.
    private func oddsRow(_ label: String, _ price: String) -> some View {
        HStack {
            Text(label)
                .font(.system(size: 14).weight(.semibold))
                .lineLimit(1)
            Spacer(minLength: 8)
            Text(price.isEmpty ? "—" : price)
                .font(.system(size: 15, weight: .bold, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(price.hasPrefix("-") ? .primary : Color.accentColor)
        }
        .padding(.vertical, 1)
    }

    /// A non-moneyline market line (spread / over-under): label left, value right.
    private func oddsLine(_ label: String, _ value: String) -> some View {
        HStack {
            Text(label)
                .font(.system(size: 14))
                .foregroundStyle(.secondary)
            Spacer(minLength: 8)
            Text(value)
                .font(.system(size: 14).weight(.semibold))
                .monospacedDigit()
        }
        .padding(.vertical, 1)
    }

    // MARK: - Info tab

    @ViewBuilder
    private var infoTab: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.sm) {
            ForEach(detail?.info ?? []) { item in
                HStack(alignment: .top) {
                    Text(item.label)
                        .font(.system(size: 14).weight(.semibold))
                        .foregroundStyle(.secondary)
                        .frame(width: 90, alignment: .leading)
                    Text(item.value)
                        .font(.system(size: 14))
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 4)
                }
            }
        }
    }

    private func centered<C: View>(@ViewBuilder _ content: () -> C) -> some View {
        VStack(spacing: Theme.Spacing.sm) { content() }
            .frame(maxWidth: .infinity)
            .frame(height: 120)
            .background(PopupHeightReporter())
    }

}

// StatBar: enlarged match-detail typography v1
