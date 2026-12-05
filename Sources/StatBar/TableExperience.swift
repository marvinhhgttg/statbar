import Foundation
import Combine

struct TableRankAnchor: Codable, Equatable, Sendable {
    let capturedAt: Date
    let ranks: [String: Int]
}
struct TableCellChange: Equatable, Sendable {
    let at: Date
    let rank: Bool
    let points: Bool
    let score: Bool
    let text: String
}
enum TableExperienceMath {
    static func isFresh(_ rows: [StandingsRow], now: Date) -> Bool {
        !rows.isEmpty && rows.allSatisfy { row in
            row.isTableFresh && row.tableFetchedAt.map { now.timeIntervalSince($0) >= 0 && now.timeIntervalSince($0) <= 90 } == true
        }
    }
    static func ranks(_ rows: [StandingsRow], expectedCount: Int = 18) -> [String: Int]? {
        guard expectedCount > 0, rows.count == expectedCount, Set(rows.map(\.id)).count == expectedCount,
              Set(rows.compactMap { Int($0.rank) }) == Set(1...expectedCount) else { return nil }
        return Dictionary(uniqueKeysWithValues: rows.compactMap { row in
            Int(row.rank).map { (row.id, $0) }
        })
    }
    static func movement(_ row: StandingsRow, anchor: TableRankAnchor?) -> Int? {
        guard let old = anchor?.ranks[row.id], let rank = Int(row.rank) else { return nil }
        return old - rank
    }
    static func change(old: StandingsRow, new: StandingsRow, at: Date) -> TableCellChange? {
        let rank = old.rank != new.rank, points = old.points != new.points
        let score = old.liveScore != new.liveScore && new.liveScore != nil
        guard rank || points || score else { return nil }
        var parts: [String] = []
        if score, let next = new.liveScore {
            let reduced = old.liveScore.map { next.home < $0.home || next.away < $0.away } ?? false
            parts.append("\(reduced ? "Ergebniskorrektur" : "Spielstandmeldung") \(next.text) (Heim:Gast)")
        }
        if points { parts.append("Punkte \(old.points) → \(new.points)") }
        if rank { parts.append("Platz \(old.rank) → \(new.rank)") }
        return TableCellChange(at: at, rank: rank, points: points, score: score,
            text: "\(new.team): " + parts.joined(separator: " · "))
    }
    static func hsvProjection(_ rows: [StandingsRow]) -> HSVProjection? {
        let table = rows.compactMap { row -> HSVTableTeam? in
            guard let rank = Int(row.rank), let points = Int(row.points), let played = Int(row.played),
                  let difference = Int(row.goalDiff) else { return nil }
            return HSVTableTeam(name: row.team, points: points, played: played, goalDifference: difference, rank: rank)
        }
        guard table.count == rows.count else { return nil }
        return try? HSVAnalysisMath.projection(table: table, label: "Aktuelle Tabellenansicht")
    }
    static func neighborhood(_ rows: [StandingsRow]) -> [StandingsRow] {
        guard let hsv = rows.first(where: { OpenLigaIdentity.same($0.team, "Hamburger SV") }),
              let rank = Int(hsv.rank) else { return rows }
        return rows.filter { Int($0.rank).map { abs($0 - rank) <= 2 } ?? false }
    }
    static func offset(_ value: CGFloat, document: CGFloat, viewport: CGFloat) -> CGFloat {
        guard value.isFinite, document.isFinite, viewport.isFinite else { return 0 }
        return min(max(0, value), max(0, document - max(0, viewport)))
    }
}
struct TableClubExtras: Equatable, Sendable {
    let form: [String]
    let next: String?
}
@MainActor
final class TableExperience: ObservableObject {
    static let shared = TableExperience()
    @Published private(set) var anchors: [String: TableRankAnchor] = [:]
    @Published private(set) var changes: [String: [String: TableCellChange]] = [:]
    @Published private(set) var lastChange: [String: String] = [:]
    @Published private(set) var extras: [String: [String: TableClubExtras]] = [:]
    private var previous: [String: [StandingsRow]] = [:]
    private let key = "StatBar.TableAnchors.v2"
    private init() {
        if let data = UserDefaults.standard.data(forKey: key),
           let decoded = try? JSONDecoder().decode([String: TableRankAnchor].self, from: data) { anchors = decoded }
    }
    func anchorKey(_ league: String) -> String { "\(league)|\(OpenLigaDBProvider.season())" }
    func anchor(_ league: String) -> TableRankAnchor? { anchors[anchorKey(league)] }
    func activate(_ league: String, rows: [StandingsRow], reset: Bool = false, now: Date = Date()) {
        guard TableExperienceMath.isFresh(rows, now: now), let ranks = TableExperienceMath.ranks(rows, expectedCount: LeagueCatalog.expectedTeamCount(league)) else { return }
        let id = anchorKey(league)
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Berlin")!
        if !reset, let old = anchors[id], calendar.isDate(old.capturedAt, inSameDayAs: now) { return }
        anchors[id] = TableRankAnchor(capturedAt: now, ranks: ranks)
        if let data = try? JSONEncoder().encode(anchors) { UserDefaults.standard.set(data, forKey: key) }
    }
    func ingest(_ rows: [StandingsRow], league: String, now: Date = Date()) {
        guard TableExperienceMath.isFresh(rows, now: now) else { return }
        if let old = previous[league], TableExperienceMath.ranks(rows, expectedCount: LeagueCatalog.expectedTeamCount(league)) != nil,
           Set(old.map(\.id)).count == old.count {
            let lookup = Dictionary(uniqueKeysWithValues: old.map { ($0.id, $0) })
            var update = changes[league] ?? [:]
            var messages: [String] = []
            for row in rows {
                if let before = lookup[row.id], let change = TableExperienceMath.change(old: before, new: row, at: now) {
                    update[row.id] = change; messages.append(change.text)
                }
            }
            changes[league] = update.filter { now.timeIntervalSince($0.value.at) < 15 }
            if !messages.isEmpty { lastChange[league] = messages.joined(separator: "\n") }
        }
        previous[league] = rows
    }
    func setExtras(_ season: [Match], league: String, now: Date = Date()) {
        let names = Set(season.flatMap { [$0.homeTeam, $0.awayTeam] })
        var output: [String: TableClubExtras] = [:]
        for name in names {
            let games = season.filter { OpenLigaIdentity.same($0.homeTeam, name) || OpenLigaIdentity.same($0.awayTeam, name) }
            let finished = games.filter { $0.isFinal && $0.hasReportedScore && ($0.kickoff ?? .distantFuture) <= now }
                .sorted { ($0.kickoff ?? .distantPast, $0.matchID) > ($1.kickoff ?? .distantPast, $1.matchID) }
            let form = finished.prefix(5).map { game -> String in
                let home = OpenLigaIdentity.same(game.homeTeam, name)
                let ours = home ? game.homeScore : game.awayScore, theirs = home ? game.awayScore : game.homeScore
                return ours == theirs ? "U" : (ours > theirs ? "S" : "N")
            }
            let upcoming = games.filter { !$0.isFinal && ($0.kickoff ?? .distantPast) > now }
                .sorted { ($0.kickoff ?? .distantFuture) < ($1.kickoff ?? .distantFuture) }.first
            let next = upcoming.map { game in
                let opponent = OpenLigaIdentity.same(game.homeTeam, name) ? game.awayTeam : game.homeTeam
                return "\(opponent) · \(game.kickoff?.formatted(date: .abbreviated, time: .shortened) ?? "Termin offen")"
            }
            output[OpenLigaIdentity.canonical(name)] = TableClubExtras(form: form, next: next)
        }
        extras[league] = output
    }
}
