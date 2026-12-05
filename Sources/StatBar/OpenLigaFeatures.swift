import Foundation

/// Derivations use only supplied OpenLigaDB snapshots, never another provider.
enum OpenLigaFeatures {
    static func previousGames(for teamID: Int, before: Date, excluding: Int, in games: [OLGame]) -> [OLGame] {
        games.filter { game in
            game.matchID != excluding && game.matchIsFinished && game.score != nil
                && (game.team1.teamId == teamID || game.team2.teamId == teamID)
                && game.kickoff.map { $0 < before } == true
        }.sorted { a, b in
            if a.kickoff != b.kickoff { return (a.kickoff ?? .distantPast) > (b.kickoff ?? .distantPast) }
            return a.matchID > b.matchID
        }
    }

    static func outcome(_ game: OLGame, for teamID: Int) -> FormResult.Outcome {
        guard let score = game.score, game.matchIsFinished,
              game.team1.teamId == teamID || game.team2.teamId == teamID else { return .unknown }
        let ours = game.team1.teamId == teamID ? score.0 : score.1
        let theirs = game.team1.teamId == teamID ? score.1 : score.0
        if ours == theirs { return .draw }
        return ours > theirs ? .win : .loss
    }

    static func form(teamID: Int, name: String, before: Date, excluding: Int, games: [OLGame]) -> FormGuide {
        let results = previousGames(for: teamID, before: before, excluding: excluding, in: games)
            .prefix(5).map { game in
                let score = game.score!
                let date = game.kickoff?.formatted(date: .abbreviated, time: .omitted) ?? ""
                return FormResult(id: "oldb:\(game.matchID)", outcome: outcome(game, for: teamID),
                    summary: "\(game.team1.teamName) \(score.0):\(score.1) \(game.team2.teamName) · \(date)")
            }
        return FormGuide(team: name, results: results)
    }

    static func headToHead(homeID: Int, awayID: Int, before: Date, excluding: Int, games: [OLGame]) -> [HeadToHeadGame] {
        previousGames(for: homeID, before: before, excluding: excluding, in: games)
            .filter { $0.team1.teamId == awayID || $0.team2.teamId == awayID }
            .prefix(5).map { game in
                let score = game.score!
                return HeadToHeadGame(id: "oldb:\(game.matchID)",
                    date: game.kickoff?.formatted(date: .abbreviated, time: .omitted) ?? "",
                    line: "\(game.team1.teamName) \(score.0):\(score.1) \(game.team2.teamName)",
                    outcome: outcome(game, for: homeID))
            }
    }

    static func highlight(_ rows: [StandingsRow], teams: [String]) -> [StandingsRow] {
        rows.map { row in
            StandingsRow(rank: row.rank, team: row.team, played: row.played, record: row.record,
                goalDiff: row.goalDiff, points: row.points,
                isMatchTeam: teams.contains { OpenLigaIdentity.same($0, row.team) },
                isProvisionalLive: row.isProvisionalLive, isLiveProjection: row.isLiveProjection, tableNote: row.tableNote, liveScore: row.liveScore, goalsFor: row.goalsFor, goalsAgainst: row.goalsAgainst,
                tableFetchedAt: row.tableFetchedAt, isTableFresh: row.isTableFresh)
        }
    }

    /// This is a scheduled-time reminder, NOT evidence that play has begun.
    static func shouldRemind(_ match: Match, now: Date) -> Bool {
        guard !match.isFinal, !match.isLive, !match.hasReportedScore,
              !match.hasUnconfirmedStatus, let kickoff = match.kickoff else { return false }
        let remaining = kickoff.timeIntervalSince(now)
        return remaining > 0 && remaining <= 300
    }

    static func shouldNotifyScore(previous: Match, current: Match) -> Bool {
        guard previous.matchID == current.matchID, current.hasReportedScore, !current.isFinal,
              !current.detail.contains("Abruf fehlgeschlagen") else { return false }
        if previous.hasReportedScore {
            return previous.homeScore != current.homeScore || previous.awayScore != current.awayScore
        }
        // First observed nonzero score is a new report, not proof of a just-scored goal.
        return current.homeScore > 0 || current.awayScore > 0
    }
}
