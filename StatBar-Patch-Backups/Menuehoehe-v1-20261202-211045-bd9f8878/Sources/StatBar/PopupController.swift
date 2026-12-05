import AppKit
import SwiftUI

/// Top-anchors an NSScrollView. AppKit views are bottom-left origin, so a plain
/// clip view makes NSScrollView show the *bottom* of overflowing content first
/// and clip the top on open. Flipping the clip view puts (0,0) at the top-left,
/// so the popup always opens at its top and scrolling only moves content — never
/// reveals previously hidden chrome.
private final class TopAnchoredClipView: NSClipView {
    override var isFlipped: Bool { true }
    override func constrainBoundsRect(_ proposedBounds: NSRect) -> NSRect {
        var rect = super.constrainBoundsRect(proposedBounds)
        rect.origin = .zero
        return rect
    }
}

/// Borderless panels report `canBecomeKey == false`, so an embedded TextField
/// (the search field) can never get keyboard focus — you can't type. Override
/// it. `.nonactivatingPanel` still keeps the owner app from activating, so the
/// popup stays transient.
private final class KeyablePanel: NSPanel {
    override var canBecomeKey: Bool { true }
}

@MainActor
final class PopupController: NSObject, ObservableObject {
    private var competitionQuickBrowse = false
    @Published var hsvFanHome = true { didSet { if hsvFanHome { competitionQuickBrowse = false } } }
    func showAllGamesFromMenu() {
        if isShown { dismiss(animated: false) }
        present()
        showFanGames()
    }
    // A view change is not a request to unpin or change the notch focus.
    func selectCompetitionQuickly(_ leagueID: String?) {
        guard !HSVFanCenter.shared.spoiler else { return }
        if let leagueID, !UserPreferencesManager.shared.enabledLeagues.contains(leagueID) { return }
        competitionQuickBrowse = true
        closeDetail()
        SBUnifiedNavigation.shared.games(leagueID)
        selectedLeagueID = leagueID
        searchQuery = ""
        measuredPopupHeight = 0; minimumSceneHeight = 360
        loadEmptyStandingsIfNeeded(); scheduleFit()
    }
    func showCompetitionQuickly(_ leagueID: String?) {
        guard !HSVFanCenter.shared.spoiler else { return }
        if !isShown { show() }
        selectCompetitionQuickly(leagueID)
    }

    func showFanGames() {
        closeDetail(); hsvFanHome = false; SBUnifiedNavigation.shared.games(selectedLeagueID); scheduleFit()
    }
    private let statusItem: NSStatusItem
    private var panel: NSPanel?
    private var globalMonitor: Any?
    private var localMonitor: Any?
    /// Kept so the panel can re-fit when async content (scores, standings)
    /// lands *after* the popup is already open —
    /// otherwise the panel stays at its open-time height and the extra content is
    /// clipped (the "half popup"). The hosting view auto-sizes to its content
    /// (`sizingOptions`); `frameObserver` watches that and re-fits the panel.
    private var hosting: NSHostingView<StatsPopupView>?
    private var scroll: NSScrollView?
    private var frameObserver: NSObjectProtocol?
    @Published private(set) var isNotchPresentation = false
    @Published private(set) var presentationWidth: CGFloat = 420
    private var notchScreen: NSScreen?
    private var revealingNotch = false
    private var fitting = false
    private var lifecycleObservers: [(NotificationCenter, NSObjectProtocol)] = []
    private var closingPanel: NSPanel?
    // StatBar manual popup height v1
    @Published private(set) var popupViewportHeight: CGFloat = 520
    @Published private(set) var manualHeightActive = false
    private var resizingVertically = false
    private var resizeStartFrame: NSRect?
    private var measuredPopupHeight: CGFloat = 0
    private var minimumSceneHeight: CGFloat = 360
    private var liveTableTimer: Timer?

    var popupSceneKey: String {
        let mode = isNotchPresentation ? "notch" : "icon"
        let prefix = "\(mode):\(presentationWidth)"
        if let teamPage { return "\(prefix)|team:\(teamPage.teamID)" }
        if let detailMatch { return "\(prefix)|match:\(detailMatch.matchID)" }
        return "\(prefix)|ui:\(SBUnifiedNavigation.shared.signature)|spoiler:\(HSVFanCenter.shared.spoiler)"
    }
    func reportPopupChromeHeight(_ height: CGFloat, scene: String) {
        guard isShown, scene == popupSceneKey, height.isFinite, height >= 0 else { return }
        let minimum = max(PopupVerticalSizing.minimumHeight, height.rounded(.up) + 32)
        guard abs(minimumSceneHeight - minimum) > 1 else { return }
        minimumSceneHeight = minimum
        scheduleFit()
    }
    func reportPopupHeight(_ height: CGFloat, scene: String) {
        guard isShown, scene == popupSceneKey, height.isFinite, height > 0,
              abs(measuredPopupHeight - height) > 1 else { return }
        measuredPopupHeight = height.rounded(.up)
        scheduleFit()
    }
    private func heightAvailableForContent() -> CGFloat {
        let screenSpace = availablePopupHeight(for: isNotchPresentation ? notchScreen : nil)
        return min(screenSpace, max(minimumSceneHeight, PopupVerticalSizing.contentMaximum(available: screenSpace, measured: measuredPopupHeight)))
    }
    private func refreshVisibleLeagueTable() {
        guard isShown else { return }
        let leagueID = teamPage?.leagueID ?? detailMatch?.league ?? (SBUnifiedNavigation.shared.section == .tables ? SBUnifiedNavigation.shared.tableLeagueID : nil)
        guard let leagueID, !HSVFanCenter.shared.spoiler, UserPreferencesManager.shared.enabledLeagues.contains(leagueID) else { return }
        Task { await LiveLeagueTables.shared.refresh(leagueID: leagueID) }
    }


