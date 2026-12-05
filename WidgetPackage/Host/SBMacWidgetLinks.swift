import AppKit
import Foundation
import Combine
import WidgetKit

extension AppDelegate {
    @objc func application(_ application: NSApplication, open urls: [URL]) {
        guard let url = urls.first, let route = SBWRoute(url) else { return }
        SBMacWidgetLinks.open(route)
    }
}
@MainActor
enum SBMacWidgetLinks {
    private static var pending: Task<Void, Never>?
    static func open(_ route: SBWRoute) {
        pending?.cancel()
        pending = Task { @MainActor in
            do {
                for _ in 0..<80 {
                    if AppDelegate.unifiedPopupController != nil { break }
                    try await Task.sleep(for: .milliseconds(100))
                }
                try Task.checkCancellation()
                guard AppDelegate.unifiedPopupController != nil else {
                    notice("StatBar wird noch gestartet. Bitte Widget erneut öffnen."); return
                }
                guard !HSVFanCenter.shared.spoiler else {
                    SBUnifiedWindow.shared.show()
                    notice("Der Spoilerschutz der Mac-App ist aktiv. Er wird durch Widget-Klicks nicht aufgehoben."); return
                }
                switch route {
                case let .hsvCheck(season, _):
                    guard season == OpenLigaDBProvider.season() else {
                        notice("Der gespeicherte Spieltagscheck gehört zu einer anderen Saison. Bitte das Widget aktualisieren."); return
                    }
                    HSVAnalysisWindow.shared.show()
                case let .table(league, season):
                    guard season == OpenLigaDBProvider.season() else {
                        notice("Das Widget zeigt Saison \(season)/\(season + 1). Die Mac-Tabellenansicht unterstützt aktuell nur \(OpenLigaDBProvider.season())/\(OpenLigaDBProvider.season() + 1). Es wurde keine andere Saison geöffnet."); return
                    }
                    SBUnifiedWindow.shared.show(section: .tables, leagueID: league.hostID)
                case let .today(league):
                    SBUnifiedNavigation.shared.todayAcrossCompetitions()
                    if let league { SBCompetitionFilters.shared.pinLeagueID = league.hostID }
                    SBUnifiedWindow.shared.show(section: .games)
                case let .match(key):
                    let snapshot = try await SBWClient.shared.match(key)
                    try Task.checkCancellation()
                    guard !HSVFanCenter.shared.spoiler else { return }
                    let game = snapshot.value, score = game.score(at: snapshot.fetchedAt)
                    let future = game.kickoff.map { $0 > Date() } ?? false
                    let status = game.confirmedFinal(at: snapshot.fetchedAt) ? "final" : (score != nil ? "reported" : (future ? "pre" : "unknown"))
                    var detail = game.status(at: snapshot.fetchedAt) + " · OpenLigaDB (ODbL)"
                    if let update = game.lastUpdateDateTime { detail += " · Quellenstand: " + update }
                    if snapshot.stale || snapshot.isOld { detail += " · Abruf fehlgeschlagen/veraltet, gespeicherte Daten" }
                    let match = Match(sport: .soccer, league: key.league.hostID,
                        homeTeam: game.team1.teamName, awayTeam: game.team2.teamName,
                        homeScore: score?.home ?? 0, awayScore: score?.away ?? 0,
                        status: status, gameClock: game.confirmedFinal(at: snapshot.fetchedAt) ? "FT" : "Stand offen",
                        detail: detail, homeLogo: nil, awayLogo: nil, kickoff: game.kickoff,
                        gameURL: nil, homeColor: nil, awayColor: nil, espnEventID: "oldb:\(key.matchID)",
                        homeTeamID: String(game.team1.teamId), awayTeamID: String(game.team2.teamId), stage: nil)
                    // Historical match detail reloads in the old host use the current season.
                    // Fail closed rather than show a different season's detail/table.
                    guard key.season == OpenLigaDBProvider.season() else {
                        notice("Die gewählte Partie gehört zur Saison \(key.season). Das Widget behält sie; die aktuelle Mac-Detailansicht kann diese historische Saison nicht verlässlich nachladen."); return
                    }
                    SBUnifiedWindow.shared.show(section: .games, mode: .all, leagueID: key.league.hostID)
                    AppDelegate.unifiedPopupController?.openDetail(match)
                }
            } catch is CancellationError { }
              catch { notice("Widget-Ziel konnte nicht geladen werden. Die Partie und deine Einstellungen bleiben unverändert.") }
        }
    }
    private static func notice(_ message: String) {
        let alert = NSAlert(); alert.messageText = "StatBar · Mac-Widgets"
        alert.informativeText = message; alert.addButton(withTitle: "OK")
        NSApp.activate(ignoringOtherApps: true); alert.runModal()
    }
}


