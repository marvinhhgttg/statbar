import Foundation
import CryptoKit

enum SBWError: Error { case invalidScope, http(Int), invalidResponse, rateLimited, invalidData }
private struct SBWCache: Codable { let data: Data; let fetchedAt: Date }
actor SBWClient {
    static let shared = SBWClient()
    private var nextRequest = Date.distantPast
    private var retryUntil = Date.distantPast
    private var jobs: [String: Task<(Data, Date), Error>] = [:]
    private let session: URLSession
    private let directory: URL
    init() {
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 12; config.timeoutIntervalForResource = 20
        config.httpCookieStorage = nil; config.urlCredentialStorage = nil
        session = URLSession(configuration: config)
        directory = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("StatBarWidgets-v1", isDirectory: true)
    }
    private func cacheURL(_ path: String) -> URL {
        let key = SHA256.hash(data: Data(path.utf8)).map { String(format: "%02x", $0) }.joined()
        return directory.appendingPathComponent(key + ".json")
    }
    private func network(_ path: String) async throws -> (Data, Date) {
        if let job = jobs[path] { return try await job.value }
        guard Date() >= retryUntil else { throw SBWError.rateLimited }
        let slot = max(Date(), nextRequest); nextRequest = slot.addingTimeInterval(1.5)
        let session = self.session
        let job = Task<(Data, Date), Error> {
            let wait = slot.timeIntervalSinceNow
            if wait > 0 { try await Task.sleep(for: .seconds(wait)) }
            try Task.checkCancellation()
            guard await self.canRequest() else { throw SBWError.rateLimited }
            let url = URL(string: "https://api.openligadb.de/" + path)!
            var request = URLRequest(url: url)
            request.setValue("StatBar-Mac-Widgets/0.1", forHTTPHeaderField: "User-Agent")
            request.setValue("application/json", forHTTPHeaderField: "Accept")
            let (data, response) = try await session.data(for: request)
            guard let http = response as? HTTPURLResponse, http.url?.host == "api.openligadb.de",
                  data.count <= 8 * 1024 * 1024 else { throw SBWError.invalidResponse }
            guard (200...299).contains(http.statusCode) else {
                if http.statusCode == 429 {
                    let seconds = TimeInterval(http.value(forHTTPHeaderField: "Retry-After") ?? "") ?? 300
                    await self.deferRequests(seconds)
                }
                throw SBWError.http(http.statusCode)
            }
            return (data, Date())
        }
        jobs[path] = job
        defer { jobs[path] = nil }
        return try await job.value
    }
    private func canRequest() -> Bool { Date() >= retryUntil }
    private func deferRequests(_ seconds: TimeInterval) {
        retryUntil = Date().addingTimeInterval(min(86400, max(60, seconds)))
    }
    private func load<Value: Codable & Sendable>(_ path: String, ttl: TimeInterval,
        validate: @Sendable (Value) throws -> Void) async throws -> SBWSnapshot<Value> {
        let file = cacheURL(path)
        var saved: (Value, Date)?
        if let bytes = try? Data(contentsOf: file), let cache = try? JSONDecoder().decode(SBWCache.self, from: bytes),
           cache.fetchedAt <= Date().addingTimeInterval(60),
           let value = try? JSONDecoder().decode(Value.self, from: cache.data), (try? validate(value)) != nil {
            saved = (value, cache.fetchedAt)
            if Date().timeIntervalSince(cache.fetchedAt) < ttl {
                return SBWSnapshot(value: value, fetchedAt: cache.fetchedAt, stale: false)
            }
        }
        do {
            let (data, fetchedAt) = try await network(path)
            let value = try JSONDecoder().decode(Value.self, from: data); try validate(value)
            try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            if let bytes = try? JSONEncoder().encode(SBWCache(data: data, fetchedAt: fetchedAt)) {
                try? bytes.write(to: file, options: .atomic)
            }
            return SBWSnapshot(value: value, fetchedAt: fetchedAt, stale: false)
        } catch {
            if let (value, date) = saved { return SBWSnapshot(value: value, fetchedAt: date, stale: true) }
            throw error
        }
    }
    func games(league: SBWLeague, season: Int, ttl: TimeInterval = 15 * 60) async throws -> SBWSnapshot<[SBWGame]> {
        guard (2000...2100).contains(season) else { throw SBWError.invalidScope }
        return try await load("getmatchdata/\(league.rawValue)/\(season)", ttl: ttl) { (games: [SBWGame]) in
            guard Set(games.map(\.matchID)).count == games.count,
                  games.allSatisfy({ $0.matchID > 0 && $0.leagueShortcut == league.rawValue && $0.leagueSeason == season &&
                      $0.team1.teamId > 0 && $0.team2.teamId > 0 && $0.team1.teamId != $0.team2.teamId &&
                      !$0.team1.teamName.isEmpty && !$0.team2.teamName.isEmpty }) else { throw SBWError.invalidData }
        }
    }
    func match(_ key: SBWKey) async throws -> SBWSnapshot<SBWGame> {
        return try await load("getmatchdata/\(key.matchID)", ttl: 5 * 60) { (game: SBWGame) in
            guard game.key == key, game.team1.teamId > 0, game.team2.teamId > 0,
                  game.team1.teamId != game.team2.teamId else { throw SBWError.invalidScope }
        }
    }
    func table(league: SBWLeague, season: Int, ttl: TimeInterval = 15 * 60) async throws -> SBWSnapshot<[SBWTableRow]> {
        guard !league.isCup, (2000...2100).contains(season) else { throw SBWError.invalidScope }
        return try await load("getbltable/\(league.rawValue)/\(season)", ttl: ttl) { (rows: [SBWTableRow]) in
            guard rows.isEmpty || (rows.count == league.teamCount && Set(rows.map(\.teamInfoId)).count == rows.count && rows.allSatisfy {
                $0.teamInfoId > 0 && !$0.teamName.isEmpty && $0.matches >= 0 && $0.won >= 0 && $0.draw >= 0 && $0.lost >= 0 &&
                $0.matches == $0.won + $0.draw + $0.lost && ($0.goals ?? 0) >= 0 && ($0.opponentGoals ?? 0) >= 0
            }) else { throw SBWError.invalidData }
        }
    }
}