    @Published var matches: [Match] = []
    /// False until the first fetch completes (success, empty, or cache). Lets the
    /// popup show a loading placeholder on cold launch instead of a premature
    /// "No games" empty state.
    @Published var hasLoaded = false
    @Published var flash = false
    /// Popup navigation: the active league filter. `nil` = all enabled leagues
    /// across every sport (the "All" scope). Otherwise a single league id. One
    /// flat filter replaces the old two-row sport+league tab model.
    @Published var selectedLeagueID: String?

    /// Runtime search text. Non-empty collapses the grouped scoreboard into a
    /// flat, ranked result list so the user can jump straight to a game.
    @Published var searchQuery = ""

    /// Detail drill-down: the game whose timeline is shown, or nil for the list.
    /// Driven by `openDetail`/`closeDetail`; the popup renders the detail scene
    /// whenever this is non-nil.
    @Published var detailMatch: Match?
    /// The fetched timeline for `detailMatch` (goals/cards/subs), or nil while
    /// loading / when none is available.
    @Published var detailData: MatchDetail?
    /// True while the *first* detail fetch for the current game is in flight, so
    /// the detail scene shows a spinner instead of a premature empty state.
    @Published var detailLoading = false

    /// Team-page drill-down (one level above detail): the team whose page is
    /// shown, or nil. Driven by `openTeamPage`/`closeTeamPage`.
    @Published var teamPage: TeamPageContext?
    /// The fetched page (results/fixtures/standings) for `teamPage`, or nil while
    /// loading.
    @Published var teamPageData: TeamPage?
    /// True while the first team-page fetch is in flight.
    @Published var teamPageLoading = false

    /// Opens the standalone Settings window (set by AppDelegate).
    var onOpenSettings: (() -> Void)?
    /// Forces an immediate score refresh (set by AppDelegate).
    var onRefresh: (() -> Void)?
    /// Triggers the updater (set by AppDelegate).
    var onCheckForUpdates: (() -> Void)?
    /// Fired when the focus/pin or favourite-sport selection changes, so the menu
    /// bar (and notch) re-render the chosen game *immediately* instead of waiting
    /// for the next score refresh. Set by AppDelegate.
    var onFocusChanged: (() -> Void)?

    /// Spins the Refresh quick-action glyph while a manual refresh is in flight.
    @Published var isRefreshing = false

    /// League table shown in the empty state when the scoped league has no games
    /// (off-day) — ESPN's "never a dead screen". Empty until lazily fetched.
    @Published var emptyStandings: [StandingsRow] = []
    /// The league whose standings are currently loaded, so a re-render doesn't
    /// re-fetch and a scope change re-triggers.
    private var standingsLoadedFor: String?

    private let popupWidth: CGFloat = 420
    private let maxPopupHeight: CGFloat = 520
    /// Gap between the menu bar and the top of the popup.
    private let topGap: CGFloat = 6
    /// Keep this far clear of every visible screen edge.
    private let screenInset: CGFloat = 8

    init(statusItem: NSStatusItem) {
        self.statusItem = statusItem
        super.init()
    }

    var isShown: Bool { panel?.isVisible ?? false }

    func show() {
        if isShown && !isNotchPresentation {
            dismiss()
        } else {
            if isShown { dismiss(animated: false) }
            present()
        }
    }

    func toggleNotchMatch(_ match: Match) {
        guard let screen = NotchScoreController.shared.screenForDetails else {
            showMatch(match)
            return
        }
        if isShown && isNotchPresentation {
            if detailMatch?.matchID == match.matchID { dismiss() }
            else { openDetail(match) }
            return
        }
        if isShown { dismiss(animated: false) }
        present(notchScreen: screen, match: match)
    }

    func dismissNotchIfNeeded() {
        if isShown && isNotchPresentation { dismiss(animated: false) }
    }

    func update(matches: [Match]) {
        let previous = self.matches
        self.matches = matches
        hasLoaded = true
        syncSelectionToAvailable()

        // Warm logos for every team now visible, off the main thread, the moment
        // a scoreboard lands — so opening the popup paints real artwork instantly.
        LogoProvider.shared.prefetch(visibleMatches)

        if shouldFlash(previous: previous, next: matches) {
            triggerFlash()
            // Popup closed → the in-popup green flash isn't visible, so give an
            // ambient goal cue at the menu bar instead. Gated on the same opt-in
            // as goal notifications so "no goal noise" stays one switch.
            if !isShown, UserPreferencesManager.shared.notifyGoals {
                goalFeedback()
            }
        }

        refreshOpenDetail(with: matches)
        loadEmptyStandingsIfNeeded()
        refreshVisibleLeagueTable()
    }

    // MARK: - Empty-state standings

    /// The league whose table the empty state should show: the active filter, or
    /// the only enabled league when there's no filter. Nil in a multi-league "All"
    /// scope (no single table to pick — the popup keeps its league suggestions).
    var emptyStandingsLeague: LeagueDefinition? {
        if let id = selectedLeagueID { return LeagueCatalog.byID(id) }
        let visible = UserPreferencesManager.shared.activeLeagues
        return visible.count == 1 ? visible.first : nil
    }

