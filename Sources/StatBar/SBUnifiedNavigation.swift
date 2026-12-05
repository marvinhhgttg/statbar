import AppKit
import Combine
import SwiftUI

enum SBUnifiedSheet: String, Identifiable { case notch, data, competitions, clubs; var id: String { rawValue } }
@MainActor
final class SBUnifiedNavigation: ObservableObject {
    static let shared = SBUnifiedNavigation()
    @Published var section: SBUnifiedSection = .home
    @Published var mode: SBUnifiedGamesMode = .pinned
    @Published var search = ""
    @Published var gameDay: Date? = nil
    @Published private(set) var dayReference = Date()
    private var dayZone = TimeZone.current.identifier
    var selectedGameDay: Date { gameDay ?? dayReference }
    func updateDayBoundary() {
        let now = Date()
        let zone = TimeZone.current.identifier
        if zone != dayZone || !Calendar.current.isDate(dayReference, inSameDayAs: now) { dayZone = zone; dayReference = now }
    }
    func selectGameDay(_ date: Date?) {
        clearRound(); dayReference = Date(); gameDay = date; period = .today
    }
    func todayAcrossCompetitions() {
        games(nil, mode: .all); search = ""; dayReference = Date(); gameDay = nil; period = .today
    }
    @Published var tableLeagueID = "ger.1"
    @Published var round: Int?
    @Published var roundLeague: HSVSimLeague?
    @Published var sheet: SBUnifiedSheet?
    @Published private var periods: [String:SBUnifiedPeriod] = [:]
    private var periodKey: String { mode.rawValue + "|" + (SBCompetitionFilters.shared.pinLeagueID ?? "all") }
    var period: SBUnifiedPeriod {
        get { periods[periodKey] ?? (mode == .all && SBPokalLogic.isCup(SBCompetitionFilters.shared.pinLeagueID ?? "") ? .all : SBUnifiedLogic.defaultPeriod(mode)) }
        set { periods[periodKey] = newValue }
    }
    var signature: String {
        [section.rawValue,mode.rawValue,period.rawValue,search,tableLeagueID,
         SBCompetitionFilters.shared.pinLeagueID ?? "all",round.map(String.init) ?? "all",
         gameDay.map { String($0.timeIntervalSince1970) } ?? "today",
         String(Calendar.current.startOfDay(for: dayReference).timeIntervalSince1970)].joined(separator: "|")
    }
    func showRound(_ league: HSVSimLeague, round: Int) {
        guard !HSVFanCenter.shared.spoiler else { return }
        self.round = round; roundLeague = league
        SBCompetitionFilters.shared.pinLeagueID = league.rawValue
        mode = .all; section = .games
    }
    func clearRound() { round = nil; roundLeague = nil }
    func games(_ leagueID: String?, mode: SBUnifiedGamesMode = .all) {
        clearRound(); SBCompetitionFilters.shared.pinLeagueID = leagueID
        self.mode = mode; section = .games
    }
}
@MainActor
final class SBUnifiedGamesStore: ObservableObject {
    static let shared = SBUnifiedGamesStore()
    @Published private(set) var seasons: [String:[Match]] = [:]
    @Published private(set) var loading: Set<String> = []
    private var revision = 0
    private var jobs: [String:Task<[Match],Never>] = [:]
    private var subscription: AnyCancellable?
    init() {
        subscription = MatchBoard.shared.$matches.sink { [weak self] games in
            guard let self else { return }; self.revision += 1
            for league in Set(games.map(\.league)) where self.seasons[league] != nil {
                self.seasons[league] = SBUnifiedLogic.merged(self.seasons[league] ?? [], updates: games.filter { $0.league == league })
            }
        }
    }
    func load(_ ids: [String]) async {
        for id in ids where UserPreferencesManager.shared.enabledLeagues.contains(id) {
            if Task.isCancelled { return }
            if let job = jobs[id] { _ = await job.value; continue }
            loading.insert(id); let before = revision
            let job = Task { await OpenLigaDBProvider.shared.seasonMatches(leagueID: id) }
            jobs[id] = job
            let games = await job.value
            seasons[id] = before == revision ? games : SBUnifiedLogic.merged(games, updates: MatchBoard.shared.matches.filter { $0.league == id })
            jobs[id] = nil; loading.remove(id)
        }
        MatchBoard.shared.healthRefresh()
    }
    func games(_ ids: [String]) -> [Match] {
        ids.flatMap { id in seasons[id] ?? MatchBoard.shared.matches.filter { $0.league == id } }
    }
}

// Build 14: pinning is explicit opt-in again; the legacy stuck-on flag is not migrated.
enum SBUnifiedWindowPinPolicy {
    static let key = "StatBar.UnifiedWindow.StayInFront.v3"
    static func isPinned(in defaults: UserDefaults = .standard) -> Bool { defaults.bool(forKey: key) }
}

@MainActor
final class SBUnifiedWindow: NSObject, NSWindowDelegate {
    static let shared = SBUnifiedWindow()
    private var window: NSWindow?
    var isVisible: Bool { window?.isVisible ?? false }
    func show(section: SBUnifiedSection? = nil, mode: SBUnifiedGamesMode? = nil, leagueID: String? = nil) {
        guard let controller = AppDelegate.unifiedPopupController else { return }
        AppDelegate.dismissTransientInterface()
        let nav = SBUnifiedNavigation.shared
        if let section { controller.closeDetail(); nav.section = section }
        if let mode { nav.mode = mode; nav.clearRound() }
        if let leagueID, nav.section == .tables { nav.tableLeagueID = SBUnifiedLogic.tableLeague(leagueID) }
        else if let leagueID { SBCompetitionFilters.shared.pinLeagueID = leagueID }
        if window == nil {
            let host = NSHostingController(rootView: SBUnifiedRoot(controller: controller, compact: false).matchdayScreen())
            let window = NSWindow(contentViewController: host)
            window.title = "StatBar – Mein Spieltag"
            window.styleMask = [.titled,.closable,.miniaturizable,.resizable]
            window.isReleasedWhenClosed = false; window.delegate = self
            window.setContentSize(NSSize(width: 1040,height: 800)); window.minSize = NSSize(width: 740,height: 540)
            window.center(); window.setFrameAutosaveName("StatBar.UnifiedWindow.v1"); self.window = window
        }
        setPinned(SBUnifiedWindowPinPolicy.isPinned())
        HSVFanCenter.shared.start(); HSVFanCenter.shared.beginVisit("window")
        NSApp.activate(ignoringOtherApps: true); window?.makeKeyAndOrderFront(nil)
    }
    func present(_ sheet: SBUnifiedSheet) { show(); SBUnifiedNavigation.shared.sheet = sheet }
    func setPinned(_ value: Bool) {
        let defaults = UserDefaults.standard
        if defaults.bool(forKey: SBUnifiedWindowPinPolicy.key) != value {
            defaults.set(value, forKey: SBUnifiedWindowPinPolicy.key)
        }
        window?.level = value ? .floating : .normal
    }
    func windowWillClose(_ notification: Notification) { HSVFanCenter.shared.endVisit("window") }
}
