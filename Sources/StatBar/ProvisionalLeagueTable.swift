import Foundation

/// A projection of reported scores, never a confirmation of kickoff or continuous play.
enum ProvisionalLeagueTable {
    struct Totals {
        var played = 0, won = 0, draw = 0, lost = 0, goals = 0, against = 0, points = 0
        mutating func add(ours: Int, theirs: Int) {
            played += 1; goals += ours; against += theirs
            if ours > theirs { won += 1; points += 3 }
            else if ours == theirs { draw += 1; points += 1 }
            else { lost += 1 }
        }
    }
    static func candidates(_ games: [OLGame], now: Date) -> [OLGame] {
        games.filter {
            guard !$0.matchIsFinished, let kickoff = $0.kickoff, let score = $0.score,
                  score.0 >= 0, score.1 >= 0 else { return false }
            let elapsed = now.timeIntervalSince(kickoff)
            return elapsed >= 0 && elapsed <= 150 * 60
        }
    }
    static func rows(base: [OLTableRow], games: [OLGame], now: Date,
                     fresh: Bool, highlight: String? = nil) -> [StandingsRow] {
        var note = fresh ? "Quellentabelle · keine zeitlich zuordenbaren Zwischenstände."
            : "Datenstand nicht frisch bestätigt · Quellentabelle, keine Live-Fortschreibung."
        let active = fresh ? candidates(games, now: now) : []
        let activeIDs = Set(active.flatMap { [$0.team1.teamId, $0.team2.teamId] })
        var liveScores: [Int: ProvisionalLiveScore] = [:]
        // An ambiguous team-to-game assignment must never get a colored result.
        if activeIDs.count == active.count * 2 && Set(active.map(\.matchID)).count == active.count {
            for game in active {
                guard let score = game.score else { continue }
                liveScores[game.team1.teamId] = ProvisionalLiveScore(home: score.0, away: score.1, isHomeTeam: true)
                liveScores[game.team2.teamId] = ProvisionalLiveScore(home: score.0, away: score.1, isHomeTeam: false)
            }
        }

        func render(_ items: [(OLTableRow, Totals)], projected: Bool) -> [StandingsRow] {
            items.enumerated().map { index, item in
                let (row, total) = item
                let difference = total.goals - total.against
                return StandingsRow(rank: String(index + 1), team: row.teamName,
                    played: String(total.played), record: "\(total.won)-\(total.draw)-\(total.lost)",
                    goalDiff: difference > 0 ? "+\(difference)" : String(difference), points: String(total.points),
                    isMatchTeam: highlight.map { OpenLigaIdentity.same($0, row.teamName) } ?? false,
                    isProvisionalLive: liveScores[row.teamInfoId] != nil, isLiveProjection: projected, tableNote: note, liveScore: liveScores[row.teamInfoId],
                    goalsFor: (projected || row.goals != nil) ? total.goals : nil,
                    goalsAgainst: (projected || row.opponentGoals != nil) ? total.against : nil)
            }
        }
        func sourceRows() -> [StandingsRow] {
            render(base.map { row in
                var total = Totals()
                total.played = row.matches; total.won = row.won; total.draw = row.draw; total.lost = row.lost
                total.points = row.points; total.goals = row.goals ?? max(0, row.goalDiff)
                total.against = total.goals - row.goalDiff
                return (row, total)
            }, projected: false)
        }
        guard fresh, !active.isEmpty else { return sourceRows() }
        note = "Quellentabelle · Zwischenstände nicht zusätzlich eingerechnet: Basisabgleich nicht eindeutig."
        guard Set(base.map(\.teamInfoId)).count == base.count,
              Set(games.map(\.matchID)).count == games.count,
              activeIDs.count == active.count * 2 else { return sourceRows() }
        var completed: [Int: Totals] = [:]
        for game in games where game.matchIsFinished {
            guard let score = game.score, score.0 >= 0, score.1 >= 0 else { return sourceRows() }
            completed[game.team1.teamId, default: Totals()].add(ours: score.0, theirs: score.1)
            completed[game.team2.teamId, default: Totals()].add(ours: score.1, theirs: score.0)
        }
        func agrees(_ total: Totals, _ row: OLTableRow) -> Bool {
            total.played == row.matches && total.won == row.won && total.draw == row.draw
                && total.lost == row.lost && total.goals - total.against == row.goalDiff
                && (row.goals.map { $0 == total.goals } ?? true)
                && (row.opponentGoals.map { $0 == total.against } ?? true)
                && row.points <= total.points
        }
        var inclusive = completed
        for game in active {
            guard let score = game.score else { return sourceRows() }
            inclusive[game.team1.teamId, default: Totals()].add(ours: score.0, theirs: score.1)
            inclusive[game.team2.teamId, default: Totals()].add(ours: score.1, theirs: score.0)
        }
        var projected: [Int: Totals] = [:]
        var alreadyIncluded: [Int: Bool] = [:]
        for row in base {
            let before = completed[row.teamInfoId] ?? Totals()
            let during = inclusive[row.teamInfoId] ?? before
            let total: Totals
            if agrees(before, row) { total = before; alreadyIncluded[row.teamInfoId] = false }
            else if agrees(during, row) { total = during; alreadyIncluded[row.teamInfoId] = true }
            else { return sourceRows() }
            var adjusted = total
            adjusted.points = row.points // Preserve source deductions, never add them back.
            projected[row.teamInfoId] = adjusted
        }
        for game in active {
            guard let homeIncluded = alreadyIncluded[game.team1.teamId],
                  let awayIncluded = alreadyIncluded[game.team2.teamId], homeIncluded == awayIncluded,
                  let score = game.score else { return sourceRows() }
            // Some getbltable responses already include reported in-progress scores.
            if !homeIncluded {
                projected[game.team1.teamId]!.add(ours: score.0, theirs: score.1)
                projected[game.team2.teamId]!.add(ours: score.1, theirs: score.0)
            }
        }
        let sourceOrder = Dictionary(uniqueKeysWithValues: base.enumerated().map { ($0.element.teamInfoId, $0.offset) })
        let ordered = base.map { ($0, projected[$0.teamInfoId]!) }.sorted { a, b in
            if a.1.points != b.1.points { return a.1.points > b.1.points }
            let ad = a.1.goals - a.1.against, bd = b.1.goals - b.1.against
            if ad != bd { return ad > bd }
            if a.1.goals != b.1.goals { return a.1.goals > b.1.goals }
            return sourceOrder[a.0.teamInfoId]! < sourceOrder[b.0.teamInfoId]!
        }
        note = "Vorläufige Live-Tabelle aus gemeldeten Zwischenständen; bereits enthaltene Spiele zählen nicht doppelt. Bei gleichem Punkt-, Tordifferenz- und Torwert bleibt die Quellenreihenfolge bestehen."
        return render(ordered, projected: true)
    }
}