    /// Fetches the scoped league's standings the first time an off-day empty state
    /// appears for it. No-ops when there are games, no single league is in scope,
    /// or the table is already loaded. Resets when the scope leaves that league.
    func loadEmptyStandingsIfNeeded() {
        guard hasLoaded, currentMatches.isEmpty, let league = emptyStandingsLeague else {
            emptyStandings = []
            standingsLoadedFor = nil
            return
        }
        guard standingsLoadedFor != league.id else { return }
        standingsLoadedFor = league.id
        Task {
            let rows = await APIService.shared.fetchStandings(for: league)
            // Drop the result if the user changed scope while it was in flight.
            if emptyStandingsLeague?.id == league.id { emptyStandings = rows }
        }
    }

    /// Keep the popup's league filter pointed at something that still exists
    /// after a refresh or a settings change. Never clobbers a valid user choice
    /// (so the scope and pinned games survive the 25s refresh); only resets the
    /// filter to "All" when the chosen league is no longer enabled.
    private func syncSelectionToAvailable() {
        if let id = selectedLeagueID,
           !UserPreferencesManager.shared.enabledLeagues.contains(id) {
            selectedLeagueID = nil
        }
    }

    var visibleMatches: [Match] {
        let visible = UserPreferencesManager.shared.enabledLeagues
        return matches.filter { visible.contains($0.league) }
    }

    /// Matches in the popup's current navigation scope: the selected sport, and
    /// if a league is selected, narrowed to that league. Every visible view
    /// (hero, list, empty state) derives from this so a tab tap actually changes
    /// what's shown.
    var currentMatches: [Match] {
        guard let leagueID = selectedLeagueID else { return visibleMatches }
        return visibleMatches.filter { $0.league == leagueID }
    }

    /// True while the user is searching — the scoreboard switches to a flat
    /// result list.
    var isSearching: Bool {
        !searchQuery.trimmingCharacters(in: .whitespaces).isEmpty
    }

    /// Visible matches matching the query by team name or league name, in
    /// relevance order. Searches across every enabled league regardless of the
    /// league filter, so "find my team" works without first scoping the list.
    var searchResults: [Match] {
        let q = searchQuery.trimmingCharacters(in: .whitespaces)
        guard !q.isEmpty else { return [] }
        let hits = visibleMatches.filter { m in
            m.homeTeam.localizedCaseInsensitiveContains(q)
                || m.awayTeam.localizedCaseInsensitiveContains(q)
                || (LeagueCatalog.byID(m.league)?.displayName.localizedCaseInsensitiveContains(q) ?? false)
        }
        return MatchFocus.ranked(hits, followedTeams: UserPreferencesManager.shared.followedTeams,
                                 affinity: UserPreferencesManager.shared.interestScores)
    }

    /// Sets the league filter (`nil` = all leagues across sports). Drops a
    /// manual focus pin that the new scope would hide, so the hero can't keep
    /// showing an out-of-scope game.
    func selectLeague(_ leagueID: String?) {
        selectedLeagueID = leagueID
        let prefs = UserPreferencesManager.shared
        if let leagueID, let pinnedID = prefs.manualFocusMatchID,
           !matches.contains(where: { $0.matchID == pinnedID && $0.league == leagueID }) {
            prefs.manualFocusMatchID = nil
            prefs.autoFocusEnabled = true
        }
        onFocusChanged?()
        loadEmptyStandingsIfNeeded()
    }

    /// Smart Focus pick for the popup's hero card: the most relevant match in
    /// the current scope (selected sport/league). When Auto Focus is off and the
    /// user pinned a game *that's in scope*, that pinned match wins. No
    /// cross-sport fallback — an empty scope shows the honest empty state.
    var focusMatch: Match? {
        let prefs = UserPreferencesManager.shared
        let scope = currentMatches
        if let selected = MatchBoard.shared.selectedMatch,
           let inScope = scope.first(where: { $0.matchID == selected.matchID }) { return inScope }
        if !prefs.autoFocusEnabled,
           let pinnedID = prefs.manualFocusMatchID,
           let pinned = scope.first(where: { $0.matchID == pinnedID }) {
            return pinned
        }
        return MatchFocus.primary(scope, followedTeams: prefs.followedTeams, affinity: prefs.interestScores)
    }

    /// Pins `match` as the manual focus and turns Auto Focus off so the choice
    /// sticks. Moves the popup scope to that match's sport/league so the hero and
    /// list both reflect it.
    func selectManualFocus(_ match: Match) {
        MatchBoard.shared.pin(match)
        SBNotchPinQuickActions.choose(match)
        if let id = selectedLeagueID, id != match.league { selectedLeagueID = nil }
        objectWillChange.send()
        onFocusChanged?()
    }

    func showMatch(_ match: Match) {
        if isShown { openDetail(match) }
        else { present(match: match) }
    }

    /// Current-scope matches in relevance order, for the popup's game list.
    var rankedCurrentMatches: [Match] {
        let prefs = UserPreferencesManager.shared
        return MatchFocus.ranked(currentMatches, followedTeams: prefs.followedTeams, affinity: prefs.interestScores)
    }

