import Foundation

// OpenLigaDB is the only active score provider. ESPN-named fields on Match
// remain solely for compatibility with the existing UI and old decoder tests.
struct OLTeam: Codable, Sendable {
    let teamId: Int
    let teamName: String
    let shortName: String?
    let teamIconUrl: String?
}
struct OLGroup: Codable, Sendable {
    let groupName: String?
    let groupOrderID: Int
}
struct OLResult: Codable, Sendable {
    let pointsTeam1: Int
    let pointsTeam2: Int
    let resultOrderID: Int?
    let resultTypeID: Int?
    let resultTypeKind: String?
}
struct OLGoal: Codable, Sendable {
    let goalID: Int
    let scoreTeam1: Int
    let scoreTeam2: Int
    let matchMinute: Int?
    let goalGetterName: String?
    let isPenalty: Bool?
    let isOwnGoal: Bool?
}
struct OLLocation: Codable, Sendable {
    let locationStadium: String?
    let locationCity: String?
}
struct OLGame: Codable, Sendable {
    let matchID: Int
    let matchDateTimeUTC: String?
    let matchIsFinished: Bool
    let lastUpdateDateTime: String?
    let group: OLGroup?
    let team1: OLTeam
    let team2: OLTeam
    let matchResults: [OLResult]?
    let goals: [OLGoal]?
    let location: OLLocation?
    let numberOfViewers: Int?

    var kickoff: Date? { matchDateTimeUTC.flatMap(OpenLigaDBProvider.parseUTC) }
    var score: (Int, Int)? {
        let final = (matchResults ?? []).filter {
            $0.resultTypeID == 2 || $0.resultTypeKind == "After90Minutes"
        }.max { ($0.resultOrderID ?? 0) < ($1.resultOrderID ?? 0) }
        if matchIsFinished, let final { return (final.pointsTeam1, final.pointsTeam2) }
        if let goal = (goals ?? []).max(by: {
            if ($0.matchMinute ?? 0) != ($1.matchMinute ?? 0) {
                return ($0.matchMinute ?? 0) < ($1.matchMinute ?? 0)
            }
            return $0.goalID < $1.goalID
        }) { return (goal.scoreTeam1, goal.scoreTeam2) }
        if let final { return (final.pointsTeam1, final.pointsTeam2) }
        if let result = (matchResults ?? []).max(by: {
            ($0.resultOrderID ?? 0) < ($1.resultOrderID ?? 0)
        }) { return (result.pointsTeam1, result.pointsTeam2) }
        return nil
    }

    func asMatch(leagueID: String, now: Date = Date(), stale: Bool = false) -> Match {
        if let competition = SBPokalCompetition(rawValue: leagueID) { return SBPokalLogic.asMatch(self, competition: competition, now: now, stale: stale) }
        let upcoming = kickoff.map { $0 > now } ?? true
        let state = matchIsFinished ? (score == nil ? "unknown" : "final") : (upcoming ? "pre" : (score == nil ? "unknown" : "reported"))
        let currentScore = score ?? (0, 0)
        var detail = "Daten: OpenLigaDB (ODbL)"
        if let updated = lastUpdateDateTime { detail += " · Quellenstand: \(updated)" }
        if !matchIsFinished && !upcoming { detail += " · Live-Status nicht bestätigt" }
        if matchIsFinished && score == nil { detail += " · Endstand fehlt in der Quelle" }
        if stale { detail += " · Abruf fehlgeschlagen, gespeicherte Daten" }
        return Match(
            sport: .soccer, league: leagueID,
            homeTeam: team1.teamName, awayTeam: team2.teamName,
            homeScore: currentScore.0, awayScore: currentScore.1,
            status: state, gameClock: matchIsFinished ? "FT" : (upcoming ? "" : "Stand"),
            detail: detail,
            homeLogo: OpenLigaIdentity.safeLogo(team1.teamIconUrl),
            awayLogo: OpenLigaIdentity.safeLogo(team2.teamIconUrl),
            kickoff: kickoff, gameURL: nil, homeColor: nil, awayColor: nil,
            espnEventID: "oldb:\(matchID)",
            homeTeamID: String(team1.teamId), awayTeamID: String(team2.teamId),
            stage: nil
        )
    }
}
struct OLTableRow: Decodable, Sendable {
    let teamInfoId: Int
    let teamName: String
    let matches: Int
    let won: Int
    let draw: Int
    let lost: Int
    let goalDiff: Int
    let points: Int
    let goals: Int?
    let opponentGoals: Int?
}

