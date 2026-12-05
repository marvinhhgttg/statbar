import Foundation

struct BoardConfiguration: Codable, Equatable {
    var notchEnabled = true
    var notchWidth: Double = 106
    var notchGap: Double = 2
    var showTeamCodes = true
    var rotate = false
    var rotationSeconds: Double = 10
    var prioritizeChanges = false
    var cleanupFinished = false
    var retentionMinutes: Double = 10
}

struct PinnedGame: Codable, Equatable, Identifiable {
    var match: Match
    var finishedSeenAt: Date?
    var id: String { match.matchID }
}

struct SourceFetchHealth: Equatable, Sendable, Identifiable {
    let path: String
    let lastSuccess: Date?
    let lastAttempt: Date?
    let stale: Bool
    var id: String { path }
}

struct ClubBoardItem: Identifiable {
    let team: Team
    let leagueID: String?
    let matches: [Match]
    let row: StandingsRow?
    var id: String { team.id }
    var results: [Match] {
        matches.filter { $0.isFinal && $0.hasReportedScore && ($0.kickoff ?? .distantFuture) <= Date() }
            .sorted { ($0.kickoff ?? .distantPast) > ($1.kickoff ?? .distantPast) }
    }
    var fixtures: [Match] {
        matches.filter { !$0.isFinal && ($0.kickoff ?? .distantPast) > Date() }
            .sorted { ($0.kickoff ?? .distantFuture) < ($1.kickoff ?? .distantFuture) }
    }
    func outcome(_ match: Match) -> FormResult.Outcome {
        guard match.isFinal, match.hasReportedScore else { return .unknown }
        let home = OpenLigaIdentity.same(team.name, match.homeTeam)
        let ours = home ? match.homeScore : match.awayScore
        let theirs = home ? match.awayScore : match.homeScore
        return ours == theirs ? .draw : (ours > theirs ? .win : .loss)
    }
}

enum MatchBoardLogic {
    static func nextID(ids: [String], current: String?) -> String? {
        guard !ids.isEmpty else { return nil }
        guard let current, let index = ids.firstIndex(of: current) else { return ids.first }
        return ids[(index + 1) % ids.count]
    }
    static func clean(_ pins: [PinnedGame], now: Date, enabled: Bool, minutes: Double) -> [PinnedGame] {
        guard enabled else { return pins }
        return pins.filter {
            guard $0.match.isFinal, let seen = $0.finishedSeenAt else { return true }
            return now.timeIntervalSince(seen) < max(1, minutes) * 60
        }
    }
    static func label(_ match: Match) -> String {
        if match.hasReportedScore { return "\(match.homeScore):\(match.awayScore)" }
        if match.hasUnconfirmedStatus { return "Stand offen" }
        return match.kickoff?.formatted(date: .abbreviated, time: .shortened) ?? "Termin offen"
    }
    static func state(_ match: Match) -> String {
        if match.isFinal { return "Endstand" }
        if match.hasReportedScore { return "Gemeldeter Stand · Live-Status unbestätigt" }
        if match.hasUnconfirmedStatus { return "Status offen" }
        return "Geplant · tatsächlicher Anstoß unbestätigt"
    }
    static func sourceUpdate(_ match: Match) -> String? {
        guard let range = match.detail.range(of: "Quellenstand ") else { return nil }
        let value = String(match.detail[range.upperBound...]).components(separatedBy: " · ").first ?? ""
        return value.isEmpty ? nil : value
    }
}
