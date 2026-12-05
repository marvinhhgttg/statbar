import SwiftUI
import AppKit

/// The menu-bar popup: a dense, scan-first scoreboard rather than one oversized
/// hero card. Every game is a two-line cell —
/// away over home, scores right-aligned and monospaced, state/clock in a fixed
/// leading column, a 3pt brand-color edge so the eye finds a game by team color.
/// The Smart-Focus pick (`controller.focusMatch`) sits at the top and is the one
/// row that expands with situation context + Watch/ESPN actions; everything else
/// stays tight so more games fit above the fold.
struct StatsPopupView: View {
    @ObservedObject private var fan = HSVFanCenter.shared
    @ObservedObject private var board = MatchBoard.shared
    @ObservedObject var controller: PopupController
    @ObservedObject private var liveTables = LiveLeagueTables.shared
    @ObservedObject private var network = NetworkMonitor.shared
    /// matchID of the row under the cursor, so a "Für die Menüleiste auswählen" affordance can
    /// appear on hover (discoverability: a bare row tap doesn't say it pins).
    @State private var hoveredRow: String?

    private var prefs: UserPreferencesManager { .shared }

    /// Hard ceiling on the popup's height. Past this the content scrolls — in
    /// SwiftUI, top-anchored — so the popup is never taller than the screen and
    /// always opens showing its top. Mirrors `PopupController.maxPopupHeight`.
    private var maxPopupHeight: CGFloat { max(1, controller.popupViewportHeight) }

    /// Reduce Motion: skip the goal-flash scale bounce (the green tint still fires
    /// as a non-motion cue).
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// Larger-text legibility (Settings → General). Scales the two fixed-size
    /// readouts (team name, score); semantic-font chrome scales via the injected
    /// dynamicTypeSize below. ponytail: a flat multiplier — the dense 320pt layout
    /// can't take per-style Dynamic Type without reflowing.
    private var textScale: CGFloat { prefs.largeText ? 1.3 : 1 }

    var body: some View {
        Group {
            if controller.isNotchPresentation {
                scene
                    .frame(width: controller.presentationWidth)
                    .frame(maxHeight: .infinity, alignment: .top)
                    .foregroundStyle(.white)
                    .background(Color.clear)
                    .environment(\.colorScheme, .dark)
                    .preferredColorScheme(.dark)
            } else {
                scene.modifier(PopupContentStyle())
                    .frame(width: 420)
                    .frame(maxHeight: .infinity, alignment: .top)
                    .clipShape(RoundedRectangle(cornerRadius: Theme.Radius.popup, style: .continuous))
            }
        }
        .sbInterface(notch: controller.isNotchPresentation)
        .background { PopupBackdrop(notch: controller.isNotchPresentation) }
        .environment(\.dynamicTypeSize, prefs.largeText ? .xLarge : .medium)
        .onPreferenceChange(PopupMeasuredHeightKey.self) { [controller, scene = controller.popupSceneKey] height in
            Task { @MainActor in controller.reportPopupHeight(height, scene: scene) }
        }
        .onPreferenceChange(PopupChromeHeightKey.self) { [controller, scene = controller.popupSceneKey] height in
            Task { @MainActor in controller.reportPopupChromeHeight(height, scene: scene) }
        }
    }

