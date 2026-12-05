import Foundation
import WidgetKit

struct SBWEntry: TimelineEntry {
    var date: Date
    var title = "StatBar"
    var league: SBWLeague? = nil
    var season: Int = SBWMath.season()
    var table: SBWTable? = nil
    var games: [SBWGame] = []
    var match: SBWGame? = nil
    var fetchedAt: Date? = nil
    var stale = false
    var warning: String? = nil
    var detailed = false
    var hidden = true
    var dayMode = false
    var fetchedByLeague: [String: Date] = [:]
    func timestamp(for game: SBWGame) -> Date { fetchedByLeague[game.leagueShortcut] ?? fetchedAt ?? date }
    var url: URL? = nil
}

struct SBWTableProvider: AppIntentTimelineProvider {
    func placeholder(in context: Context) -> SBWEntry { SBWEntry(date: Date(), title: "Tabelle wählen") }
    func snapshot(for configuration: SBWTableIntent, in context: Context) async -> SBWEntry {
        if context.isPreview { return placeholder(in: context) }
        return await entry(configuration)
    }
    func timeline(for configuration: SBWTableIntent, in context: Context) async -> Timeline<SBWEntry> {
        let e = await entry(configuration)
        var old = e; old.date = e.date.addingTimeInterval(20 * 60); old.stale = true
        return Timeline(entries: [e, old], policy: .after(Date().addingTimeInterval(15 * 60)))
    }
    private func entry(_ c: SBWTableIntent) async -> SBWEntry {
        let league = c.league.league, season = c.season ?? SBWMath.season()
        var e = SBWEntry(date: Date(), title: league.name, league: league, season: season,
                         detailed: c.detailed, hidden: c.hideScores,
                         url: SBWLinks.make("table", league: league, season: season))
        guard !c.hideScores else { return e }
        do {
            let table = try await SBWClient.shared.table(league: league, season: season)
            let games = try? await SBWClient.shared.games(league: league, season: season)
            e.games = games?.value ?? []
            let now = Date()
            let fresh = !table.stale && !table.isOld && games.map {
                !$0.stale && now.timeIntervalSince($0.fetchedAt) >= 0 && now.timeIntervalSince($0.fetchedAt) <= 90 &&
                now.timeIntervalSince(table.fetchedAt) >= 0 && now.timeIntervalSince(table.fetchedAt) <= 90
            } == true
            e.table = SBWMath.project(table.value, games: e.games, league: league, at: min(table.fetchedAt, games?.fetchedAt ?? now), fresh: fresh)
            e.fetchedAt = table.fetchedAt; e.stale = table.stale || table.isOld
            if games == nil || games?.stale == true { e.warning = "Spiel-/Formdaten unvollständig" }
        } catch { e.warning = "Tabelle nicht verfügbar · kein erfolgreicher Abruf" }
        return e
    }
}
struct SBWMatchProvider: AppIntentTimelineProvider {
    func placeholder(in context: Context) -> SBWEntry { SBWEntry(date: Date(), title: "Partie wählen") }
    func snapshot(for configuration: SBWMatchIntent, in context: Context) async -> SBWEntry {
        if context.isPreview { return placeholder(in: context) }
        return await entry(configuration)
    }
    func timeline(for configuration: SBWMatchIntent, in context: Context) async -> Timeline<SBWEntry> {
        let e = await entry(configuration)
        var old = e; old.date = e.date.addingTimeInterval(20 * 60); old.stale = true
        return Timeline(entries: [e, old], policy: .after(Date().addingTimeInterval(15 * 60)))
    }
    private func entry(_ c: SBWMatchIntent) async -> SBWEntry {
        var e = SBWEntry(date: Date(), title: "Gewählte Partie", hidden: c.hideScores)
        guard let entity = c.match, let key = SBWKey(entity.id) else {
            e.warning = "Widget bearbeiten und eine Partie auswählen"; return e
        }
        guard key.league == c.league.league, c.season == nil || c.season == key.season else {
            e.warning = "Wettbewerb/Saison geändert · Partie neu auswählen"; return e
        }
        e.title = key.league.name; e.league = key.league; e.season = key.season
        e.url = SBWLinks.make("match", league: key.league, season: key.season, matchID: key.matchID)
        do {
            let game = try await SBWClient.shared.match(key)
            e.match = game.value; e.fetchedAt = game.fetchedAt; e.stale = game.stale || game.isOld
        } catch { e.warning = "Gewählte Partie nicht abrufbar · Auswahl bleibt erhalten" }
        return e
    }
}
private struct SBWLeagueResult: Sendable { let league: SBWLeague; let snapshot: SBWSnapshot<[SBWGame]>? }
struct SBWDayProvider: AppIntentTimelineProvider {
    func placeholder(in context: Context) -> SBWEntry { SBWEntry(date: Date(), title: "Heutige Spiele", dayMode: true) }
    func snapshot(for configuration: SBWDayIntent, in context: Context) async -> SBWEntry {
        if context.isPreview { return placeholder(in: context) }
        return (await entries(configuration))[0]
    }
    func timeline(for configuration: SBWDayIntent, in context: Context) async -> Timeline<SBWEntry> {
        let values = await entries(configuration)
        return Timeline(entries: values, policy: .after(Date().addingTimeInterval(15 * 60)))
    }
    private func entries(_ c: SBWDayIntent) async -> [SBWEntry] {
        let now = Date(), season = SBWMath.season(), leagues = c.scope.leagues
        let results = await withTaskGroup(of: SBWLeagueResult.self, returning: [SBWLeagueResult].self) { group in
            for league in leagues {
                group.addTask { SBWLeagueResult(league: league,
                    snapshot: try? await SBWClient.shared.games(league: league, season: season)) }
            }
            var collected: [SBWLeagueResult] = []
            for await result in group { collected.append(result) }
            return collected
        }
        let allGames = results.flatMap { $0.snapshot?.value ?? [] }
        let failed = results.filter { $0.snapshot == nil || $0.snapshot?.stale == true || $0.snapshot?.isOld == true }.map { $0.league.name }.sorted()
        let dates = results.compactMap { $0.snapshot?.fetchedAt }
        let undated = allGames.filter { $0.kickoff == nil }.count
        func make(_ date: Date) -> SBWEntry {
            var e = SBWEntry(date: date, title: "Heutige Spiele", season: season,
                fetchedAt: dates.min(), stale: !failed.isEmpty, hidden: c.hideScores,
                dayMode: true, url: SBWLinks.make("today", league: leagues.count == 1 ? leagues[0] : nil))
            e.fetchedByLeague = Dictionary(uniqueKeysWithValues: results.compactMap { result in result.snapshot.map { (result.league.rawValue, $0.fetchedAt) } })
            e.games = SBWMath.day(allGames, at: date).filter { c.includeFinished || !$0.matchIsFinished }
            var warnings: [String] = []
            if !failed.isEmpty { warnings.append("Unvollständig/veraltet: " + failed.joined(separator: ", ")) }
            if undated > 0 { warnings.append("\(undated) Partien ohne Termin keinem Tag zugeordnet") }
            if dates.count != results.count && failed.isEmpty { warnings.append("Daten fehlen") }
            e.warning = warnings.isEmpty ? nil : warnings.joined(separator: " · ")
            return e
        }
        var entries = [make(now)]
        if let midnight = Calendar.current.dateInterval(of: .day, for: now)?.end {
            var next = make(midnight)
            next.stale = true
            next.warning = "Gespeicherte Saisonbasis · neuer Tagesabruf ausstehend"
            if SBWMath.season(at: midnight) != season {
                next.games = []; next.warning = "Saisonwechsel · neuer Datenabruf erforderlich"
            }
            entries.append(next)
        }
        return entries
    }
}