    /// Current-scope *non-live* games grouped by league for the ESPN-style browse
    /// list: each league's games ordered Upcoming (soonest) → Final (most recent),
    /// leagues in catalog order. Live games are deliberately excluded — they're
    /// promoted into one flat cross-league Live section above this (live-first).
    /// The popup uses this only when more than one league is in view.
    var leagueGroups: [(league: LeagueDefinition, matches: [Match])] {
        let order = UserPreferencesManager.shared.activeLeagues.map(\.id)
        return Dictionary(grouping: currentMatches.filter { !$0.isLive }, by: \.league)
            .compactMap { id, games -> (league: LeagueDefinition, matches: [Match])? in
                guard let league = LeagueCatalog.byID(id) else { return nil }
                let upcoming = games.filter { !$0.isFinal }
                    .sorted { ($0.kickoff ?? .distantFuture) < ($1.kickoff ?? .distantFuture) }
                let finals = games.filter(\.isFinal)
                    .sorted { ($0.kickoff ?? .distantPast) > ($1.kickoff ?? .distantPast) }
                return (league, upcoming + finals)
            }
            .sorted { a, b in
                (order.firstIndex(of: a.league.id) ?? .max)
              < (order.firstIndex(of: b.league.id) ?? .max)
            }
    }

    // MARK: - ESPN-style sections

    /// Live games in current scope, in relevance order (followed team / close /
    /// overtime first). Top section of the scoreboard.
    var liveMatches: [Match] {
        rankedCurrentMatches.filter(\.isLive)
    }

    /// Not-yet-started games in current scope, soonest kickoff first — so the
    /// next game to watch is at the top of the Upcoming section. Games without a
    /// kickoff time sort last.
    var upcomingMatches: [Match] {
        currentMatches
            .filter { !$0.isLive && !$0.isFinal }
            .sorted { ($0.kickoff ?? .distantFuture) < ($1.kickoff ?? .distantFuture) }
    }

    /// Finished games in current scope, most recent first — yesterday's/this
    /// morning's results, the way ESPN lists finals.
    var finalMatches: [Match] {
        currentMatches
            .filter(\.isFinal)
            .sorted { ($0.kickoff ?? .distantPast) > ($1.kickoff ?? .distantPast) }
    }

    func openSettings() {
        dismiss()
        onOpenSettings?()
    }

    /// Leagues that aren't enabled — what the empty state offers when the
    /// user's own leagues have nothing on. One league per sport (the catalog's
    /// top pick) so the suggestion stays short.
    var suggestedInSeasonLeagues: [LeagueDefinition] {
        let enabled = UserPreferencesManager.shared.enabledLeagues
        var seenSport = Set<Sport>()
        return LeagueCatalog.all.filter { league in
            guard !enabled.contains(league.id),
                  seenSport.insert(league.sport).inserted else { return false }
            return true
        }
    }

    /// Enables `league` from the empty-state suggestion, points the popup at it,
    /// and kicks an immediate refresh so games appear without a settings detour.
    func enableSuggestedLeague(_ league: LeagueDefinition) {
        UserPreferencesManager.shared.toggleLeague(league.id)
        selectedLeagueID = league.id
        objectWillChange.send()
        onFocusChanged?()
        onRefresh?()
    }

    // MARK: - Detail drill-down

    /// The game shown in the menu bar right now: the most relevant of all visible
    /// matches, with a manual pin floated to the front (mirrors AppDelegate's
    /// menu-bar pick). Drives the jump-straight-to-detail behaviour on open.
    // Set by AppDelegate from the same selection used by menu bar and notch.
    var menuBarSelection: Match?

    var menuBarMatch: Match? {
        if let selection = menuBarSelection {
            return matches.first(where: { $0.matchID == selection.matchID }) ?? selection
        }
        let prefs = UserPreferencesManager.shared
        let ranked = MatchFocus.ranked(
            visibleMatches, followedTeams: prefs.followedTeams, affinity: prefs.interestScores
        )
        // An explicit, still-relevant pin (live or upcoming) wins outright — even
        // when it hasn't kicked off — so a click lands on the game the user chose,
        // not on whatever else happens to be live. A finished pin is ignored (it
        // gets retired on the next poll) so it can't freeze the menu bar.
        if !prefs.autoFocusEnabled, let pinnedID = prefs.manualFocusMatchID,
           let pinned = ranked.first(where: { $0.matchID == pinnedID }), !pinned.isFinal {
            return pinned
        }
        return ranked.first { $0.isLive || $0.isFinal } ?? ranked.first
    }

    /// True when a game's detail can be shown: a match with an event id, once it's
    /// live or final — the soccer goal/card timeline.
    func hasDetail(_ match: Match) -> Bool {
        match.espnEventID != nil && (
            match.espnEventID?.hasPrefix("oldb:") == true
                || match.hasReportedScore || match.hasUnconfirmedStatus
        )
    }

    /// Opens the timeline detail for `match` and kicks off its fetch. Records the
    /// open as an interest signal so Smart Focus learns which games you drill into.
    func openDetail(_ match: Match) {
        hsvFanHome = false
        UserPreferencesManager.shared.recordInterest(in: match)
        closeTeamPage()
        measuredPopupHeight = 0
        minimumSceneHeight = 360
        detailMatch = match
        detailData = nil
        loadDetail()
        scheduleFit()
    }