struct SBWHSVGroup: Codable, Sendable { let groupOrderID: Int?; let groupName: String? }
private struct SBWHSVTotal {
    var played = 0, won = 0, draw = 0, lost = 0, goals = 0, against = 0
    var points: Int { won*3+draw }
    mutating func add(_ ours: Int, _ theirs: Int) {
        played += 1; goals += ours; against += theirs
        if ours > theirs { won += 1 } else if ours == theirs { draw += 1 } else { lost += 1 }
    }
    func matches(_ row: SBWTableRow) -> Bool {
        played == row.matches && won == row.won && draw == row.draw && lost == row.lost && goals-against == row.goalDiff &&
        (row.goals.map { $0 == goals } ?? true) && (row.opponentGoals.map { $0 == against } ?? true)
    }
}
enum SBWHSVReconcile {
    static func build(table: [SBWTableRow], games: [SBWGame], season: Int, at: Date, tableAt: Date, gamesAt: Date) throws -> SBWHSVInput {
        guard table.count == 18, table.allSatisfy({ $0.teamInfoId > 0 && $0.matches >= 0 && $0.won >= 0 && $0.draw >= 0 && $0.lost >= 0 && $0.matches == $0.won+$0.draw+$0.lost }), Set(table.map(\.teamInfoId)).count == 18,
              Set(games.map(\.matchID)).count == games.count, !games.isEmpty,
              games.allSatisfy({ $0.leagueShortcut == "bl1" && $0.leagueSeason == season }) else { throw SBWError.invalidData }
        let ids = Set(table.map(\.teamInfoId))
        guard games.allSatisfy({ ids.contains($0.team1.teamId) && ids.contains($0.team2.teamId) && $0.team1.teamId != $0.team2.teamId }) else { throw SBWError.invalidData }
        var closed = Dictionary(uniqueKeysWithValues: ids.map { ($0,SBWHSVTotal()) })
        for game in games where game.matchIsFinished {
            guard game.confirmedFinal(at: at), let score = game.score(at: at), score.phase == 1 else { throw SBWError.invalidData }
            closed[game.team1.teamId]!.add(score.home,score.away)
            closed[game.team2.teamId]!.add(score.away,score.home)
        }
        let active = games.filter { game in
            guard !game.matchIsFinished, let kickoff = game.kickoff, (0...9000.0).contains(at.timeIntervalSince(kickoff)), let score = game.score(at: at) else { return false }
            return score.phase == 1 || score.phase == -1
        }
        guard Set(active.flatMap { [$0.team1.teamId,$0.team2.teamId] }).count == active.count*2 else { throw SBWError.invalidData }
        var inclusive = closed
        for game in active {
            let score = game.score(at: at)!
            inclusive[game.team1.teamId]!.add(score.home,score.away)
            inclusive[game.team2.teamId]!.add(score.away,score.home)
        }
        var included: [Int:Bool] = [:], offsets: [Int:Int] = [:]
        for row in table {
            if closed[row.teamInfoId]!.matches(row) {
                included[row.teamInfoId] = false; offsets[row.teamInfoId] = row.points-closed[row.teamInfoId]!.points
            } else if inclusive[row.teamInfoId]!.matches(row) {
                included[row.teamInfoId] = true; offsets[row.teamInfoId] = row.points-inclusive[row.teamInfoId]!.points
            } else { throw SBWError.invalidData }
        }
        for game in active where included[game.team1.teamId] != included[game.team2.teamId] { throw SBWError.invalidData }
        let names = Dictionary(uniqueKeysWithValues: table.map { ($0.teamInfoId,$0.teamName) })
        func hsv(_ game: SBWGame) -> Bool { SBWHSVMath.isHSV(names[game.team1.teamId]!) || SBWHSVMath.isHSV(names[game.team2.teamId]!) }
        let recent = games.filter { hsv($0) && $0.kickoff.map { $0 <= at && at.timeIntervalSince($0) < 4*86400 } == true }
            .max { ($0.kickoff ?? .distantPast) < ($1.kickoff ?? .distantPast) }
        let next = games.filter { hsv($0) && !$0.matchIsFinished && $0.kickoff.map { $0 > at } == true }
            .min { ($0.kickoff ?? .distantFuture) < ($1.kickoff ?? .distantFuture) }
        let round: Int?
        if let r = recent?.group?.groupOrderID, games.contains(where: { $0.group?.groupOrderID == r && !$0.matchIsFinished }) { round = r }
        else { round = next?.group?.groupOrderID ?? recent?.group?.groupOrderID }
        guard let round else { throw SBWError.invalidScope }
        let activeIDs = Set(active.map(\.matchID))
        let fixtures = games.filter { $0.group?.groupOrderID == round }.sorted { $0.matchID < $1.matchID }.map { game -> SBWHSVFixture in
            let score = game.matchIsFinished || activeIDs.contains(game.matchID) ? game.score(at: at) : nil
            let outcome = score.map { $0.home == $0.away ? 1 : ($0.home > $0.away ? 0 : 2) }
            return SBWHSVFixture(id: game.matchID,home: names[game.team1.teamId]!,away: names[game.team2.teamId]!,kickoff: game.kickoff,
                finished: game.matchIsFinished,homeScore: score?.home,awayScore: score?.away,included: outcome)
        }
        let input = SBWHSVInput(season: season,round: round,at: at,tableAt: tableAt,gamesAt: gamesAt,
            table: table.map { SBWHSVTeam(name: $0.teamName,points: inclusive[$0.teamInfoId]!.points + offsets[$0.teamInfoId]!) },games: fixtures)
        try SBWHSVMath.validate(input)
        return input
    }
}
extension SBWClient {
    func hsvInput() async throws -> SBWHSVInput {
        let season = SBWMath.season()
        let seasonData = try await games(league: .bundesliga,season: season,ttl: 0)
        guard !seasonData.stale else { throw SBWError.invalidData }
        var values = seasonData.value, dates = [seasonData.fetchedAt]
        let now = Date()
        let rounds = Set(values.filter { $0.kickoff.map { $0 >= now.addingTimeInterval(-2*86400) && $0 <= now.addingTimeInterval(3*3600) } == true }.compactMap { $0.group?.groupOrderID })
        for round in rounds.sorted() {
            let data: SBWSnapshot<[SBWGame]> = try await load("getmatchdata/bl1/\(season)/\(round)",ttl: 0) { games in
                guard Set(games.map(\.matchID)).count == games.count,
                      games.allSatisfy({ $0.leagueShortcut == "bl1" && $0.leagueSeason == season && $0.group?.groupOrderID == round }) else { throw SBWError.invalidData }
            }
            guard !data.stale, Set(data.value.map(\.matchID)) == Set(values.filter { $0.group?.groupOrderID == round }.map(\.matchID)) else { throw SBWError.invalidData }
            let updates = Dictionary(uniqueKeysWithValues: data.value.map { ($0.matchID,$0) })
            values = values.map { updates[$0.matchID] ?? $0 }; dates.append(data.fetchedAt)
        }
        let base = try await table(league: .bundesliga,season: season,ttl: 0)
        dates.append(base.fetchedAt)
        let captured = Date()
        guard !base.stale, dates.allSatisfy({ (0...90.0).contains(captured.timeIntervalSince($0)) }) else { throw SBWError.invalidData }
        return try SBWHSVReconcile.build(table: base.value,games: values,season: season,at: captured,tableAt: base.fetchedAt,gamesAt: dates.dropLast().min()!)
    }
}