extension Match {
    var hasReportedScore: Bool { isLive || isFinal || status == "reported" }
    var hasUnconfirmedStatus: Bool { status == "reported" || status == "unknown" }
}

enum OpenLigaIdentity {
    static let aliases: [String: String] = [
        "Hamburg SV": "Hamburger SV", "Bayern Munich": "FC Bayern München",
        "Bayer Leverkusen": "Bayer 04 Leverkusen", "FC Cologne": "1. FC Köln",
        "Mainz": "1. FSV Mainz 05", "SV Elversberg": "SV 07 Elversberg",
        "Schalke 04": "FC Schalke 04", "Werder Bremen": "SV Werder Bremen",
        "Hertha Berlin": "Hertha BSC", "Kaiserslautern": "1. FC Kaiserslautern",
        "St. Pauli": "FC St. Pauli", "VfL Osnabruck": "VfL Osnabrück",
        "TSV Eintracht Braunschweig": "Eintracht Braunschweig"
    ]
    static func canonical(_ name: String) -> String {
        let alias = aliases.first { $0.key.caseInsensitiveCompare(name) == .orderedSame }?.value ?? name
        return alias.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: Locale(identifier: "de_DE"))
            .split(whereSeparator: { $0.isWhitespace }).joined(separator: " ")
    }
    static func same(_ a: String, _ b: String) -> Bool { canonical(a) == canonical(b) }
    static func safeLogo(_ raw: String?) -> String? {
        guard let raw, let url = URL(string: raw), url.scheme == "https",
              let host = url.host?.lowercased(), !host.contains("espn") else { return nil }
        return url.absoluteString
    }
    static let teamCacheKey = "StatBar.OpenLigaDB.Teams.v1"
}