// StatBar HSV widget v1: runs independently of the visible check page.
@MainActor
final class SBWHSVHost {
    static let shared = SBWHSVHost()
    private var loop: Task<Void,Never>?
    private var preferences: AnyCancellable?
    private var active = false
    private var lastProbe = Date.distantPast
    private var lastFetch = Date.distantPast
    private var lastReload = Date.distantPast
    private var lastContent: Data?
    private let store = SBWHSVStore()
    func start() {
        guard loop == nil else { return }
        preferences = SBWHSVPreferencesObservation.observe { [weak self] in
            await self?.tick(policyOnly: true)
        }
        loop = Task { [weak self] in
            while !Task.isCancelled {
                await self?.tick()
                do { try await Task.sleep(for: .seconds(5)) } catch { return }
            }
        }
    }
    private func tick(policyOnly: Bool = false) async {
        let center = HSVFanCenter.shared
        let cachedMen = center.data[.men]
        let boundary = cachedMen.map { center.rank($0) } ?? (center.settings.goal(.men) == .safety ? center.settings.boundary(.men) : center.settings.target(.men, rank: 1))
        let policy = SBWHSVPolicy(enabled: center.settings.enabled && center.settings.selection.leagues.contains(.men) && (center.settings.goal(.men) != .climb || center.settings.menTarget != 0 || cachedMen != nil) && UserPreferencesManager.shared.enabledLeagues.contains("ger.1"),
            spoiler: center.spoiler, goal: center.settings.goal(.men).rawValue, boundary: boundary)
        do {
            if try store.setPolicy(policy) { WidgetCenter.shared.reloadTimelines(ofKind: SBWHSVStore.kind) }
        } catch { return }
        guard !policyOnly, policy.allowed else { return }
        let now = Date()
        if now.timeIntervalSince(lastProbe) >= 30 {
            lastProbe = now
            WidgetCenter.shared.getCurrentConfigurations { [weak self] result in
                let present = (try? result.get())?.contains { $0.kind == SBWHSVStore.kind } == true
                Task { @MainActor [weak self] in self?.active = present }
            }
        }
        guard active, NetworkMonitor.shared.isOnline, now.timeIntervalSince(lastFetch) >= 60 else { return }
        lastFetch = now
        do {
            let data: HSVFanData
            if let cached = center.data[.men], cached.fresh(now: now), center.errors[.men] == nil { data = cached }
            else { data = HSVFanData(try await OpenLigaDBProvider.shared.hsvSimulationSnapshot(allowResultBased: false,useLiveBasis: true,league: .men)) }
            guard store.policy()?.allowed == true, let round = SBMatchdayLogic.round(data,now: Date()) else { return }
            let games = SBMatchdayLogic.games(data,round: round).sorted { $0.id < $1.id }.map { game in
                SBWHSVFixture(id: game.id,home: game.home,away: game.away,kickoff: game.kickoff,finished: game.finished,
                    homeScore: game.homeScore,awayScore: game.awayScore,
                    included: game.finished ? SBHSVNowLogic.scoreOutcome(game)?.rawValue : data.defaults[game.id]?.rawValue)
            }
            let input = SBWHSVInput(season: data.season,round: round,at: data.at,tableAt: data.tableAt,gamesAt: data.gamesAt,
                table: data.table.map { SBWHSVTeam(name: $0.name,points: $0.points) },games: games,
                goal: policy.effectiveGoal, boundary: policy.effectiveBoundary)
            try store.setInput(input)
            let content = input.semanticData()
            if content != lastContent || Date().timeIntervalSince(lastReload) >= 600 {
                lastContent = content; lastReload = Date()
                WidgetCenter.shared.reloadTimelines(ofKind: SBWHSVStore.kind)
            }
        } catch { /* Last successful snapshot stays dated; the widget marks it stale. */ }
    }
}
