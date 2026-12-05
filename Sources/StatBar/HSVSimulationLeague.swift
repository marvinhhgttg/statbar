import Foundation

// StatBar simulator league switch v1
// Simulation rules are separate from the existing men's AI/report models.
enum HSVSimLeague: String, CaseIterable, Codable, Sendable, Identifiable, Hashable {
    case men = "ger.1", women = "ger.1.w"
    var id: String { rawValue }
    var title: String { self == .men ? "HSV Männer" : "HSV Frauen" }
    var competition: String { self == .men ? "Bundesliga" : "Frauen-Bundesliga" }
    var shortcut: String { self == .men ? "bl1" : FrauenBundesliga.shortcut }
    var teamCount: Int { self == .men ? 18 : 14 }
    var gamesPerRound: Int { teamCount / 2 }
    var maxPlayed: Int { 2 * (teamCount - 1) }
    var hsvName: String { self == .men ? "Hamburger SV" : FrauenBundesliga.hsvName }
    var comparisonRanks: [Int] { self == .men ? [16, 17, 18] : [13, 14] }
    var boundary: Int { comparisonRanks[0] }
    var priorityDescription: String {
        "Priorität: " + HSVFanMath.policy(goal: .safety, boundary: boundary, teamCount: teamCount) + "."
    }
    func involves(_ fixture: HSVFixture) -> Bool {
        OpenLigaIdentity.same(fixture.home, hsvName) || OpenLigaIdentity.same(fixture.away, hsvName)
    }
}
struct HSVSimProjection: Equatable, Sendable, Identifiable {
    let label: String
    let hsvPoints: Int
    let league: HSVSimLeague
    let gaps: [Int]
    let bestRank: Int
    let worstRank: Int
    var id: String { label }
    var primaryGap: Int { gaps[0] }
    var priority: [Int] {
        HSVFanMath.priority21(gap: gaps[0], best: bestRank, worst: worstRank, points: hsvPoints,
            lower: Array(gaps.dropFirst()), climb: false)
    }
    var rankText: String { bestRank == worstRank ? "\(bestRank)" : "\(bestRank)–\(worstRank)" }
    func gap(at rank: Int) -> Int? { league.comparisonRanks.firstIndex(of: rank).map { gaps[$0] } }
    // Compatibility for existing men's simulator tests, never a fabricated women's Δ16.
    var gap16: Int? { gap(at: 16) }
    var gap17: Int? { gap(at: 17) }
    var gap18: Int? { gap(at: 18) }
}
enum HSVSimRules {
    static func validate(_ table: [HSVTableTeam], league: HSVSimLeague) throws {
        guard table.count == league.teamCount,
              Set(table.map { OpenLigaIdentity.canonical($0.name) }).count == league.teamCount,
              Set(table.map(\.rank)) == Set(1...league.teamCount),
              table.allSatisfy({ $0.played >= 0 && $0.played <= league.maxPlayed && !$0.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }),
              table.contains(where: { OpenLigaIdentity.same($0.name, league.hsvName) }) else {
            throw HSVAnalysisError.problem("Keine vollständige \(league.teamCount)er-Tabelle der \(league.competition) mit \(league.title) verfügbar.")
        }
        let ordered = table.sorted { $0.rank < $1.rank }
        guard zip(ordered, ordered.dropFirst()).allSatisfy({ $0.0.points >= $0.1.points }) else {
            throw HSVAnalysisError.problem("Quelltabelle ist zwischen Rang und Punkten widersprüchlich.")
        }
    }
    static func projection(_ points: [Int], hsv: Int, label: String, league: HSVSimLeague) throws -> HSVSimProjection {
        guard points.count == league.teamCount, points.indices.contains(hsv) else {
            throw HSVAnalysisError.problem("Punktetabelle passt nicht zur gewählten Simulationsliga.")
        }
        let ordered = points.sorted(by: >), ours = points[hsv]
        return HSVSimProjection(label: label, hsvPoints: ours, league: league,
            gaps: league.comparisonRanks.map { ours - ordered[$0 - 1] },
            bestRank: 1 + points.filter { $0 > ours }.count, worstRank: points.filter { $0 >= ours }.count)
    }
}