actor OpenLigaDBProvider {
    static let shared = OpenLigaDBProvider()
    static let leagues = ["ger.1": "bl1", "ger.2": "bl2", "ger.1.w": "ffb1", "ger.dfb": "dfb", "ger.dfb.w": "dfbf"]
    private let session: URLSession
    private var cached: [String: Data] = [:]
    private var fetchedAt: [String: Date] = [:]
    private var networkAttemptAt: [String: Date] = [:]
    private var failedAt: [String: Date] = [:]
    private var inFlight: [String: Task<Data, Error>] = [:]
    private var stale: Set<String> = []
    private var nextRequestAt = Date.distantPast
    private var blockedUntil = Date.distantPast
    private var versions: [String: String] = [:]
    private var overlays: [String: [OLGame]] = [:]
    private struct HTTPFailure: Error { let status: Int; let retryAfter: Double }

    private init() {
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 20
        config.timeoutIntervalForResource = 30
        config.requestCachePolicy = .reloadIgnoringLocalCacheData
        session = URLSession(configuration: config)
    }
    nonisolated static func season(at date: Date = Date()) -> Int {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Berlin")!
        let year = calendar.component(.year, from: date)
        return calendar.component(.month, from: date) >= 7 ? year : year - 1
    }
    nonisolated static func parseUTC(_ value: String) -> Date? {
        let f = ISO8601DateFormatter()
        if let d = f.date(from: value) { return d }
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return f.date(from: value)
    }
    private func key(_ path: String) -> String { "StatBar.OpenLigaDB.Raw.v1." + path }
    private func saved(_ path: String) -> Data? {
        cached[path] ?? UserDefaults.standard.data(forKey: key(path))
    }
    private func request(_ path: String, ttl: TimeInterval) async throws -> Data {
        let now = Date()
        if let date = fetchedAt[path], now.timeIntervalSince(date) < ttl, let data = saved(path) { return data }
        if let task = inFlight[path] { return try await task.value }
        if now < blockedUntil || failedAt[path].map({ now.timeIntervalSince($0) < 60 }) == true {
            stale.insert(path)
            if let data = saved(path) { return data }
            throw URLError(.resourceUnavailable)
        }
        guard let url = URL(string: "https://api.openligadb.de/\(path)") else { throw URLError(.badURL) }
        networkAttemptAt[path] = now
        let slot = max(now, nextRequestAt)
        nextRequestAt = slot.addingTimeInterval(1.5)
        let delay = max(0, slot.timeIntervalSince(now))
        let session = self.session
        let task = Task<Data, Error> {
            if delay > 0 { try await Task.sleep(for: .seconds(delay)) }
            let (data, response) = try await session.data(from: url)
            guard let http = response as? HTTPURLResponse else { throw URLError(.badServerResponse) }
            guard (200..<300).contains(http.statusCode) else {
                throw HTTPFailure(status: http.statusCode,
                                  retryAfter: Double(http.value(forHTTPHeaderField: "Retry-After") ?? "") ?? 60)
            }
            // Never replace a good disk cache with an HTML error or invalid JSON.
            _ = try JSONSerialization.jsonObject(with: data, options: [.fragmentsAllowed])
            return data
        }
        inFlight[path] = task
        defer { inFlight[path] = nil }
        do {
            let data = try await task.value
            cached[path] = data
            fetchedAt[path] = Date()
            UserDefaults.standard.set(fetchedAt[path], forKey: "StatBar.OpenLigaDB.NetSuccess.v1." + path)
            failedAt[path] = nil
            stale.remove(path)
            UserDefaults.standard.set(data, forKey: key(path))
            return data
        } catch {
            failedAt[path] = Date()
            stale.insert(path)
            if let http = error as? HTTPFailure, http.status == 429 {
                blockedUntil = Date().addingTimeInterval(max(http.retryAfter, 60))
            }
            Log.api.error("OpenLigaDB fetch failed for \(path, privacy: .public): \(error.localizedDescription, privacy: .public)")
            if let data = saved(path) { return data }
            throw error
        }
    }
    private func snapshotKey(_ id: String, _ year: Int) -> String {
        "StatBar.OpenLigaDB.Snapshot.v1.\(id).\(year)"
    }
    private func loadSnapshot(_ id: String, _ year: Int) -> [OLGame] {
        guard let data = UserDefaults.standard.data(forKey: snapshotKey(id, year)) else { return [] }
        return ((try? JSONDecoder().decode([OLGame].self, from: data)) ?? []).map { SBPokalIdentity.normalize($0, leagueID: id) }
    }
    private func games(for leagueID: String) async -> (games: [OLGame], stale: Bool) {
        guard let shortcut = Self.leagues[leagueID] else { return ([], false) }
        let year = Self.season()
        let path = "getmatchdata/\(shortcut)/\(year)"
        do {
            let data = try await request(path, ttl: 3600)
            let base = try JSONDecoder().decode([OLGame].self, from: data).map { SBPokalIdentity.normalize($0, leagueID: leagueID) }
            var result = Dictionary(base.map { ($0.matchID, $0) }, uniquingKeysWith: { _, b in b })
            let now = Date()
            let rounds = Set(base.compactMap { game -> Int? in
                guard let kickoff = game.kickoff,
                      kickoff > now.addingTimeInterval(-2 * 86400),
                      kickoff < now.addingTimeInterval(3 * 3600) else { return nil }
                return game.group?.groupOrderID
            })
            var isStale = stale.contains(path)
            for round in rounds.sorted() {
                let roundKey = "\(shortcut)/\(year)/\(round)"
                let changePath = "getlastchangedate/\(roundKey)"
                let roundPath = "getmatchdata/\(roundKey)"
                do {
                    var version: String?
                    do {
                        let versionData = try await request(changePath, ttl: 60)
                        version = try JSONDecoder().decode(String.self, from: versionData)
                        if stale.contains(changePath) { isStale = true; version = nil }
                    } catch { isStale = true }
                    if version == nil || versions[roundKey] != version || overlays[roundKey] == nil {
                        let roundData = try await request(roundPath, ttl: 60)
                        let updated = try JSONDecoder().decode([OLGame].self, from: roundData).map { SBPokalIdentity.normalize($0, leagueID: leagueID) }
                        overlays[roundKey] = updated
                        if !stale.contains(roundPath), let version { versions[roundKey] = version }
                    }
                    if stale.contains(roundPath) { isStale = true }
                } catch { isStale = true }
            }
            for (roundKey, updated) in overlays where roundKey.hasPrefix("\(shortcut)/\(year)/") {
                for game in updated {
                    if let existing = result[game.matchID],
                       let newer = existing.lastUpdateDateTime, let older = game.lastUpdateDateTime,
                       newer > older { continue }
                    result[game.matchID] = game
                }
            }
            let sorted = result.values.sorted { ($0.kickoff ?? .distantFuture) < ($1.kickoff ?? .distantFuture) }
            if let encoded = try? JSONEncoder().encode(sorted) {
                UserDefaults.standard.set(encoded, forKey: snapshotKey(leagueID, year))
            }
            saveTeams(sorted)
            return (sorted, isStale)
        } catch {
            return (loadSnapshot(leagueID, year), true)
        }
    }
    private func saveTeams(_ games: [OLGame]) {
        let previous = UserDefaults.standard.data(forKey: OpenLigaIdentity.teamCacheKey)
            .flatMap { try? JSONDecoder().decode([Team].self, from: $0) } ?? []
        var byName = Dictionary(previous.map { ($0.name, $0) }, uniquingKeysWith: { _, b in b })
        for game in games {
            for team in [game.team1, game.team2] {
                byName[team.teamName] = Team(sport: .soccer, name: team.teamName,
                    abbreviation: team.shortName ?? team.teamName,
                    logoURLOverride: OpenLigaIdentity.safeLogo(team.teamIconUrl))
            }
        }
        if let data = try? JSONEncoder().encode(Array(byName.values)) {
            UserDefaults.standard.set(data, forKey: OpenLigaIdentity.teamCacheKey)
        }
    }
    private func visible(_ games: [OLGame], leagueID: String, stale: Bool) -> [Match] {
        let now = Date()
        return games.filter { game in
            guard let kickoff = game.kickoff else { return false }
            return kickoff > now.addingTimeInterval(-3 * 86400) && kickoff < now.addingTimeInterval(60 * 86400)
        }.map { $0.asMatch(leagueID: leagueID, now: now, stale: stale) }
    }
    func fetchAllMatches() async -> [Match] {
        let ids = await UserPreferencesManager.shared.activeLeagues.map(\.id)
        var output: [Match] = []
        for id in ids {
            let seasonBefore = Self.season()
            let snapshot = await games(for: id)
            if Self.season() == seasonBefore, let competition = SBPokalCompetition(rawValue: id) {
                let cup = makeCupSnapshot(competition, games: snapshot.games, stale: snapshot.stale)
                await SBPokalStore.shared.accept(cup)
            }
            output += visible(snapshot.games, leagueID: id, stale: snapshot.stale)
        }
        return output
    }
    func loadCachedMatches() async -> [Match] {
        let ids = await UserPreferencesManager.shared.activeLeagues.map(\.id)
        return ids.flatMap { visible(loadSnapshot($0, Self.season()), leagueID: $0, stale: true) }
    }
    func hsvAnalysisInput(now: Date = Date()) async throws -> HSVAnalysisInput {
        guard let league = LeagueCatalog.byID("ger.1") else {
            throw HSVAnalysisError.problem("Bundesliga-Katalog fehlt.")
        }
        let snapshot = await games(for: league.id)
        let rows = await fetchStandings(for: league)
        let table = try rows.map { row -> HSVTableTeam in
            guard let points = Int(row.points), let played = Int(row.played),
                  let gd = Int(row.goalDiff), let rank = Int(row.rank), !row.team.isEmpty else {
                throw HSVAnalysisError.problem("Die Quelltabelle enthält unlesbare Werte.")
            }
            return HSVTableTeam(name: row.team, points: points, played: played, goalDifference: gd, rank: rank)
        }
        try HSVAnalysisMath.validate(table)
        let all = snapshot.games
        let mine = all.filter { OpenLigaIdentity.same($0.team1.teamName, "Hamburger SV") || OpenLigaIdentity.same($0.team2.teamName, "Hamburger SV") }
            .sorted { ($0.kickoff ?? .distantFuture) < ($1.kickoff ?? .distantFuture) }
        let weekend = HSVSchedule.weekend(containing: now)
        let weekendGames = all.filter { game in
            guard let kickoff = game.kickoff else { return false }
            return kickoff >= weekend.start && kickoff < weekend.end
        }
        let next = mine.first { !$0.matchIsFinished && ($0.kickoff ?? .distantPast) > now }
        let weekday = HSVSchedule.calendar.component(.weekday, from: now)
        let weekendMode = [1, 6, 7].contains(weekday)
        let weekendOwn = mine.first { game in
            guard let kickoff = game.kickoff else { return false }
            return kickoff >= weekend.start && kickoff < weekend.end
        }
        let counts = Dictionary(grouping: weekendGames.compactMap { $0.group?.groupOrderID }, by: { $0 })
        let commonRound = counts.keys.sorted { a, b in
            if counts[a]!.count != counts[b]!.count { return counts[a]!.count > counts[b]!.count }
            return a < b
        }.first
        let round = weekendMode
            ? (weekendOwn?.group?.groupOrderID ?? commonRound ?? next?.group?.groupOrderID)
            : (next?.group?.groupOrderID ?? commonRound)
        let chosen: [OLGame]
        if let round { chosen = all.filter { $0.group?.groupOrderID == round } }
        else { chosen = weekendGames }
        let own = chosen.first { OpenLigaIdentity.same($0.team1.teamName, "Hamburger SV") || OpenLigaIdentity.same($0.team2.teamName, "Hamburger SV") }
        func fixture(_ game: OLGame) -> HSVFixture {
            HSVFixture(id: game.matchID, home: game.team1.teamName, away: game.team2.teamName,
                kickoff: game.kickoff, finished: game.matchIsFinished,
                homeScore: game.matchIsFinished ? game.score?.0 : nil,
                awayScore: game.matchIsFinished ? game.score?.1 : nil,
                round: game.group?.groupOrderID, sourceUpdate: game.lastUpdateDateTime)
        }
        func form(_ teamID: Int) -> [String] {
            OpenLigaFeatures.previousGames(for: teamID, before: now, excluding: -1, in: all).prefix(5).map { game in
                let date = game.kickoff?.formatted(date: .abbreviated, time: .omitted) ?? "Termin fehlt"
                let score = game.score!
                return "\(date): \(game.team1.teamName) \(score.0):\(score.1) \(game.team2.teamName)"
            }
        }
        let hsvID = mine.first.flatMap { game -> Int? in
            OpenLigaIdentity.same(game.team1.teamName, "Hamburger SV") ? game.team1.teamId : game.team2.teamId
        }
        let opponentID = own.map { game in
            OpenLigaIdentity.same(game.team1.teamName, "Hamburger SV") ? game.team2.teamId : game.team1.teamId
        }
        let health = healthSnapshot()
        let tablePath = "getbltable/bl1/\(Self.season())"
        return HSVAnalysisInput(assembledAt: Date(), season: Self.season(), table: table,
            round: round, fixtures: chosen.map(fixture).sorted { ($0.kickoff ?? .distantFuture) < ($1.kickoff ?? .distantFuture) },
            ownGame: own.map(fixture), nextGame: next.map(fixture),
            hsvForm: hsvID.map(form) ?? [], opponentForm: opponentID.map(form) ?? [],
            hasWeekendGames: !weekendGames.isEmpty,
            stale: snapshot.stale || stale.contains(tablePath),
            lastScoreNetwork: health.filter { $0.path.hasPrefix("getmatchdata/bl1/") }.compactMap(\.lastSuccess).max(),
            lastTableNetwork: health.first { $0.path == tablePath }?.lastSuccess)
    }

    // Simulator uses the official source table, never the live-projected UI table.
    // Fresh requests on explicit simulator reload; still respects backoff/rate limits.
    // StatBar simulator live basis v2
    func hsvSimulationSnapshot(allowResultBased: Bool = false, useLiveBasis: Bool = true, league: HSVSimLeague = .men) async throws -> HSVSimSnapshot {
        let year = Self.season()
        let gamesPath = "getmatchdata/\(league.shortcut)/\(year)", tablePath = "getbltable/\(league.shortcut)/\(year)"
        let gameData = try await request(gamesPath, ttl: 0)
        var games = try JSONDecoder().decode([OLGame].self, from: gameData).map { SBPokalIdentity.normalize($0, leagueID: league.rawValue) }
        guard Set(games.map(\.matchID)).count == games.count else {
            throw HSVAnalysisError.problem("Doppelte Spiel-IDs im Saisonabruf.")
        }
        let captured = Date()
        let rounds = Set(games.compactMap { game -> Int? in
            guard let kickoff = game.kickoff, kickoff >= captured.addingTimeInterval(-2 * 86400),
                  kickoff <= captured.addingTimeInterval(3 * 3600) else { return nil }
            return game.group?.groupOrderID
        })
        var freshnessPaths = [gamesPath]
        for round in rounds.sorted() {
            let path = "getmatchdata/\(league.shortcut)/\(year)/\(round)"
            let data = try await request(path, ttl: 0)
            let updates = try JSONDecoder().decode([OLGame].self, from: data).map { SBPokalIdentity.normalize($0, leagueID: league.rawValue) }
            let expected = Set(games.filter { $0.group?.groupOrderID == round }.map(\.matchID))
            guard Set(updates.map(\.matchID)).count == updates.count, Set(updates.map(\.matchID)) == expected,
                  updates.allSatisfy({ $0.group?.groupOrderID == round }) else {
                throw HSVAnalysisError.problem("Runden- und Saisonabruf passen nicht zusammen. Kein gemischter Live-Stand.")
            }
            let byID = Dictionary(uniqueKeysWithValues: updates.map { ($0.matchID, $0) })
            games = games.map { byID[$0.matchID] ?? $0 }
            freshnessPaths.append(path)
        }
        let tableData = try await request(tablePath, ttl: 0)
        freshnessPaths.append(tablePath)
        try Task.checkCancellation()
        let now = Date()
        guard freshnessPaths.allSatisfy({ path in
            !stale.contains(path) && fetchedAt[path].map { now.timeIntervalSince($0) >= 0 && now.timeIntervalSince($0) <= 90 } == true
        }), let tableDate = fetchedAt[tablePath], let gameDate = freshnessPaths.filter({ $0 != tablePath }).compactMap({ fetchedAt[$0] }).min() else {
            throw HSVAnalysisError.problem("Live-Basis nicht frisch bestätigt. Gespeicherte Daten ersetzen keine neue Live-Meldung.")
        }
        let base = try JSONDecoder().decode([OLTableRow].self, from: tableData).map { SBPokalIdentity.normalize($0, leagueID: league.rawValue) }
        let resolved = try HSVSimLiveBasisBuilder.build(base: base, games: games, now: now, allowResultBased: allowResultBased, league: league)
        let names = Dictionary(uniqueKeysWithValues: base.map { ($0.teamInfoId, $0.teamName) })
        let liveByID = Dictionary(uniqueKeysWithValues: resolved.games.map { ($0.id, $0) })
        let fixtures = games.sorted { $0.matchID < $1.matchID }.map { game in
            HSVFixture(id: game.matchID, home: names[game.team1.teamId] ?? game.team1.teamName,
                away: names[game.team2.teamId] ?? game.team2.teamName, kickoff: game.kickoff,
                finished: game.matchIsFinished,
                homeScore: game.matchIsFinished ? game.score?.0 : liveByID[game.matchID]?.homeScore,
                awayScore: game.matchIsFinished ? game.score?.1 : liveByID[game.matchID]?.awayScore,
                round: game.group?.groupOrderID, sourceUpdate: game.lastUpdateDateTime)
        }
        let note = useLiveBasis ? resolved.note : "Nur abgeschlossene Spiele: zuordenbare vorläufige Beiträge aus der Quellentabelle bereinigt; Quellen-Punktkorrekturen beibehalten. Offene Spiele benötigen deine Auswahl. " + resolved.note
        return HSVSimSnapshot(season: year, table: useLiveBasis ? resolved.live : resolved.completed,
            fixtures: fixtures, assembledAt: now, tableNetwork: tableDate, gamesNetwork: gameDate,
            basisNote: note, liveBasis: useLiveBasis, completedTable: useLiveBasis ? resolved.completed : nil,
            liveDefaults: useLiveBasis ? Dictionary(uniqueKeysWithValues: resolved.games.map { ($0.id, $0.outcome) }) : [:],
            liveGames: resolved.games, league: league)
    }

    private func makeCupSnapshot(_ competition: SBPokalCompetition, games: [OLGame], stale: Bool) -> SBPokalSnapshot {
        let year = Self.season(), path = "getmatchdata/\(competition.shortcut)/\(Self.season())"
        let fetched = fetchedAt[path] ?? UserDefaults.standard.object(forKey: "StatBar.OpenLigaDB.NetSuccess.v1." + path) as? Date
        return SBPokalSnapshot(competition: competition, season: year, games: games, fetchedAt: fetched, assembledAt: Date(), stale: stale)
    }
    func cupSnapshot(_ competition: SBPokalCompetition) async -> SBPokalSnapshot? {
        let year = Self.season()
        let snapshot = await games(for: competition.rawValue)
        guard Self.season() == year else { return nil }
        return makeCupSnapshot(competition, games: snapshot.games, stale: snapshot.stale)
    }
    func seasonMatches(leagueID: String) async -> [Match] {
        let snapshot = await games(for: leagueID)
        return snapshot.games.map { $0.asMatch(leagueID: leagueID, stale: snapshot.stale) }
    }
    func matchWithID(_ id: String, leagueID: String) async -> Match? {
        (await seasonMatches(leagueID: leagueID)).first { $0.matchID == id }
    }
    func healthSnapshot() -> [SourceFetchHealth] {
        let paths = Set(networkAttemptAt.keys).union(fetchedAt.keys).union(failedAt.keys)
        return paths.sorted().map { path in
            let success = fetchedAt[path] ?? UserDefaults.standard.object(forKey: "StatBar.OpenLigaDB.NetSuccess.v1." + path) as? Date
            return SourceFetchHealth(path: path, lastSuccess: success, lastAttempt: networkAttemptAt[path], stale: stale.contains(path))
        }
    }

    func fetchStandings(for league: LeagueDefinition, highlight: String? = nil) async -> [StandingsRow] {
        guard !SBPokalLogic.isCup(league.id) else { return [] }
        guard let shortcut = Self.leagues[league.id] else { return [] }
        let path = "getbltable/\(shortcut)/\(Self.season())"
        do {
            let data = try await request(path, ttl: 60)
            let base = try JSONDecoder().decode([OLTableRow].self, from: data).map { SBPokalIdentity.normalize($0, leagueID: league.id) }
            let snapshot = await games(for: league.id)
            let now = Date()
            let active = ProvisionalLeagueTable.candidates(snapshot.games, now: now)
            let seasonPath = "getmatchdata/\(shortcut)/\(Self.season())"
            let freshGames = active.allSatisfy { game in
                var paths = [seasonPath]
                if let round = game.group?.groupOrderID {
                    let suffix = "\(shortcut)/\(Self.season())/\(round)"
                    paths += ["getmatchdata/\(suffix)", "getlastchangedate/\(suffix)"]
                }
                return paths.contains { candidate in
                    !stale.contains(candidate) && fetchedAt[candidate].map {
                        now.timeIntervalSince($0) <= 90
                    } == true
                }
            }
            let freshTable = !stale.contains(path) && fetchedAt[path].map { now.timeIntervalSince($0) <= 90 } == true
            var rows = ProvisionalLeagueTable.rows(base: base, games: snapshot.games, now: now,
                fresh: freshTable && freshGames && !snapshot.stale, highlight: highlight)
            for index in rows.indices {
                rows[index].tableFetchedAt = fetchedAt[path]
                rows[index].isTableFresh = freshTable && freshGames && !snapshot.stale
            }
            await LiveLeagueTables.shared.accept(rows, leagueID: league.id)
            return rows
        } catch {
            await LiveLeagueTables.shared.markUnavailable(leagueID: league.id)
            return []
        }
    }
    func fetchTeamPage(leagueID: String, teamID: String, teamName: String) async -> TeamPage? {
        guard let league = LeagueCatalog.byID(leagueID), let id = Int(teamID) else { return nil }
        let snapshot = await games(for: leagueID)
        if let competition = SBPokalCompetition(rawValue: leagueID) { return SBPokalLogic.teamPage(snapshot.games, competition: competition, id: id, name: teamName, stale: snapshot.stale) }
        let schedule = snapshot.games.filter { $0.team1.teamId == id || $0.team2.teamId == id }.compactMap { game -> TeamGame? in
            guard !game.matchIsFinished || game.score != nil else { return nil }
            let home = game.team1.teamId == id
            let score = game.score ?? (0, 0)
            let ours = home ? score.0 : score.1
            let theirs = home ? score.1 : score.0
            let outcome: FormResult.Outcome = !game.matchIsFinished ? .unknown : (ours == theirs ? .draw : (ours > theirs ? .win : .loss))
            return TeamGame(id: "oldb:\(game.matchID)",
                date: game.kickoff.map { $0.formatted(date: .abbreviated, time: .shortened) } ?? "",
                opponent: home ? game.team2.teamName : game.team1.teamName,
                homeAway: home ? "vs" : "@", line: game.matchIsFinished ? "\(ours)–\(theirs)" : "",
                outcome: outcome, played: game.matchIsFinished, kickoff: game.kickoff)
        }
        let standings = await fetchStandings(for: league, highlight: teamName)
        return TeamPage(team: teamName,
            results: schedule.filter(\.played).sorted { ($0.kickoff ?? .distantPast) > ($1.kickoff ?? .distantPast) },
            fixtures: schedule.filter { !$0.played }.sorted { ($0.kickoff ?? .distantFuture) < ($1.kickoff ?? .distantFuture) },
            standings: standings)
    }
    func fetchMatchDetail(for match: Match, currentForm: Bool = false) async -> MatchDetail? {
        guard let raw = match.espnEventID, raw.hasPrefix("oldb:"), let id = Int(raw.dropFirst(5)) else { return nil }
        let snapshot = await games(for: match.league)
        guard let game = snapshot.games.first(where: { $0.matchID == id }) else { return nil }
        if let competition = SBPokalCompetition(rawValue: match.league) { return SBPokalLogic.detail(game, competition: competition, stale: snapshot.stale) }
        let events = (game.goals ?? []).sorted { ($0.matchMinute ?? 0, $0.goalID) > ($1.matchMinute ?? 0, $1.goalID) }.map { goal in
            var text = "\(goal.scoreTeam1):\(goal.scoreTeam2) · \(goal.goalGetterName ?? "Torschütze unbekannt")"
            if goal.isPenalty == true { text += " (Elfmeter)" }
            if goal.isOwnGoal == true { text += " (Eigentor)" }
            return KeyEvent(id: String(goal.goalID), clock: goal.matchMinute.map { "\($0)'" } ?? "", text: text, kind: .goal)
        }
        var info = [InfoItem(label: "Datenquelle", value: "OpenLigaDB · https://www.openligadb.de · ODbL 1.0"),
                    InfoItem(label: "Status", value: game.matchIsFinished
                        ? (game.score == nil ? "Beendet gemeldet; Endstand fehlt" : "Beendet")
                        : (game.kickoff.map { $0 > Date() } == true
                            ? "Geplant; tatsächlicher Anstoß nicht bestätigt"
                            : "Live-Status nicht bestätigt"))]
        if let update = game.lastUpdateDateTime { info.append(InfoItem(label: "Quellenstand", value: update)) }
        if snapshot.stale { info.append(InfoItem(label: "Hinweis", value: "Abruf fehlgeschlagen – gespeicherte Daten")) }
        if let stadium = game.location?.locationStadium { info.append(InfoItem(label: "Stadion", value: stadium)) }
        if let viewers = game.numberOfViewers { info.append(InfoItem(label: "Zuschauer", value: String(viewers))) }
        let before = currentForm ? Date() : min(game.kickoff ?? Date(), Date())
        let excludedID = currentForm ? -1 : game.matchID
        let form = [
            OpenLigaFeatures.form(teamID: game.team1.teamId, name: game.team1.teamName,
                before: before, excluding: excludedID, games: snapshot.games),
            OpenLigaFeatures.form(teamID: game.team2.teamId, name: game.team2.teamName,
                before: before, excluding: excludedID, games: snapshot.games)
        ].filter { !$0.results.isEmpty }
        let meetings = OpenLigaFeatures.headToHead(homeID: game.team1.teamId, awayID: game.team2.teamId,
            before: before, excluding: excludedID, games: snapshot.games)
        var table: [StandingsRow] = []
        if let league = LeagueCatalog.byID(match.league) {
            let rows = await fetchStandings(for: league)
            table = OpenLigaFeatures.highlight(rows, teams: [game.team1.teamName, game.team2.teamName])
        }
        info.append(InfoItem(label: "Form / direkte Duelle",
            value: "Verfügbare Ligaspiele dieser Saison vor dieser Partie; jüngstes zuerst. Keine wettbewerbsübergreifende Historie."))
        info.append(InfoItem(label: "Tabelle", value: (table.first?.tableNote ?? "Aktuell abgerufener Tabellenstand.") + " Kein historischer Stand zum Spieltermin."))
        info.append(InfoItem(label: "Datenumfang",
            value: "Tore nach Community-Pflege. Karten, Auswechslungen, Aufstellungen und Schuss-/Ballbesitzstatistiken sind nicht angebunden."))
        if let shortcut = Self.leagues[match.league] {
            let path = "getbltable/\(shortcut)/\(Self.season())"
            if stale.contains(path) {
                info.append(InfoItem(label: "Tabellenabruf", value: "Fehlgeschlagen – gespeicherter Tabellenstand"))
            } else if table.isEmpty {
                info.append(InfoItem(label: "Tabellenabruf", value: "Keine Tabelle verfügbar"))
            }
        }
        info.append(InfoItem(label: "Gewählter Formmodus", value: currentForm ? "Aktuelle Vereinsform bis heute" : "Form vor dieser Partie"))
        return MatchDetail(matchID: match.matchID, events: events, info: info,
            standings: table, form: form, headToHead: meetings)
    }
}
