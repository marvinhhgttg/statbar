import Foundation

struct HSVSimReconciled {
    let table: [HSVTableTeam]
    let note: String?
}
enum HSVSimulationReconciliation {
    private struct Ledger {
        var played = 0, won = 0, draw = 0, lost = 0, goals = 0, against = 0
        var points: Int { 3 * won + draw }
        var difference: Int { goals - against }
        mutating func add(ours: Int, theirs: Int) {
            played += 1; goals += ours; against += theirs
            if ours > theirs { won += 1 } else if ours == theirs { draw += 1 } else { lost += 1 }
        }
        func matches(_ row: OLTableRow) -> Bool {
            played == row.matches && points == row.points && won == row.won && draw == row.draw && lost == row.lost &&
                difference == row.goalDiff && (row.goals.map { $0 == goals } ?? true) &&
                (row.opponentGoals.map { $0 == against } ?? true)
        }
    }
    private static func finalScore(_ game: OLGame) throws -> (Int, Int) {
        let final = (game.matchResults ?? []).filter {
            $0.resultTypeID == 2 || $0.resultTypeKind == "After90Minutes"
        }.max { ($0.resultOrderID ?? 0) < ($1.resultOrderID ?? 0) }
        guard let final, final.pointsTeam1 >= 0, final.pointsTeam2 >= 0 else {
            throw HSVAnalysisError.problem("Eindeutiges Endergebnis fehlt: \(game.team1.teamName) – \(game.team2.teamName), Spiel-ID \(game.matchID). Halbzeit-/Torlistenwerte werden nicht als Endstand eingesetzt.")
        }
        return (final.pointsTeam1, final.pointsTeam2)
    }
    private static func ledger(_ games: [OLGame], teams: Set<Int>) throws -> [Int: Ledger] {
        var output = Dictionary(uniqueKeysWithValues: teams.map { ($0, Ledger()) })
        for game in games {
            let home = game.team1.teamId, away = game.team2.teamId
            guard home != away, teams.contains(home), teams.contains(away) else {
                throw HSVAnalysisError.problem("Unbekannte oder doppelte Mannschaft in Spiel-ID \(game.matchID).")
            }
            let score = try finalScore(game)
            output[home]!.add(ours: score.0, theirs: score.1)
            output[away]!.add(ours: score.1, theirs: score.0)
        }
        return output
    }
    static func resolve(base: [OLTableRow], games: [OLGame], allowResultBased: Bool, league: HSVSimLeague = .men) throws -> HSVSimReconciled {
        guard base.count == league.teamCount, Set(base.map(\.teamInfoId)).count == league.teamCount,
              Set(base.map { OpenLigaIdentity.canonical($0.teamName) }).count == league.teamCount,
              !games.isEmpty, Set(games.map(\.matchID)).count == games.count else {
            throw HSVAnalysisError.problem("Unvollständige Tabelle/Saison oder doppelte Vereins-/Spiel-IDs. Keine Simulation.")
        }
        let source = base.enumerated().map { index, row in
            HSVTableTeam(name: row.teamName, points: row.points, played: row.matches, goalDifference: row.goalDiff, rank: index + 1)
        }
        try HSVSimRules.validate(source, league: league)
        let teams = Set(base.map(\.teamInfoId))
        let finished = games.filter(\.matchIsFinished)
        let full = try ledger(finished, teams: teams)
        let different = base.filter { !full[$0.teamInfoId]!.matches($0) }
        if different.isEmpty { return HSVSimReconciled(table: source, note: nil) }
        let lines = different.prefix(5).map { row -> String in
            let value = full[row.teamInfoId]!
            return "\(row.teamName): Tabelle \(row.matches) Sp./\(row.points) Pkt.; Endstände \(value.played) Sp./\(value.points) Pkt.; TD \(row.goalDiff)/\(value.difference)."
        }
        let detail = lines.joined(separator: "\n") + (different.count > 5 ? "\nWeitere Abweichungen: \(different.count - 5)." : "")
        guard allowResultBased else {
            throw HSVAnalysisError.problem("Quellentabelle und Endstände weichen ab:\n\(detail)\nOptional ‚Ergebnisbasis verwenden‘ wählen. Das wird nur nach vollständigem Nachweis einer fortschreibbaren Tabellenbasis freigegeben; die echte Tabelle bleibt unverändert.")
        }
        // Prove an exact, mutually consistent earlier match set. Never ignore arbitrary point differences.
        guard finished.allSatisfy({ $0.kickoff != nil }) else {
            throw HSVAnalysisError.problem("Für eine Ergebnisfortschreibung fehlen Termine abgeschlossener Spiele. Keine frühere Tabellenbasis erfunden.\n\(detail)")
        }
        var includedByTeam: [Int: Set<Int>] = [:]
        for row in base {
            let own = finished.filter { $0.team1.teamId == row.teamInfoId || $0.team2.teamId == row.teamInfoId }
                .sorted { ($0.kickoff!, $0.matchID) < ($1.kickoff!, $1.matchID) }
            guard row.matches >= 0, own.count >= row.matches else {
                throw HSVAnalysisError.problem("Die Tabelle enthält mehr Spiele als die vorhandenen Endstände. Fehlende Spiele werden nicht rekonstruiert.\n\(detail)")
            }
            includedByTeam[row.teamInfoId] = Set(own.prefix(row.matches).map(\.matchID))
        }
        var oldGames: [OLGame] = []
        var added: [OLGame] = []
        for game in finished {
            let home = includedByTeam[game.team1.teamId]!.contains(game.matchID)
            let away = includedByTeam[game.team2.teamId]!.contains(game.matchID)
            guard home == away else {
                throw HSVAnalysisError.problem("Tabellenbasis lässt sich nicht für beide Seiten derselben Spiele bestätigen. Keine Ergebnisfortschreibung.\n\(detail)")
            }
            if home { oldGames.append(game) } else { added.append(game) }
        }
        let old = try ledger(oldGames, teams: teams)
        guard !added.isEmpty, base.allSatisfy({ old[$0.teamInfoId]!.matches($0) }) else {
            throw HSVAnalysisError.problem("Keine exakt passende frühere Tabellenbasis nachweisbar. Möglich sind korrigierte Ergebnisse, Punktabzüge oder Quelldefekte. Diese werden nicht übergangen.\n\(detail)")
        }
        let ordered = base.enumerated().sorted { left, right in
            let a = full[left.element.teamInfoId]!, b = full[right.element.teamInfoId]!
            if a.points != b.points { return a.points > b.points }
            if a.difference != b.difference { return a.difference > b.difference }
            if a.goals != b.goals { return a.goals > b.goals }
            return left.offset < right.offset
        }
        let table = ordered.enumerated().map { position, pair -> HSVTableTeam in
            let value = full[pair.element.teamInfoId]!
            return HSVTableTeam(name: pair.element.teamName, points: value.points, played: value.played,
                goalDifference: value.difference, rank: position + 1)
        }
        try HSVSimRules.validate(table, league: league)
        let note = "ERGEBNISBASIERTE SIMULATORBASIS: Die Quellentabelle passt exakt zu einem früheren Satz beendeter Spiele. \(added.count) weitere ausdrücklich beendet gemeldete Partien sind anhand ihrer Endstände nachgetragen – keine Live-Zwischenstände. Nur die Simulation nutzt diese Rechnung; die echte Tabelle bleibt unverändert. Neuere administrative Wertungen/Punktabzüge sind damit nicht bestätigt."
        return HSVSimReconciled(table: table, note: note)
    }
}