    /// The popup's scrollable body. Every scene shares one contract: size to its
    /// content, cap at `maxPopupHeight`, scroll past that. The panel re-fits to the
    /// active scene on each navigation (`PopupController.fitToContent`). All
    /// top-anchored — scrolling moves content, never reveals hidden chrome.
    @ViewBuilder
    private var scene: some View {
        if fan.settings.enabled && (controller.hsvFanHome || fan.spoiler) {
            HSVFanPopupView(controller: controller)
        } else if let teamPage = controller.teamPage {
            TeamPageScene(controller: controller, context: teamPage)
                .frame(maxHeight: maxPopupHeight, alignment: .top)
        } else if let detail = controller.detailMatch {
            MatchDetailScene(controller: controller, match: detail)
                .frame(maxHeight: maxPopupHeight, alignment: .top)
        } else if controller.currentMatches.isEmpty, !controller.emptyStandings.isEmpty,
                  let league = controller.emptyStandingsLeague {
            VStack(alignment: .leading, spacing: Theme.Spacing.lg) {
                VStack(alignment: .leading, spacing: 8) { header; PinnedGamesSection(compact: true) }
                    .fixedSize(horizontal: false, vertical: true)
                    .background(PopupHeightReporter(extra: 2 * Theme.Spacing.lg + 2 * Theme.Spacing.lg + PopupVerticalSizing.gripHeight))
                MatchdayTablePane(leagueID: league.id, fallback: controller.emptyStandings,
                    scrollKey: controller.popupSceneKey + "|table",
                    openWindow: { controller.dismiss(); TablesWindow.shared.show(leagueID: league.id) })
                quickActionsFooter.fixedSize(horizontal: false, vertical: true).background(PopupHeightReporter())
            }.padding(Theme.Spacing.lg)
        } else {
            ScrollView(.vertical) {
                listScene
                    .fixedSize(horizontal: false, vertical: true)
                    .background(PopupHeightReporter(extra: PopupVerticalSizing.gripHeight, chrome: false))
            }
            .frame(maxHeight: maxPopupHeight, alignment: .top)
        }
    }