    /// Re-fit the panel to the active scene after a navigation. SwiftUI needs a
    /// runloop tick to lay the new scene out, so defer one hop; `fitToContent`
    /// no-ops when the panel isn't up yet (e.g. these are called during `present()`
    /// before the panel exists).
    func unifiedViewChanged() {
        objectWillChange.send()
        measuredPopupHeight = 0
        minimumSceneHeight = 360
        scheduleFit()
    }
    func refreshUnifiedDetail() {
        guard !HSVFanCenter.shared.spoiler, detailMatch != nil else { return }
        loadDetail()
    }
    private func scheduleFit() {
        DispatchQueue.main.async { [weak self] in self?.fitToContent() }
    }

    // MARK: - Team page

    /// Whether `match`'s side has a team page available — needs the team's ESPN id
    /// (older cached matches lack it).
    func hasTeamPage(_ match: Match, home: Bool) -> Bool {
        (home ? match.homeTeamID : match.awayTeamID) != nil
    }

    /// Opens the team page for one side of `match` (home or away) and fetches it.
    /// Records the open as a strong interest signal.
    func openTeamPage(_ match: Match, home: Bool) {
        guard let teamID = home ? match.homeTeamID : match.awayTeamID else { return }
        UserPreferencesManager.shared.recordInterest(in: match)
        let context = TeamPageContext(
            teamID: teamID,
            teamName: home ? match.homeTeam : match.awayTeam,
            leagueID: match.league,
            sport: match.sport,
            logoURL: home ? match.homeLogo : match.awayLogo
        )
        measuredPopupHeight = 0
        minimumSceneHeight = 360
        teamPage = context
        teamPageData = nil
        teamPageLoading = true
        scheduleFit()
        Task { [weak self] in
            let page = await APIService.shared.fetchTeamPage(
                leagueID: context.leagueID, teamID: context.teamID, teamName: context.teamName
            )
            await MainActor.run {
                guard let self, self.teamPage?.teamID == context.teamID else { return }
                self.teamPageData = page
                self.teamPageLoading = false
            }
        }
    }

    /// Returns from the team page to whatever was underneath (the match detail or
    /// the list).
    func closeTeamPage() {
        measuredPopupHeight = 0
        minimumSceneHeight = 360
        teamPage = nil
        teamPageData = nil
        teamPageLoading = false
        scheduleFit()
    }

    /// Returns to the game list from the detail scene. Also drops any team page
    /// opened above it, so a return to the list never leaves a stale page behind.
    func closeDetail() {
        hsvFanHome = HSVFanCenter.shared.settings.enabled && !competitionQuickBrowse
        measuredPopupHeight = 0
        minimumSceneHeight = 360
        detailMatch = nil
        detailData = nil
        detailLoading = false
        closeTeamPage()
    }

    /// Fetches the current `detailMatch`'s timeline. Shows the spinner only on the
    /// first load (when no data is cached in memory yet); a live re-fetch updates
    /// silently underneath the existing timeline.
    private func loadDetail() {
        guard let match = detailMatch else { return }
        detailLoading = detailData == nil
        Task { [weak self] in
            let detail = await APIService.shared.fetchMatchDetail(for: match)
            await MainActor.run {
                guard let self, self.detailMatch?.matchID == match.matchID else { return }
                if let detail { self.detailData = detail }
                self.detailLoading = false
            }
        }
    }

    /// On each poll, keep an open detail scene's header score fresh and re-fetch
    /// the timeline while the game is live. Closes the scene if the game drops out
    /// of the feed entirely.
    private func refreshOpenDetail(with matches: [Match]) {
        guard let current = detailMatch else { return }
        guard let fresh = matches.first(where: { $0.matchID == current.matchID }) else {
            return // keep the last snapshot; don't blank a game mid-view
        }
        detailMatch = fresh
        if isShown { loadDetail() }
    }

