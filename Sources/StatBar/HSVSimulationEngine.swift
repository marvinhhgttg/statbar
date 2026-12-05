import Foundation

// StatBar simulator live basis v2
enum HSVSimEngine {
    private static func projection(_ points: [Int], hsv: Int, label: String, league: HSVSimLeague) throws -> HSVSimProjection {
        try HSVSimRules.projection(points, hsv: hsv, label: label, league: league)
    }
    static func compile(_ plan: HSVSimPlan, assumptions: [Int: HSVSimOutcome]) throws -> HSVSimContext {
        let table = plan.snapshot.table, league = plan.snapshot.league
        try HSVSimRules.validate(table, league: league)
        let closed = plan.snapshot.completedTable ?? table
        try HSVSimRules.validate(closed, league: league)
        let closedByName = Dictionary(uniqueKeysWithValues: closed.map { (OpenLigaIdentity.canonical($0.name), $0) })
        let names = table.map { OpenLigaIdentity.canonical($0.name) }
        guard Set(names) == Set(closedByName.keys),
              let hsv = names.firstIndex(of: OpenLigaIdentity.canonical(league.hsvName)) else {
            throw HSVAnalysisError.problem("Live- und bereinigte Basis enthalten unterschiedliche Vereine.")
        }
        let all = plan.prerequisites + plan.target
        guard Set(all.map(\.id)).count == all.count, all.allSatisfy({ !$0.finished }),
              Set(assumptions.keys) == Set(plan.prerequisites.map(\.id)), plan.target.count == league.gamesPerRound else {
            throw HSVAnalysisError.problem("Zusatzannahmen unvollständig oder Spiel doppelt/beendet.")
        }
        func reference(_ fixture: HSVFixture) throws -> HSVSimGame {
            guard let home = names.firstIndex(of: OpenLigaIdentity.canonical(fixture.home)),
                  let away = names.firstIndex(of: OpenLigaIdentity.canonical(fixture.away)), home != away else {
                throw HSVAnalysisError.problem("Partie nicht eindeutig zwei Vereinen zuordenbar.")
            }
            return HSVSimGame(id: fixture.id, home: home, away: away)
        }
        let games = try plan.target.map(reference)
        guard Set(games.flatMap { [$0.home, $0.away] }).count == league.teamCount else {
            throw HSVAnalysisError.problem("Verein mehrfach in der Zielrunde.")
        }
        // Source display can be live-inclusive. Calculation starts only from its completed component.
        var points = names.map { closedByName[$0]!.points }, played = names.map { closedByName[$0]!.played }
        let baseline = try projection(table.map(\.points), hsv: hsv,
            label: plan.snapshot.liveBasis ? "Live-Basis: gemeldete Stände bleiben so" : "Basis abgeschlossener Spiele", league: league)
        for fixture in plan.prerequisites {
            let game = try reference(fixture), outcome = assumptions[fixture.id]!
            points[game.home] += outcome.homePoints; points[game.away] += outcome.awayPoints
            played[game.home] += 1; played[game.away] += 1
        }
        guard played.allSatisfy({ $0 >= 0 && $0 < league.maxPlayed }) else {
            throw HSVAnalysisError.problem("Spielanzahl passt nicht zu einer weiteren Bundesliga-Runde.")
        }
        return HSVSimContext(table: table, points: points, played: played, games: games, hsv: hsv, baseline: baseline,
            beforeTarget: try projection(points, hsv: hsv, label: "Mit deinen offenen Spielannahmen", league: league), league: league)
    }
    static func evaluate(_ context: HSVSimContext, choices: [Int: HSVSimOutcome]) throws -> HSVSimEvaluation {
        guard Set(choices.keys) == Set(context.games.map(\.id)) else {
            throw HSVAnalysisError.problem("Für jede Zielpartie genau eine Auswahl erforderlich.")
        }
        var points = context.points, played = context.played
        for game in context.games {
            let outcome = choices[game.id]!
            points[game.home] += outcome.homePoints; points[game.away] += outcome.awayPoints
            played[game.home] += 1; played[game.away] += 1
        }
        let result = try projection(points, hsv: context.hsv, label: "Deine Simulation", league: context.league)
        let rows = context.table.indices.map { index in
            HSVSimRow(name: context.table[index].name, points: points[index], played: played[index],
                gained: points[index] - context.table[index].points,
                bestRank: 1 + points.filter { $0 > points[index] }.count,
                worstRank: points.filter { $0 >= points[index] }.count, sourceOrder: index)
        }.sorted { $0.points == $1.points ? $0.sourceOrder < $1.sourceOrder : $0.points > $1.points }
        return HSVSimEvaluation(projection: result, rows: rows)
    }
    static func optimize(_ context: HSVSimContext, locks: [Int: HSVSimOutcome]) throws -> HSVSimOptimum {
        guard context.games.count == context.league.gamesPerRound, Set(locks.keys).isSubset(of: Set(context.games.map(\.id))) else {
            throw HSVAnalysisError.problem("Fixierungen passen nicht zur Zielrunde.")
        }
        var points = context.points, choices = [HSVSimOutcome](repeating: .draw, count: context.games.count)
        var bestChoices = choices
        var best: HSVSimProjection?
        var examined = 0, equivalents = 0
        func visit(_ index: Int) throws {
            if examined % 512 == 0 { try Task.checkCancellation() }
            if index == context.games.count {
                examined += 1
                let candidate = try projection(points, hsv: context.hsv, label: "Optimum unter deinen Vorgaben", league: context.league)
                if best == nil || HSVAnalysisMath.better(candidate.priority, than: best!.priority) {
                    best = candidate; bestChoices = choices; equivalents = 1
                } else if candidate.priority == best!.priority { equivalents += 1 }
                return
            }
            let game = context.games[index]
            for outcome in locks[game.id].map({ [$0] }) ?? HSVSimOutcome.allCases {
                choices[index] = outcome
                points[game.home] += outcome.homePoints; points[game.away] += outcome.awayPoints
                try visit(index + 1)
                points[game.home] -= outcome.homePoints; points[game.away] -= outcome.awayPoints
            }
        }
        try visit(0)
        guard let best else { throw HSVAnalysisError.problem("Kein zulässiges Ergebnispaket.") }
        let result = Dictionary(uniqueKeysWithValues: context.games.indices.map { (context.games[$0].id, bestChoices[$0]) })
        return HSVSimOptimum(choices: result, projection: best, examined: examined, equivalents: equivalents)
    }
}
