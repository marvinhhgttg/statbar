import Foundation

// StatBar simulator live basis v2
struct HSVSimLiveBasisResult {
    let completed: [HSVTableTeam]
    let live: [HSVTableTeam]
    let games: [HSVSimLiveGame]
    let note: String
}
enum HSVSimLiveBasisBuilder {
    typealias Totals = ProvisionalLeagueTable.Totals
    private static func agrees(_ total: Totals, _ row: OLTableRow) -> Bool {
        total.played == row.matches && total.won == row.won && total.draw == row.draw && total.lost == row.lost &&
            total.goals - total.against == row.goalDiff && row.points <= total.points &&
            (row.goals.map { $0 == total.goals } ?? true) && (row.opponentGoals.map { $0 == total.against } ?? true)
    }
    static func build(base: [OLTableRow], games: [OLGame], now: Date,
                      allowResultBased: Bool = false, league: HSVSimLeague = .men) throws -> HSVSimLiveBasisResult {
        guard base.count == league.teamCount, Set(base.map(\.teamInfoId)).count == league.teamCount,
              Set(base.map { OpenLigaIdentity.canonical($0.teamName) }).count == league.teamCount,
              !games.isEmpty, Set(games.map(\.matchID)).count == games.count else {
            throw HSVAnalysisError.problem("Unvollständige oder doppelte Vereins-/Spiel-IDs; keine Live-Basis.")
        }
        let ids = Set(base.map(\.teamInfoId))
        var completed = Dictionary(uniqueKeysWithValues: ids.map { ($0, Totals()) })
        for game in games where game.matchIsFinished {
            let final = (game.matchResults ?? []).filter { $0.resultTypeID == 2 || $0.resultTypeKind == "After90Minutes" }
                .max { ($0.resultOrderID ?? 0) < ($1.resultOrderID ?? 0) }
            guard let final, final.pointsTeam1 >= 0, final.pointsTeam2 >= 0,
                  ids.contains(game.team1.teamId), ids.contains(game.team2.teamId), game.team1.teamId != game.team2.teamId else {
                throw HSVAnalysisError.problem("Eindeutiges Endergebnis oder Vereinszuordnung fehlt: Spiel-ID \(game.matchID).")
            }
            completed[game.team1.teamId]!.add(ours: final.pointsTeam1, theirs: final.pointsTeam2)
            completed[game.team2.teamId]!.add(ours: final.pointsTeam2, theirs: final.pointsTeam1)
        }
        let active = ProvisionalLeagueTable.candidates(games, now: now)
        guard Set(active.flatMap { [$0.team1.teamId, $0.team2.teamId] }).count == active.count * 2,
              active.allSatisfy({ ids.contains($0.team1.teamId) && ids.contains($0.team2.teamId) }) else {
            throw HSVAnalysisError.problem("Mehrdeutige Zuordnung gemeldeter Zwischenstände; keine Live-Fortschreibung.")
        }
        var inclusive = completed
        for game in active {
            let score = game.score!
            inclusive[game.team1.teamId]!.add(ours: score.0, theirs: score.1)
            inclusive[game.team2.teamId]!.add(ours: score.1, theirs: score.0)
        }
        var included: [Int: Bool] = [:], offsets: [Int: Int] = [:]
        var problems: [String] = []
        for row in base {
            let before = completed[row.teamInfoId]!, during = inclusive[row.teamInfoId]!
            if agrees(before, row) { included[row.teamInfoId] = false; offsets[row.teamInfoId] = row.points - before.points }
            else if agrees(during, row) { included[row.teamInfoId] = true; offsets[row.teamInfoId] = row.points - during.points }
            else { problems.append("\(row.teamName): Quelle \(row.matches) Sp./\(row.points) Pkt.; beendet \(before.played)/\(before.points); mit Zwischenstand \(during.played)/\(during.points).") }
        }
        var extraNote = ""
        if !problems.isEmpty {
            guard allowResultBased else {
                throw HSVAnalysisError.problem("Quellentabelle passt weder zu Endständen noch zu zuordenbaren Zwischenständen.\n" + problems.prefix(4).joined(separator: "\n") + "\nErneut aktualisieren; optional geprüfte Ergebnisfortschreibung verwenden.")
            }
            let recovered = try HSVSimulationReconciliation.resolve(base: base, games: games, allowResultBased: true, league: league)
            let recoveredPoints = Dictionary(uniqueKeysWithValues: recovered.table.map { (OpenLigaIdentity.canonical($0.name), $0.points) })
            for row in base { offsets[row.teamInfoId] = recoveredPoints[OpenLigaIdentity.canonical(row.teamName)]! - completed[row.teamInfoId]!.points }
            extraNote = recovered.note ?? ""
        } else {
            for game in active {
                guard included[game.team1.teamId] == included[game.team2.teamId] else {
                    throw HSVAnalysisError.problem("Die Quelle zählt einen Zwischenstand nur für eine Seite. Kein gemeinsamer Datenstand; bitte erneut aktualisieren.")
                }
            }
        }
        // Always calculate from the completed ledger. Apply every reported live game exactly once.
        var closedAdjusted = completed, liveAdjusted = inclusive
        for id in ids {
            closedAdjusted[id]!.points += offsets[id] ?? 0
            liveAdjusted[id]!.points += offsets[id] ?? 0
        }
        let ordered = Dictionary(uniqueKeysWithValues: base.enumerated().map { ($0.element.teamInfoId, $0.offset) })
        func render(_ values: [Int: Totals]) throws -> [HSVTableTeam] {
            let sorted = base.sorted { left, right in
                let a = values[left.teamInfoId]!, b = values[right.teamInfoId]!
                if a.points != b.points { return a.points > b.points }
                let ad = a.goals - a.against, bd = b.goals - b.against
                if ad != bd { return ad > bd }
                if a.goals != b.goals { return a.goals > b.goals }
                return ordered[left.teamInfoId]! < ordered[right.teamInfoId]!
            }
            let result = sorted.enumerated().map { index, row -> HSVTableTeam in
                let total = values[row.teamInfoId]!
                return HSVTableTeam(name: row.teamName, points: total.points, played: total.played,
                    goalDifference: total.goals - total.against, rank: index + 1)
            }
            try HSVSimRules.validate(result, league: league); return result
        }
        let names = Dictionary(uniqueKeysWithValues: base.map { ($0.teamInfoId, $0.teamName) })
        let live = active.map { game in
            HSVSimLiveGame(id: game.matchID, home: names[game.team1.teamId]!, away: names[game.team2.teamId]!,
                homeScore: game.score!.0, awayScore: game.score!.1)
        }
        let note = "Vorläufige Live-Basis: gemeldete Zwischenstände als Bleibt-so-Annahme, tatsächlicher Laufend-Status unbestätigt (Zuordnung bis 150 Minuten ab geplantem Anstoß). Bereits enthaltene Beiträge werden nicht doppelt gezählt. Quellen-Punktkorrekturen bleiben erhalten. " + extraNote
        return HSVSimLiveBasisResult(completed: try render(closedAdjusted), live: try render(liveAdjusted), games: live, note: note)
    }
}