    /// The default scene: header + league filter + grouped scoreboard + footer.
    private var listScene: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.lg) {
            if !network.isOnline { offlineBanner }

            header
            SBCompetitionQuickSelection(selectedID: controller.selectedLeagueID, browsing: true, select: controller.selectCompetitionQuickly)
            PinnedGamesSection(compact: true)
            SourceFreshnessView(match: nil)

            if showsSearchField { searchField }

            content

            Divider()
            quickActionsFooter
            Link("Daten: OpenLigaDB · ODbL 1.0", destination: URL(string: "https://www.openligadb.de/lizenz")!)
                .sbFont(14)
            Text("Gemeldeter Stand; laufender Spielstatus und Spielminute sind nicht bestätigt.")
                .sbFont(14).foregroundStyle(.secondary)
        }
        .padding(Theme.Spacing.lg)
    }

    // MARK: - Search

    /// Show the search box only when there's a loaded scoreboard worth filtering.
    private var showsSearchField: Bool {
        controller.hasLoaded && !controller.visibleMatches.isEmpty
    }

    private var searchField: some View {
        HStack(spacing: Theme.Spacing.sm) {
            Image(systemName: "magnifyingglass")
                .sbFont(14)
                .foregroundStyle(.secondary)
            TextField("Vereine oder Wettbewerbe suchen", text: $controller.searchQuery)
                .textFieldStyle(.plain)
                .sbFont(16)
            if !controller.searchQuery.isEmpty {
                Button { controller.searchQuery = "" } label: {
                    Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
                .help("Suche löschen")
            }
        }
        .padding(.horizontal, Theme.Spacing.md)
        .padding(.vertical, Theme.Spacing.sm)
        .floatingGlass(Capsule())
    }

    /// Flat, ranked result list while searching — tap a row to pin/open it, the
    /// same actions as the scoreboard. Honest empty state when nothing matches.
    @ViewBuilder
    private var searchResultsView: some View {
        let results = controller.searchResults
        if results.isEmpty {
            VStack(spacing: Theme.Spacing.sm) {
                Image(systemName: "magnifyingglass")
                    .sbFont(22)
                    .foregroundStyle(.tertiary)
                Text("No matches for “\(controller.searchQuery)”")
                    .sbFont(16)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, Theme.Spacing.xl)
        } else {
            let focusID = controller.focusMatch?.matchID
            VStack(alignment: .leading, spacing: Theme.Spacing.sm) {
                ForEach(results, id: \.matchID) { match in
                    scoreRow(match, focused: match.matchID == focusID)
                }
            }
        }
    }

    // MARK: - Header

    private var header: some View {
        HStack(spacing: 12) {
            AppLogoView(size: 30)
            VStack(alignment: .leading, spacing: 2) {
                Text("StatBar").sbFont(20, weight: .bold)
                leagueFilter
            }
            Spacer(minLength: 4)
            Menu { SBMainMenu() } label: { Image(systemName: "line.3.horizontal").frame(width: 24, height: 24) }
                .menuStyle(.borderlessButton).help("Hauptmenü")
            Button { controller.refresh() } label: { Image(systemName: "arrow.clockwise").frame(width: 24, height: 24) }
                .buttonStyle(.borderless).disabled(controller.isRefreshing).help("Spielstände aktualisieren")
            Button { controller.openSettings() } label: { Image(systemName: "slider.horizontal.3").frame(width: 24, height: 24) }
                .buttonStyle(.borderless).help("Einstellungen öffnen")
        }
    }

    // MARK: - League filter

    /// Single dropdown that scopes the list — replaces the old two rows of sport
    /// and league chips. Collapses to a plain "StatBar" title when there's only
    /// one league to show (nothing to filter). "Alle Wettbewerbe" picks the across-
    /// sport scope; each enabled league narrows to it.
    @ViewBuilder
    private var leagueFilter: some View {
        let leagues = prefs.activeLeagues
        if leagues.count > 1 {
            Menu {
                Button {
                    controller.selectCompetitionQuickly(nil)
                } label: {
                    Label("Alle Wettbewerbe", systemImage: controller.selectedLeagueID == nil ? "checkmark" : "")
                }
                Divider()
                ForEach(leagues) { league in
                    Button {
                        controller.selectCompetitionQuickly(league.id)
                    } label: {
                        Label(league.displayName,
                              systemImage: controller.selectedLeagueID == league.id ? "checkmark" : "")
                    }
                }
            } label: {
                HStack(spacing: 4) {
                    Text(currentScopeName)
                        .sbFont(17)
                        .lineLimit(1)
                    Image(systemName: "chevron.down")
                        .sbFont(14, weight: .bold)
                        .foregroundStyle(.secondary)
                }
                .padding(.horizontal, Theme.Spacing.sm)
                .padding(.vertical, Theme.Spacing.xxs)
                .floatingGlass(Capsule(), fallback: .clear)
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .fixedSize()
            .help("Nach Wettbewerb filtern")
        } else {
            Text(currentScopeName).sbFont(16).foregroundStyle(.secondary)
        }
    }

    /// The label for the current league scope, shown on the dropdown.
    private var currentScopeName: String {
        if let id = controller.selectedLeagueID, let league = LeagueCatalog.byID(id) { return league.displayName }
        return prefs.activeLeagues.count == 1 ? (prefs.activeLeagues.first?.displayName ?? "StatBar") : "Alle Wettbewerbe"
    }

    // MARK: - Content switch

    @ViewBuilder
    private var content: some View {
        if controller.isSearching {
            searchResultsView
        } else if !controller.hasLoaded {
            loadingState
        } else if controller.currentMatches.isEmpty {
            emptyState
        } else {
            scoreboard
        }
    }

    // MARK: - Scoreboard

    private var liveCount: Int { controller.liveMatches.count }

    /// ESPN-style scoreboard, live-first. Live games across every league in scope
    /// are promoted into one flat Live section at the very top (the only time-
    /// sensitive content — the way ESPN/Apple surface in-progress games). Below it,
    /// with more than one league in view, the *remaining* games group under league
    /// headers (Upcoming → Final) for browsing; with a single league in scope the
    /// header would just echo the filter, so it falls back to flat Upcoming / Final.
    private var scoreboard: some View {
        let focusID = controller.focusMatch?.matchID
        let groups = controller.leagueGroups
        return VStack(alignment: .leading, spacing: Theme.Spacing.lg) {
            section("Live", isLive: true, matches: controller.liveMatches, cap: 8, focusID: focusID)
            if groups.count > 1 {
                ForEach(groups, id: \.league.id) { group in
                    leagueSection(group.league, matches: group.matches, focusID: focusID)
                }
            } else {
                section("Termine / gemeldete Stände", isLive: false, matches: controller.upcomingMatches, cap: 8, focusID: focusID)
                section("Beendet", isLive: false, matches: controller.finalMatches, cap: 8, focusID: focusID)
            }
        }
    }

    /// One league block: a name header (with a live count) over that league's
    /// games. ponytail: text header, no crest — LogoView resolves *team* art, so
    /// a league id would render a wrong monogram rather than the comp's badge.
    private func leagueSection(_ league: LeagueDefinition, matches: [Match], focusID: String?) -> some View {
        let live = matches.filter(\.isLive).count
        return VStack(alignment: .leading, spacing: Theme.Spacing.sm) {
            HStack(spacing: Theme.Spacing.xs) {
                Text(league.displayName.uppercased())
                    .sbFont(14, weight: .bold)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                if live > 0 {
                    HStack(spacing: 3) {
                        LiveDot(size: 5)
                        Text("\(live)").sbFont(14, weight: .bold).foregroundStyle(Theme.live)
                    }
                } else {
                    Text("\(matches.count)")
                        .sbFont(14, weight: .semibold)
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 5).padding(.vertical, 1)
                        .background(Theme.rowFill, in: Capsule())
                }
                Spacer()
            }
            ForEach(Array(matches.prefix(6)), id: \.matchID) { match in
                scoreRow(match, focused: match.matchID == focusID)
            }
        }
    }

    /// One labeled scoreboard section. Header shows the state and a game count;
    /// hidden entirely when the section is empty so off-season sports don't render
    /// dead headers.
    @ViewBuilder
    private func section(_ title: String, isLive: Bool, matches: [Match], cap: Int, focusID: String?) -> some View {
        if !matches.isEmpty {
            VStack(alignment: .leading, spacing: Theme.Spacing.sm) {
                HStack(spacing: Theme.Spacing.xs) {
                    if isLive { LiveDot(size: 5) }
                    Text(title.uppercased())
                        .sbFont(14, weight: .bold)
                        .foregroundStyle(isLive ? Theme.live : .secondary)
                    Text("\(matches.count)")
                        .sbFont(14, weight: .semibold)
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 5)
                        .padding(.vertical, 1)
                        .background(Theme.rowFill, in: Capsule())
                    Spacer()
                }
                ForEach(Array(matches.prefix(cap)), id: \.matchID) { match in
                    scoreRow(match, focused: match.matchID == focusID)
                }
            }
        }
    }

    private func scoreRow(_ match: Match, focused: Bool) -> some View {
        let followed = MatchFocus.followedSide(match, followedTeams: prefs.followedTeams)
        return HStack(spacing: 5) {
            Button {
                // Opening details must not change the selected notch game.
                if controller.hasDetail(match) { controller.openDetail(match) }
            } label: {
                MatchdayScoreCard(match: match, selected: focused, largeText: prefs.largeText, flashing: focused && controller.flash, followedName: followed)
            }
            .buttonStyle(.plain)
            .help("Spieldetail öffnen")
            VStack(spacing: 9) {
                Button { board.toggle(match) } label: {
                    Image(systemName: board.isPinned(match) ? "pin.fill" : "pin")
                        .foregroundStyle(board.isPinned(match) ? Color.accentColor : Color.secondary)
                }
                .help(board.isPinned(match) ? "Pin entfernen" : "Zusätzlich anheften")
                Button { MatchCalendarExport.save(matches: [match]) } label: { Image(systemName: "calendar.badge.plus") }
                    .disabled(match.isFinal || (match.kickoff ?? .distantPast) <= Date())
                    .help("Einmalig als Kalenderdatei exportieren")
            }
            .buttonStyle(.plain)
            .padding(.trailing, 4)
        }
        .accessibilityElement(children: .contain)
    }

    /// VoiceOver readout for a score row, in the row's visual order (away over
    /// home). Plain language so the state isn't carried by color alone.
    private func accessibilityLabel(for match: Match) -> String {
        let away = match.awayTeam, home = match.homeTeam
        if match.hasUnconfirmedStatus {
            if !match.hasReportedScore { return "Spielstand fehlt; Live-Status nicht bestätigt." }
            return "Gemeldeter Stand: \(away) \(match.awayScore), \(home) \(match.homeScore). Live-Status nicht bestätigt."
        }
        if match.isFinal {
            let ot = MatchFocus.isOvertime(match) ? " after extra time" : ""
            return "Full time\(ot). \(away) \(match.awayScore), \(home) \(match.homeScore)."
        }
        if match.isLive {
            let clock = match.gameClock.isEmpty ? "in progress" : match.gameClock
            return "Live, \(clock). \(away) \(match.awayScore), \(home) \(match.homeScore)."
        }
        return "\(away) versus \(home), \(match.scheduledTimeText)."
    }

    /// Row tooltip: finals open their story; live/upcoming pin to the menu bar.
    private func helpText(_ match: Match) -> String {
        if match.isFinal {
            return controller.hasDetail(match) ? "Spieldetail öffnen" : "Beendet"
        }
        return isPinned(match) ? "In der Menüleiste ausgewählt" : "Klicken, um die Partie auszuwählen"
    }

    /// True when this game is the user's explicit menu-bar pin (Auto Focus off and
    /// this matchID pinned). Drives the "in der Menüleiste" badge.
    private func isPinned(_ match: Match) -> Bool {
        board.isPinned(match)
    }

    /// Per-row pin affordance. Pinned game shows a filled pin + "Menüleiste" so it's
    /// clear which game is up top; any other row reveals a faint outline pin on
    /// hover, telling the user a tap pins it there (fixes the hidden-action gap).
    @ViewBuilder
    private func pinIndicator(_ match: Match) -> some View {
        if isPinned(match) {
            HStack(spacing: 3) {
                Image(systemName: "pin.fill")
                Text("Menüleiste")
            }
            .sbFont(14, weight: .bold)
            .foregroundStyle(Color.accentColor)
            .padding(.horizontal, 5)
            .padding(.vertical, 2)
            .background(Color.accentColor.opacity(0.12), in: Capsule())
            .padding(6)
        } else if hoveredRow == match.matchID && !match.isFinal {
            // Only live/upcoming games are pinnable; no pin hint on finished rows.
            Image(systemName: "pin")
                .sbFont(14, weight: .semibold)
                .foregroundStyle(.secondary)
                .padding(7)
        }
    }

    /// Fixed-width leading column: live dot + state word ("78'", "FT",
    /// scheduled time). Keeps every row's teams aligned regardless of state.
    private func stateColumn(_ match: Match) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            if match.isLive { LiveDot(size: 6) }
            Text(stateText(match))
                .sbFont(14, weight: .semibold)
                .foregroundStyle(match.isLive ? Theme.live : .secondary)
                .lineLimit(2)
                .multilineTextAlignment(.leading)
            if let day = finalDayText(match) {
                Text(day)
                    .font(.system(size: 9 * textScale, weight: .medium))
                    .foregroundStyle(.tertiary)
            }
        }
        .frame(width: 54, alignment: .leading)
    }

    /// Day a finished game was played ("Gestern", "Mon"), shown under "Beendet"
    /// so older results don't read as today's. Nil for today's finals (no clutter)
    /// and for non-final rows.
    private func finalDayText(_ match: Match) -> String? {
        guard match.isFinal, let kickoff = match.kickoff else { return nil }
        let cal = Calendar.current
        if cal.isDateInToday(kickoff) { return nil }
        if cal.isDateInYesterday(kickoff) { return "Gestern" }
        return kickoff.formatted(.dateTime.weekday(.abbreviated))
    }

    private func teamLine(_ name: String, score: Int, logoURL: String?, match: Match,
                          followed: Bool, winner: Bool, showScore: Bool, flashing: Bool) -> some View {
        HStack(spacing: Theme.Spacing.sm) {
            LogoView(teamID: name, sport: match.sport, league: match.league,
                     label: name, size: 16 * textScale, overrideURL: logoURL)
            Text(name)
                .font(.system(size: 12 * textScale, weight: .semibold))
                .fontWeight(followed ? .heavy : .semibold)
                .foregroundStyle(followed ? Color.accentColor : .primary)
                .lineLimit(1)
            Spacer(minLength: 4)
            if showScore {
                scoreText(score, winner: winner, flashing: flashing)
            }
        }
    }

    /// One side's score. Loser dims on finals; the focused game's score pops +
    /// tints green and rolls (macOS 14+) when `controller.flash` fires.
    @ViewBuilder
    private func scoreText(_ value: Int, winner: Bool, flashing: Bool) -> some View {
        let base = Text("\(value)")
            .font(.system(size: 15 * textScale, weight: .heavy, design: .default))
            .monospacedDigit()
            .foregroundStyle(flashing ? Theme.live : (winner ? Color.primary : Color.secondary))
        Group {
            if #available(macOS 14.0, *) {
                base.contentTransition(.numericText())
            } else {
                base
            }
        }
        .scaleEffect(flashing && !reduceMotion ? 1.12 : 1)
        .animation(.spring(response: 0.3, dampingFraction: 0.5), value: flashing)
        .animation(.easeInOut(duration: 0.3), value: value)
    }

    /// The focused row's extra detail: a single situation line.
    private func focusedExtras(_ match: Match) -> some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.sm) {
            if let ctx = contextStat(for: match) {
                Text(ctx)
                    .sbFont(14)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .padding(.top, Theme.Spacing.xs)
    }

    // MARK: - Row helpers

    /// True when this side is winning (or tied) on a final, else true so live
    /// scores never dim. Drives loser-dimming on finished games.
    private func winner(_ match: Match, homeSide: Bool) -> Bool {
        guard match.isFinal else { return true }
        return homeSide ? match.homeScore >= match.awayScore
                        : match.awayScore >= match.homeScore
    }

    /// Brand-edge color: the followed team's color when one is in the match
    /// (highlights games you care about), else the home team's.
    private func edgeHex(_ match: Match, followed: String?) -> String? {
        if let followed {
            return followed == match.homeTeam ? match.homeColor : match.awayColor
        }
        return match.homeColor ?? match.awayColor
    }

    /// Leading-column state word.
    private func stateText(_ match: Match) -> String {
        if match.hasUnconfirmedStatus { return "Stand / Status offen" }
        if match.isFinal { return "FT" }
        return match.scheduledTimeText
    }

    // MARK: - States

    /// Shown instead of an error when connectivity drops.
    private var offlineBanner: some View {
        HStack(spacing: Theme.Spacing.md) {
            Image(systemName: "wifi.slash").foregroundStyle(.orange)
            Text("Offline · zuletzt gespeicherte Spielstände")
                .sbFont(14, weight: .medium)
                .foregroundStyle(.secondary)
            Spacer()
        }
        .padding(.horizontal, Theme.Spacing.lg)
        .padding(.vertical, Theme.Spacing.sm)
        .background(Color.orange.opacity(0.12),
                    in: RoundedRectangle(cornerRadius: Theme.Radius.row, style: .continuous))
    }

    /// Off-day empty state. ESPN never shows a dead screen: when one league is in
    /// scope and its table has loaded, show the standings; otherwise fall back to
    /// the honest off-season note + "leagues playing now" suggestions.
    @ViewBuilder
    private var emptyState: some View {
        if !controller.emptyStandings.isEmpty, let league = controller.emptyStandingsLeague {
            standingsEmptyState(controller.emptyStandings, league: league)
        } else {
            suggestionEmptyState
        }
    }

    /// The scoped league's table, shown when there are no games today — the
    /// "always something to look at" surface. Scrolls within the popup so a full
    /// 20-team table never blows past the panel height.
    private func standingsEmptyState(_ rows: [StandingsRow], league: LeagueDefinition) -> some View {
        let rows = liveTables.rows(leagueID: league.id, fallback: rows)
        return VStack(alignment: .leading, spacing: Theme.Spacing.md) {
            HStack(spacing: Theme.Spacing.xs) {
                Image(systemName: "calendar").foregroundStyle(.secondary)
                Text("Heute keine Spiele").sbFont(16, weight: .semibold)
                Spacer()
                Text("TABELLE").sbFont(14, weight: .bold).foregroundStyle(.tertiary)
            }
            ProvisionalTableStatus(rows: rows)
            standingsHeaderRow
            // No inner ScrollView: the whole popup scrolls as one (top-anchored),
            // so a 20-team table never nests a second vertical scroller.
            VStack(spacing: 1) {
                ForEach(rows) { row in standingsRow(row) }
            }
        }
    }

    /// Column header for the mini table: # · Team · P · GD · Pts (the compact
    /// columns that fit the 320pt popup; W-D-L is dropped to keep it legible).
    private var standingsHeaderRow: some View {
        standingsCells(pos: "#", team: "Team", played: "Sp.", gd: "TD", pts: "Pkt.", header: true)
            .sbFont(14, weight: .bold)
            .foregroundStyle(.secondary)
            .padding(.horizontal, Theme.Spacing.sm)
    }

    private func standingsRow(_ row: StandingsRow) -> some View {
        standingsCells(pos: row.rank, team: row.team, played: row.played,
                       gd: row.goalDiff, pts: row.points, active: row.isProvisionalLive, liveScore: row.liveScore)
            .sbFont(14)
            .foregroundStyle(row.isMatchTeam ? Color.accentColor : .primary)
            .padding(.vertical, 3)
            .padding(.horizontal, Theme.Spacing.sm)
            .background(row.isMatchTeam ? Theme.rowFillSelected : Color.clear,
                        in: RoundedRectangle(cornerRadius: 5, style: .continuous))
    }

    private func standingsCells(pos: String, team: String, played: String,
                                gd: String, pts: String, active: Bool = false, liveScore: ProvisionalLiveScore? = nil, header: Bool = false) -> some View {
        HStack(spacing: Theme.Spacing.sm) {
            Text(pos).frame(width: 18, alignment: .trailing).foregroundStyle(.secondary)
            ProvisionalTableTeam(name: team, active: active, liveScore: liveScore)
            if header {
                Text("Live").frame(width: 52, alignment: .center)
            } else {
                ProvisionalLiveScoreBadge(score: liveScore, active: active, teamName: team)
            }
            Text(played).frame(width: 22, alignment: .trailing).monospacedDigit()
            Text(gd).frame(width: 32, alignment: .trailing).monospacedDigit()
            Text(pts).frame(width: 28, alignment: .trailing).fontWeight(.semibold).monospacedDigit()
        }
    }

    /// Truly nothing in scope — no live, final, or scheduled matches. Offer the
    /// leagues that *are* playing right now (one tap to add + refresh), instead
    /// of implying the feed is broken.
    private var suggestionEmptyState: some View {
        let suggestions = Array(controller.suggestedInSeasonLeagues.prefix(3))

        return VStack(spacing: Theme.Spacing.md) {
            AppLogoView(size: 44).opacity(0.9)

            Text("Derzeit keine Spiele")
                .sbFont(17)
                .multilineTextAlignment(.center)

            Text(suggestions.isEmpty
                 ? "Keine Termine vorhanden. Weitere verfügbare Ligen findest du in den Einstellungen."
                 : "Weitere Begegnungen in diesen Wettbewerben:")
                .sbFont(14)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)

            if !suggestions.isEmpty {
                VStack(spacing: Theme.Spacing.sm) {
                    ForEach(suggestions, id: \.id) { league in
                        Button {
                            controller.enableSuggestedLeague(league)
                        } label: {
                            Label("Add \(league.displayName)", systemImage: "plus.circle.fill")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(SBButtonStyle(prominent: true))
                        .controlSize(.small)
                    }
                }
                .padding(.horizontal, Theme.Spacing.xl)
            }

            Button("Einstellungen öffnen") { controller.openSettings() }
                .buttonStyle(SBButtonStyle())
                .controlSize(.small)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, Theme.Spacing.xl)
    }

    /// Cold-launch placeholder: skeleton rows matching the real row shape so the
    /// popup never flashes an empty state before the first fetch resolves.
    private var loadingState: some View {
        VStack(spacing: Theme.Spacing.sm) {
            ForEach(0..<3, id: \.self) { _ in skeletonRow }
            HStack(spacing: Theme.Spacing.md) {
                ProgressView().controlSize(.small)
                Text("Spielstände werden geladen …")
                    .sbFont(14)
                    .foregroundStyle(.secondary)
            }
            .padding(.top, Theme.Spacing.xs)
        }
        .accessibilityLabel(Text("Spielstände laden"))
    }

    private var skeletonRow: some View {
        HStack(spacing: Theme.Spacing.md) {
            skeleton(width: 30, height: 10)
            VStack(spacing: 6) {
                skeleton(width: .infinity, height: 12)
                skeleton(width: .infinity, height: 12)
            }
        }
        .padding(.vertical, Theme.Spacing.md)
        .padding(.horizontal, Theme.Spacing.lg)
        .background(Theme.rowFill, in: RoundedRectangle(cornerRadius: Theme.Radius.row, style: .continuous))
    }

    private func skeleton(width: CGFloat, height: CGFloat) -> some View {
        RoundedRectangle(cornerRadius: 4, style: .continuous)
            .fill(Color.secondary.opacity(0.12))
            .frame(maxWidth: width == .infinity ? .infinity : width)
            .frame(height: height)
    }

    // MARK: - Quick Actions

    private var quickActionsFooter: some View {
        HStack(spacing: 10) {
            Button { MatchBoardWindow.shared.show() } label: { Label("Konferenz", systemImage: "square.grid.2x2") }.buttonStyle(SBButtonStyle()).controlSize(.small)
            Button { HSVAnalysisWindow.shared.show() } label: { Label("HSV-Check", systemImage: "text.alignleft") }.buttonStyle(SBButtonStyle()).controlSize(.small)
            Spacer(minLength: 0)
            moreMenu
        }
    }

    /// Low-frequency actions (updates, quit) folded behind one overflow control so
    /// the footer reads as a single primary action (Refresh) instead of a button row.
    private var moreMenu: some View {
        Menu {
            Button("Tabellen im Fenster …") { controller.dismiss(); TablesWindow.shared.show(leagueID: controller.selectedLeagueID ?? "ger.1") }
            Button("HSV-Spieltags-Simulation …") { controller.dismiss(); HSVSimulationWindow.shared.show() }
            Button("Konferenz / Meine Vereine …") { MatchBoardWindow.shared.show() }
            Button("Nächstes angeheftetes Spiel") { board.next() }
                .disabled(board.activePins.count < 2)
            Button("Notch-Vorschau (10 Sekunden)") { NotchScoreController.shared.showPreview() }
            Divider()
            Button("StatBar beenden") { controller.quitApp() }
        } label: {
            Image(systemName: "ellipsis.circle")
                .sbFont(16)
                .foregroundStyle(.secondary)
                .frame(width: 30, height: 26)
                .contentShape(Rectangle())
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
        .help("Weitere Aktionen")
    }

    private func quickAction(_ symbol: String, _ help: String, spinning: Bool = false,
                             tint: Color = .secondary, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .sbFont(16)
                .foregroundStyle(tint)
                .frame(width: 30, height: 26)
                .contentShape(Rectangle())
                .rotationEffect(.degrees(spinning ? 360 : 0))
                .animation(spinning ? .linear(duration: 0.8).repeatForever(autoreverses: false) : .default, value: spinning)
        }
        .buttonStyle(.plain)
        .help(help)
    }

    // MARK: - Context line

    /// Secondary context line for the focused game (period / half text).
    private func contextStat(for match: Match) -> String? {
        match.detail.isEmpty ? nil : match.detail
    }
}
