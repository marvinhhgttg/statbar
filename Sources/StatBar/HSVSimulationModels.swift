import Foundation
import CryptoKit

// StatBar simulator live basis v2

enum HSVSimOutcome: Int, CaseIterable, Codable, Hashable, Sendable {
    case home, draw, away
    var label: String { ["Heimsieg", "Unentschieden", "Auswärtssieg"][rawValue] }
    var homePoints: Int { [3, 1, 0][rawValue] }
    var awayPoints: Int { [0, 1, 3][rawValue] }
}
struct HSVSimLiveGame: Codable, Sendable, Identifiable {
    let id: Int
    let home: String
    let away: String
    let homeScore: Int
    let awayScore: Int
    var outcome: HSVSimOutcome { homeScore == awayScore ? .draw : (homeScore > awayScore ? .home : .away) }
    var text: String { "\(homeScore):\(awayScore)" }
}
struct HSVSimSnapshot: Sendable {
    let season: Int
    let table: [HSVTableTeam]
    let fixtures: [HSVFixture]
    let assembledAt: Date
    let tableNetwork: Date
    let gamesNetwork: Date
    var basisNote: String? = nil
    var liveBasis = false
    var completedTable: [HSVTableTeam]? = nil
    var liveDefaults: [Int: HSVSimOutcome] = [:]
    var liveGames: [HSVSimLiveGame] = []
    var league: HSVSimLeague = .men
    var signature: String {
        struct Content: Encodable {
            let league: HSVSimLeague
            let season: Int
            let table: [HSVTableTeam]
            let fixtures: [HSVFixture]
            let live: Bool
            let completed: [HSVTableTeam]?
            let defaults: [Int: HSVSimOutcome]
            let games: [HSVSimLiveGame]
            let note: String?
        }
        let encoder = JSONEncoder(); encoder.outputFormatting = .sortedKeys
        let content = Content(league: league, season: season, table: table, fixtures: fixtures, live: liveBasis,
            completed: completedTable, defaults: liveDefaults, games: liveGames, note: basisNote)
        guard let data = try? encoder.encode(content) else { return "invalid" }
        return SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }
}
struct HSVSimPlan: Sendable {
    let snapshot: HSVSimSnapshot
    let round: Int
    let target: [HSVFixture]
    let prerequisites: [HSVFixture]
    static func make(_ source: HSVSimSnapshot, now: Date) throws -> HSVSimPlan {
        try HSVSimRules.validate(source.table, league: source.league)
        guard Set(source.fixtures.map(\.id)).count == source.fixtures.count else {
            throw HSVAnalysisError.problem("Doppelte Spiel-IDs im Saisonbestand; Simulation gestoppt.")
        }
        let grouped = Dictionary(grouping: source.fixtures.filter { $0.round != nil }, by: { $0.round! })
        let future = grouped.keys.sorted().filter { round in
            grouped[round]!.allSatisfy { !$0.finished && $0.kickoff.map { $0 > now } == true }
        }
        guard let round = future.first, let target = grouped[round] else {
            throw HSVAnalysisError.problem("Keine vollständig zukünftige, noch nicht begonnene Runde zuordenbar.")
        }
        let teams = target.flatMap { [OpenLigaIdentity.canonical($0.home), OpenLigaIdentity.canonical($0.away)] }
        guard target.count == source.league.gamesPerRound, Set(teams).count == source.league.teamCount,
              Set(teams) == Set(source.table.map { OpenLigaIdentity.canonical($0.name) }) else {
            throw HSVAnalysisError.problem("Nächste zukünftige Runde unvollständig: \(source.league.gamesPerRound) Partien und alle \(source.league.teamCount) Vereine erforderlich. Keine spätere Runde stillschweigend gewählt.")
        }
        let start = target.compactMap(\.kickoff).min()!, end = target.compactMap(\.kickoff).max()!
        guard end.timeIntervalSince(start) <= 10 * 86400 else {
            throw HSVAnalysisError.problem("Zielrunde über mehr als zehn Tage gestreckt; keine einfache Ein-Runden-Simulation.")
        }
        let targetIDs = Set(target.map(\.id))
        let other = source.fixtures.filter { !$0.finished && !targetIDs.contains($0.id) }
        guard !other.contains(where: { $0.kickoff == nil && ($0.round ?? .max) < round }) else {
            throw HSVAnalysisError.problem("Frühere offene Runde enthält undatierte Spiele; Zusatzannahmen nicht sicher abgrenzbar.")
        }
        return HSVSimPlan(snapshot: source, round: round,
            target: target.sorted { ($0.kickoff!, $0.id) < ($1.kickoff!, $1.id) },
            prerequisites: other.filter { $0.kickoff.map { $0 <= end } == true }
                .sorted { ($0.kickoff!, $0.id) < ($1.kickoff!, $1.id) })
    }
}
struct HSVSimGame: Sendable { let id: Int; let home: Int; let away: Int }
struct HSVSimContext: Sendable {
    let table: [HSVTableTeam]
    let points: [Int]
    let played: [Int]
    let games: [HSVSimGame]
    let hsv: Int
    let baseline: HSVSimProjection
    let beforeTarget: HSVSimProjection
    var league: HSVSimLeague = .men
}
struct HSVSimRow: Identifiable, Sendable {
    let name: String
    let points: Int
    let played: Int
    let gained: Int
    let bestRank: Int
    let worstRank: Int
    let sourceOrder: Int
    var id: String { OpenLigaIdentity.canonical(name) }
    var rankText: String { bestRank == worstRank ? String(bestRank) : "\(bestRank)–\(worstRank)" }
}
struct HSVSimEvaluation: Sendable { let projection: HSVSimProjection; let rows: [HSVSimRow] }
struct HSVSimOptimum: Sendable {
    let choices: [Int: HSVSimOutcome]
    let projection: HSVSimProjection
    let examined: Int
    let equivalents: Int
}

struct HSVSimRebasedInput {
    let assumptions: [Int: HSVSimOutcome]
    let manual: Set<Int>
    let choices: [Int: HSVSimOutcome]
    let locked: Set<Int>
    let dropped: Int
}
enum HSVSimInputRebase {
    static func apply(plan: HSVSimPlan, oldAssumptions: [Int: HSVSimOutcome], manual: Set<Int>,
                      oldChoices: [Int: HSVSimOutcome], locked: Set<Int>, preserve: Bool) -> HSVSimRebasedInput {
        let priorIDs = Set(plan.prerequisites.map(\.id)), targetIDs = Set(plan.target.map(\.id))
        var assumptions = plan.snapshot.liveDefaults.filter { priorIDs.contains($0.key) }
        var overrides: [Int: HSVSimOutcome] = [:]
        if preserve {
            overrides = oldAssumptions.filter { manual.contains($0.key) }
            for (id, value) in oldChoices where locked.contains(id) { overrides[id] = value }
        }
        for (id, value) in overrides where priorIDs.contains(id) { assumptions[id] = value }
        let target = overrides.filter { targetIDs.contains($0.key) }
        return HSVSimRebasedInput(assumptions: assumptions, manual: Set(overrides.keys).intersection(priorIDs),
            choices: target, locked: Set(target.keys), dropped: Set(overrides.keys).subtracting(priorIDs.union(targetIDs)).count)
    }
}