    /// Quick action: force an immediate refresh, briefly spinning the glyph.
    func refresh() {
        guard !isRefreshing else { return }
        isRefreshing = true
        onRefresh?()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) { [weak self] in
            self?.isRefreshing = false
        }
    }

    /// Quick action: trigger an update check.
    func checkForUpdates() {
        onCheckForUpdates?()
    }

    func quitApp() {
        NSApp.terminate(nil)
    }

    // MARK: - Presentation

    private func availablePopupHeight(for target: NSScreen? = nil) -> CGFloat {
        if let target {
            let top = min(target.frame.maxY - target.safeAreaInsets.top, target.visibleFrame.maxY)
            let bottom = max(target.frame.minY, target.visibleFrame.minY) + screenInset
            return max(0, top - bottom)
        }
        guard let button = statusItem.button, let window = button.window,
              let screen = window.screen ?? NSScreen.main else { return 0 }
        let buttonRect = window.convertToScreen(button.convert(button.bounds, to: nil))
        let top = min(buttonRect.minY - topGap, screen.visibleFrame.maxY)
        return max(0, top - screen.visibleFrame.minY - screenInset)
    }

    private var savedPopupHeight: CGFloat? {
        PopupVerticalSizing.savedHeight(UserDefaults.standard.double(forKey:
            PopupVerticalSizing.storageKey(notch: isNotchPresentation)))
    }
    private func updateViewport(panelHeight: CGFloat, manual: Bool) {
        if manualHeightActive != manual { manualHeightActive = manual }
        let height = PopupVerticalSizing.viewport(panelHeight: panelHeight)
        if abs(popupViewportHeight - height) >= 0.5 { popupViewportHeight = height }
    }
    private func beginVerticalResize() -> Bool {
        guard let panel, panel.isVisible, !revealingNotch else { return false }
        resizeStartFrame = panel.frame
        resizingVertically = true
        updateViewport(panelHeight: panel.frame.height, manual: true)
        return true
    }
    private func resizeVertically(downwardDelta: CGFloat) {
        guard resizingVertically, let start = resizeStartFrame, let panel else { return }
        let available = heightAvailableForContent()
        let frame = PopupVerticalSizing.resizedFrame(start: start, downwardDelta: max(start.height + downwardDelta, minimumSceneHeight) - start.height, available: available)
        guard frame.height > 0 else { return }
        updateViewport(panelHeight: frame.height, manual: true)
        panel.setFrame(frame, display: true)
        panel.contentView?.layoutSubtreeIfNeeded()
    }
    private func endVerticalResize() {
        guard resizingVertically else { return }
        if let panel {
            UserDefaults.standard.set(Double(panel.frame.height), forKey:
                PopupVerticalSizing.storageKey(notch: isNotchPresentation))
        }
        resizingVertically = false
        resizeStartFrame = nil
        fitToContent()
    }
    private func stepVerticalResize(_ delta: CGFloat) -> Bool {
        guard beginVerticalResize() else { return false }
        resizeVertically(downwardDelta: delta)
        endVerticalResize()
        return true
    }
    private func resetVerticalResize() {
        resizingVertically = false
        resizeStartFrame = nil
        UserDefaults.standard.removeObject(forKey: PopupVerticalSizing.storageKey(notch: isNotchPresentation))
        updateViewport(panelHeight: 520, manual: false)
        scheduleFit()
    }

    private func notchFrame(size: NSSize, screen: NSScreen) -> NSRect? {
        let center: CGFloat
        if let left = screen.auxiliaryTopLeftArea, let right = screen.auxiliaryTopRightArea {
            center = (left.maxX + right.minX) / 2
        } else {
            center = screen.frame.midX
        }
        return NotchDropdownLayout.frame(screen: screen.frame, visible: screen.visibleFrame,
            topInset: screen.safeAreaInsets.top, centerX: center, preferredSize: size, maximumHeight: availablePopupHeight(for: screen))
    }

    private func present(notchScreen: NSScreen? = nil, match explicitMatch: Match? = nil) {
        let button = statusItem.button
        let buttonWindow = button?.window
        guard notchScreen != nil || buttonWindow != nil else { return }
        closingPanel?.orderOut(nil)
        closingPanel = nil
        measuredPopupHeight = 0
        minimumSceneHeight = 360
        self.notchScreen = notchScreen
        isNotchPresentation = notchScreen != nil
        resizingVertically = false
        resizeStartFrame = nil
        let available = availablePopupHeight(for: notchScreen)
        guard available >= 120 else { return }
        let saved = savedPopupHeight
        let initialHeight = PopupVerticalSizing.clampedHeight(saved ?? 520, available: available)
        updateViewport(panelHeight: initialHeight, manual: saved != nil)
        var width = notchScreen == nil ? popupWidth : CGFloat(580)
        if let notchScreen {
            guard let frame = notchFrame(size: NSSize(width: width, height: initialHeight), screen: notchScreen) else { return }
            width = frame.width
        }
        presentationWidth = width
        if let explicitMatch { openDetail(explicitMatch) }
        else { closeDetail() }

        hsvFanHome = HSVFanCenter.shared.settings.enabled && (explicitMatch == nil || notchScreen != nil)
        HSVFanCenter.shared.beginVisit()
        let hosting = NSHostingView(rootView: StatsPopupView(controller: self))
        hosting.wantsLayer = true
        if isNotchPresentation { hosting.appearance = NSAppearance(named: .darkAqua) }
        hosting.sizingOptions = []
        hosting.setFrameSize(NSSize(width: width, height: PopupVerticalSizing.viewport(panelHeight: initialHeight)))
        hosting.layoutSubtreeIfNeeded()
        self.hosting = hosting
        let natural = max(hosting.fittingSize.height, 1)
        let height = saved.map { PopupVerticalSizing.clampedHeight($0, available: available) }
            ?? PopupVerticalSizing.automaticHeight(natural: natural, available: available)
        let frame: NSRect
        if let notchScreen {
            guard let result = notchFrame(size: NSSize(width: width, height: height), screen: notchScreen) else {
                self.hosting = nil; return
            }
            frame = result
        } else {
            guard let button, let buttonWindow else { self.hosting = nil; return }
            frame = popupFrame(size: NSSize(width: width, height: height), button: button, buttonWindow: buttonWindow)
        }
        let scroll = NSScrollView(frame: NSRect(origin: .zero,
            size: NSSize(width: width, height: PopupVerticalSizing.viewport(panelHeight: frame.height))))
        scroll.contentView = TopAnchoredClipView()
        scroll.documentView = hosting
        scroll.hasVerticalScroller = false
        scroll.drawsBackground = false
        scroll.contentView.drawsBackground = false
        scroll.automaticallyAdjustsContentInsets = false
        scroll.scrollerStyle = .overlay
        scroll.wantsLayer = true
        if isNotchPresentation {
            scroll.backgroundColor = .black
            scroll.appearance = NSAppearance(named: .darkAqua)
        }
        self.scroll = scroll
        let container = PopupResizeContainer(scroll: scroll, frame: NSRect(origin: .zero, size: frame.size),
            notch: isNotchPresentation,
            onBegin: { [weak self] in self?.beginVerticalResize() ?? false },
            onDrag: { [weak self] delta in self?.resizeVertically(downwardDelta: delta) },
            onEnd: { [weak self] in self?.endVerticalResize() },
            onReset: { [weak self] in self?.resetVerticalResize() },
            onStep: { [weak self] delta in self?.stepVerticalResize(delta) ?? false })
        let panel = KeyablePanel(contentRect: NSRect(origin: .zero, size: frame.size),
            styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.isReleasedWhenClosed = false
        panel.level = .statusBar
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient]
        panel.hidesOnDeactivate = false
        panel.animationBehavior = .none
        if isNotchPresentation { panel.appearance = NSAppearance(named: .darkAqua) }
        panel.contentView = container
        panel.setFrame(frame, display: false)
        self.panel = panel
        let reduced = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        revealingNotch = isNotchPresentation && !reduced
        if revealingNotch {
            panel.setFrame(NSRect(x: frame.minX, y: frame.maxY - 2, width: frame.width, height: 2), display: false)
        }
        panel.alphaValue = isNotchPresentation || reduced ? 1 : 0
        panel.orderFrontRegardless()
        panel.makeKey()
        if revealingNotch {
            NSAnimationContext.runAnimationGroup { context in
                context.duration = NotchDropdownLayout.animationDuration(reduceMotion: false)
                context.timingFunction = CAMediaTimingFunction(name: .easeOut)
                panel.animator().setFrame(frame, display: true)
            } completionHandler: { [weak self] in
                MainActor.assumeIsolated {
                    guard let self, self.panel === panel else { return }
                    self.revealingNotch = false
                    self.fitToContent()
                }
            }
        } else if !isNotchPresentation && !reduced {
            let scale = CABasicAnimation(keyPath: "transform.scale")
            scale.fromValue = 0.98; scale.toValue = 1
            scale.duration = 0.2
            scale.timingFunction = CAMediaTimingFunction(name: .easeOut)
            container.layer?.add(scale, forKey: "present")
            NSAnimationContext.runAnimationGroup { context in
                context.duration = 0.2
                panel.animator().alphaValue = 1
            }
        }
        hosting.postsFrameChangedNotifications = false
        liveTableTimer?.invalidate()
        liveTableTimer = Timer.scheduledTimer(withTimeInterval: 60, repeats: true) { [weak self] _ in
            Task { @MainActor in
                guard let self, self.isShown else { return }
                self.onRefresh?()
                self.refreshVisibleLeagueTable()
            }
        }
        refreshVisibleLeagueTable()
        installMonitors()
    }

    /// Resize the open panel to fit the hosting view's current content height,
    /// keeping the top edge anchored under the menu bar. No-op when unchanged.
    private func fitToContent() {
        guard !fitting, !revealingNotch, !resizingVertically,
              let panel, panel.isVisible else { return }
        fitting = true
        defer { fitting = false }
        let available = heightAvailableForContent()
        guard available >= 120 else { return }
        let saved = savedPopupHeight
        let natural = measuredPopupHeight > 0 ? measuredPopupHeight : 520
        let height = saved.map { PopupVerticalSizing.clampedHeight(max($0, minimumSceneHeight), available: available) }
            ?? min(max(120, natural, minimumSceneHeight), max(PopupVerticalSizing.automaticMaximum, minimumSceneHeight), available)
        updateViewport(panelHeight: height, manual: saved != nil)
        let frame: NSRect
        if isNotchPresentation {
            guard let screen = notchScreen,
                  let result = notchFrame(size: NSSize(width: presentationWidth, height: height), screen: screen) else { return }
            frame = result
        } else {
            guard let button = statusItem.button, let window = button.window else { return }
            frame = popupFrame(size: NSSize(width: popupWidth, height: height), button: button, buttonWindow: window)
        }
        guard abs(panel.frame.height - frame.height) >= 0.5
            || abs(panel.frame.width - frame.width) >= 0.5
            || abs(panel.frame.minX - frame.minX) >= 0.5
            || abs(panel.frame.maxY - frame.maxY) >= 0.5 else {
                panel.contentView?.layoutSubtreeIfNeeded()
                return
            }
        // Direct geometry avoids a second animation racing live drag and SwiftUI layout.
        panel.setFrame(frame, display: true)
        panel.contentView?.layoutSubtreeIfNeeded()
    }

    func dismiss() { dismiss(animated: true) }

    private func dismiss(animated: Bool) {
        HSVFanCenter.shared.endVisit()
        liveTableTimer?.invalidate()
        liveTableTimer = nil
        closingPanel?.orderOut(nil)
        closingPanel = nil
        guard let panel else { return }
        let wasNotch = isNotchPresentation
        self.panel = nil
        revealingNotch = false
        notchScreen = nil
        if let frameObserver { NotificationCenter.default.removeObserver(frameObserver) }
        frameObserver = nil
        hosting = nil
        scroll = nil
        resizingVertically = false
        resizeStartFrame = nil
        removeMonitors()
        guard animated && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion else {
            panel.orderOut(nil)
            return
        }
        closingPanel = panel
        if wasNotch {
            let target = NSRect(x: panel.frame.minX, y: panel.frame.maxY - 2,
                                width: panel.frame.width, height: 2)
            NSAnimationContext.runAnimationGroup { context in
                context.duration = 0.18
                context.timingFunction = CAMediaTimingFunction(name: .easeIn)
                panel.animator().setFrame(target, display: true)
                panel.animator().alphaValue = 0
            } completionHandler: { [weak self] in
                MainActor.assumeIsolated {
                    panel.orderOut(nil)
                    if self?.closingPanel === panel { self?.closingPanel = nil }
                }
            }
        } else {
            let layer = panel.contentView?.layer
            let scale = CABasicAnimation(keyPath: "transform.scale")
            scale.fromValue = 1; scale.toValue = 0.98
            scale.duration = 0.15
            scale.timingFunction = CAMediaTimingFunction(name: .easeIn)
            layer?.add(scale, forKey: "dismiss")
            layer?.transform = CATransform3DMakeScale(0.98, 0.98, 1)
            NSAnimationContext.runAnimationGroup { context in
                context.duration = 0.15
                panel.animator().alphaValue = 0
            } completionHandler: { [weak self] in
                MainActor.assumeIsolated {
                    panel.orderOut(nil)
                    if self?.closingPanel === panel { self?.closingPanel = nil }
                }
            }
        }
    }

    /// Frame for the popup: centered under the status item, just below the menu
    /// bar, fully clamped to the host screen's visible bounds (which already
    /// excludes the menu bar — and the notch region — and the Dock).
    private func popupFrame(size: NSSize, button: NSStatusBarButton, buttonWindow: NSWindow) -> NSRect {
        let buttonInScreen = buttonWindow.convertToScreen(button.convert(button.bounds, to: nil))
        let screen = buttonWindow.screen ?? NSScreen.main ?? NSScreen.screens[0]
        let visible = screen.visibleFrame

        // Horizontal: center under the button, clamp inside the screen.
        var x = buttonInScreen.midX - size.width / 2
        x = min(max(x, visible.minX + screenInset), visible.maxX - size.width - screenInset)

        // Vertical: hang from just under the button, clamp to the visible area.
        var top = min(buttonInScreen.minY - topGap, visible.maxY)
        var y = top - size.height
        if y < visible.minY + screenInset {
            y = visible.minY + screenInset
            top = y + size.height
        }
        if top > visible.maxY {
            y = visible.maxY - size.height
        }

        return NSRect(x: x, y: y, width: size.width, height: size.height)
    }

    // MARK: - Transient behavior

    private func installMonitors() {
        let workspace = NSWorkspace.shared.notificationCenter
        for (center, name) in [
            (NotificationCenter.default, NSApplication.didChangeScreenParametersNotification),
            (workspace, NSWorkspace.screensDidSleepNotification),
            (workspace, NSWorkspace.activeSpaceDidChangeNotification)
        ] {
            let observer = center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.dismissNotchIfNeeded() }
            }
            lifecycleObservers.append((center, observer))
        }
        // Clicks in other apps dismiss the popup.
        globalMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
            MainActor.assumeIsolated { self?.dismiss() }
        }
        // Clicks inside this app dismiss too — except on the status item itself,
        // whose action handler toggles, and except inside the popup. Esc closes.
        localMonitor = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown, .keyDown]) { [weak self] event in
            var consumed = false
            MainActor.assumeIsolated {
                guard let self else { return }
                if event.type == .keyDown {
                    if event.keyCode == 53 && event.window == self.panel { consumed = true; self.dismiss() }
                    return
                }
                let buttonWindow = self.statusItem.button?.window
                // Notch mouse-down must reach its mouse-up action: otherwise
                // a second click would dismiss first, then immediately reopen.
                let notchClick = NotchScoreController.shared.owns(window: event.window)
                if event.window != self.panel && event.window != buttonWindow && !notchClick {
                    self.dismiss()
                }
            }
            return consumed ? nil : event
        }
    }

    private func removeMonitors() {
        for (center, observer) in lifecycleObservers { center.removeObserver(observer) }
        lifecycleObservers.removeAll()
        if let globalMonitor { NSEvent.removeMonitor(globalMonitor) }
        if let localMonitor { NSEvent.removeMonitor(localMonitor) }
        globalMonitor = nil
        localMonitor = nil
    }

    /// Flash only when the *hero* game (the one shown big in the popup) changes
    /// score or state — not any game in the feed. Matched by `matchID` so a
    /// re-ranking between refreshes can't masquerade as a score change.
    private func shouldFlash(previous: [Match], next: [Match]) -> Bool {
        guard !HSVFanCenter.shared.spoiler else { return false }
        guard let hero = focusMatch,
              let old = previous.first(where: { $0.matchID == hero.matchID }) else {
            return false
        }
        return old.homeScore != hero.homeScore
            || old.awayScore != hero.awayScore
            || old.status != hero.status
    }

    private func triggerFlash() {
        flash = true

        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
            self.flash = false
        }
    }

    /// Goal moment when the popup is closed: a short system sound, a trackpad
    /// haptic tap, and a ~1s green tint on the menu-bar glyph. All three are
    /// no-ops where unsupported (no force-touch trackpad, sound muted), so no
    /// capability checks needed.
    private func goalFeedback() {
        guard !HSVFanCenter.shared.spoiler else { return }
        NSSound(named: "Glass")?.play()
        NSHapticFeedbackManager.defaultPerformer.perform(.generic, performanceTime: .now)
        // ponytail: one shared goal green, not the scoring team's brand color —
        // teams don't carry a color yet. Swap to per-team when Team gains one.
        guard let button = statusItem.button else { return }
        button.contentTintColor = .systemGreen
        DispatchQueue.main.asyncAfter(deadline: .now() + 1) { [weak button] in
            button?.contentTintColor = nil
        }
    }
}
