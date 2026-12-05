import Foundation

enum HSVRestMath {
    /// Shared points-only projection; callers cannot create an out-of-range table.
    static func simulationProjection(_ points: [Int], hsv: Int, label: String) throws -> HSVProjection {
        guard points.count == 18, points.indices.contains(hsv) else {
            throw HSVAnalysisError.problem("Ungültige 18er-Punktetabelle für die Simulation.")
        }
        return pointProjection(points, hsv: hsv, label: label)
    }

    /// No historical table is invented. Every club must match the finished season results.
    static func tableIsAccountedFor(_ table: [HSVTableTeam], season: [Match]) -> Bool {
        guard !season.isEmpty, table.count == 18,
              Set(season.map(\.matchID)).count == season.count,
              !season.contains(where: { $0.detail.contains("Abruf fehlgeschlagen") }) else { return false }
        return table.allSatisfy { team in
            let games = season.filter { $0.isFinal && $0.hasReportedScore &&
                (OpenLigaIdentity.same($0.homeTeam, team.name) || OpenLigaIdentity.same($0.awayTeam, team.name)) }
            guard games.count == team.played else { return false }
            let points = games.reduce(0) { total, game in
                let home = OpenLigaIdentity.same(game.homeTeam, team.name)
                let ours = home ? game.homeScore : game.awayScore
                let theirs = home ? game.awayScore : game.homeScore
                return total + (ours == theirs ? 1 : (ours > theirs ? 3 : 0))
            }
            return points == team.points
        }
    }
    private static func pointProjection(_ points: [Int], hsv: Int, label: String) -> HSVProjection {
        let ordered = points.sorted(by: >)
        let ours = points[hsv]
        return HSVProjection(label: label, hsvPoints: ours, gap16: ours - ordered[15], gap17: ours - ordered[16],
            gap18: ours - ordered[17], bestRank: 1 + ordered.filter { $0 > ours }.count,
            worstRank: ordered.filter { $0 >= ours }.count)
    }
    private struct Accumulator {
        var count = 0
        var low = [Int](repeating: .max, count: 4)
        var high = [Int](repeating: .min, count: 4)
        var bestRank = Int.max
        var worstRank = Int.min
        mutating func add(_ projection: HSVProjection) {
            count += 1
            let values = [projection.hsvPoints, projection.gap16, projection.gap17, projection.gap18]
            for i in values.indices { low[i] = min(low[i], values[i]); high[i] = max(high[i], values[i]) }
            bestRank = min(bestRank, projection.bestRank)
            worstRank = max(worstRank, projection.worstRank)
        }
        var result: HSVOutcomeBounds {
            HSVOutcomeBounds(count: count, minHSV: low[0], maxHSV: high[0], min16: low[1], max16: high[1],
                min17: low[2], max17: high[2], min18: low[3], max18: high[3], bestRank: bestRank, worstRank: worstRank)
        }
    }
    struct EnumerationResult: Sendable {
        let bounds: HSVOutcomeBounds
        let conditional: [HSVConditionalBounds]
        let example: [HSVCombinationRow]
        let optimumCount: Int
    }
    static func enumerate(table: [HSVTableTeam], games: [HSVFixture], ownID: Int?) throws -> EnumerationResult {
        try HSVAnalysisMath.validate(table)
        guard games.count <= 10 else { throw HSVAnalysisError.problem("Mehr als zehn offene Partien: keine vollständige Kombination berechnet.") }
        guard Set(games.map(\.id)).count == games.count else { throw HSVAnalysisError.problem("Doppelte Spiel-IDs im Rundenbestand.") }
        let names = table.map { OpenLigaIdentity.canonical($0.name) }
        guard let hsv = names.firstIndex(of: OpenLigaIdentity.canonical("Hamburger SV")) else {
            throw HSVAnalysisError.problem("HSV fehlt.")
        }
        var homeIndices: [Int] = []
        var awayIndices: [Int] = []
        var used = Set<Int>()
        for game in games {
            guard !game.finished,
                  let home = names.firstIndex(of: OpenLigaIdentity.canonical(game.home)),
                  let away = names.firstIndex(of: OpenLigaIdentity.canonical(game.away)), home != away,
                  !used.contains(home), !used.contains(away) else {
                throw HSVAnalysisError.problem("Nicht eindeutig zuordenbarer Spieltag oder Verein mehrfach im offenen Rundenbestand.")
            }
            used.insert(home); used.insert(away)
            homeIndices.append(home); awayIndices.append(away)
        }
        let homePoints = [3, 1, 0]
        let awayPoints = [0, 1, 3]
        let labels = ["Heimsieg", "Unentschieden", "Auswärtssieg"]
        let ownIndex = games.firstIndex { $0.id == ownID && $0.involvesHSV }
        var points = table.map(\.points)
        var overall = Accumulator()
        var perOwn = [Accumulator(), Accumulator(), Accumulator()]
        var choices = [Int](repeating: 0, count: games.count)
        var bestChoices: [Int] = []
        var bestPriority: [Int]?
        var optimumCount = 0
        func visit(_ index: Int) throws {
            if overall.count % 512 == 0 { try Task.checkCancellation() }
            if index == games.count {
                let projection = pointProjection(points, hsv: hsv, label: "Kombination")
                overall.add(projection)
                if let ownIndex {
                    let choice = choices[ownIndex]
                    let home = homeIndices[ownIndex] == hsv
                    let ownChoice = home ? choice : 2 - choice
                    perOwn[ownChoice].add(projection)
                }
                if bestPriority == nil || HSVAnalysisMath.better(projection.priority, than: bestPriority!) {
                    bestPriority = projection.priority
                    bestChoices = choices
                    optimumCount = 1
                } else if projection.priority == bestPriority! { optimumCount += 1 }
                return
            }
            for choice in 0..<3 {
                choices[index] = choice
                points[homeIndices[index]] += homePoints[choice]
                points[awayIndices[index]] += awayPoints[choice]
                try visit(index + 1)
                points[homeIndices[index]] -= homePoints[choice]
                points[awayIndices[index]] -= awayPoints[choice]
            }
        }
        try visit(0)
        let ownLabels = ["HSV-Sieg", "HSV-Unentschieden", "HSV-Niederlage"]
        let conditional = perOwn.indices.compactMap { i -> HSVConditionalBounds? in
            perOwn[i].count > 0 ? HSVConditionalBounds(label: ownLabels[i], bounds: perOwn[i].result) : nil
        }
        let example = games.indices.map { HSVCombinationRow(fixture: games[$0], outcome: labels[bestChoices[$0]]) }
        return EnumerationResult(bounds: overall.result, conditional: conditional, example: example, optimumCount: optimumCount)
    }
    static func comparison(input: HSVAnalysisInput, previous: HSVPriorSnapshot?) -> HSVComparison? {
        guard let previous, let round = input.round, round == previous.input.round,
              input.season == previous.input.season, previous.input.assembledAt < input.assembledAt,
              let old = previous.input.table.first(where: { OpenLigaIdentity.same($0.name, "Hamburger SV") }),
              let new = input.table.first(where: { OpenLigaIdentity.same($0.name, "Hamburger SV") }),
              let old16 = previous.input.table.first(where: { $0.rank == 16 }),
              let new16 = input.table.first(where: { $0.rank == 16 }) else { return nil }
        return HSVComparison(previousAt: previous.input.assembledAt, oldPoints: old.points, newPoints: new.points,
            oldRank: old.rank, newRank: new.rank, oldGap16: old.points - old16.points, newGap16: new.points - new16.points,
            oldPlace16Points: old16.points, newPlace16Points: new16.points,
            oldPlace16Team: old16.name, newPlace16Team: new16.name)
    }
    static func finished(input: HSVAnalysisInput, previous: HSVPriorSnapshot?) -> [HSVFinishedSummary] {
        let names = input.table.map { OpenLigaIdentity.canonical($0.name) }
        let points = input.table.map(\.points)
        let hsv = names.firstIndex(of: OpenLigaIdentity.canonical("Hamburger SV"))
        return input.fixtures.filter(\.finished).map { game in
            let old = previous?.input.fixtures.first { $0.id == game.id }
            let isNew = old.map { !$0.finished }
            guard let hs = game.homeScore, let ascore = game.awayScore else {
                return HSVFinishedSummary(fixture: game, pointsText: "Endstand fehlt; keine Punktezuordnung", delta16Effect: nil, newSincePrevious: isNew)
            }
            let hp = hs == ascore ? 1 : (hs > ascore ? 3 : 0)
            let ap = hs == ascore ? 1 : (hs < ascore ? 3 : 0)
            var effect: Int?
            if input.tableMatchesCompletedResults == true, let hsv,
               let home = names.firstIndex(of: OpenLigaIdentity.canonical(game.home)),
               let away = names.firstIndex(of: OpenLigaIdentity.canonical(game.away)), home != away {
                var without = points
                without[home] -= hp; without[away] -= ap
                effect = pointProjection(points, hsv: hsv, label: "Jetzt").gap16 - pointProjection(without, hsv: hsv, label: "Ohne Partie").gap16
            }
            return HSVFinishedSummary(fixture: game,
                pointsText: "\(game.home): +\(hp) Punkte · \(game.away): +\(ap) Punkte",
                delta16Effect: effect, newSincePrevious: isNew)
        }
    }
    static func build(input: HSVAnalysisInput, previous: HSVPriorSnapshot?) throws -> HSVSupplement {
        try HSVAnalysisMath.validate(input.table)
        let open = input.fixtures.filter { !$0.finished }
        let calendar = HSVSchedule.calendar
        let today = open.filter { $0.kickoff.map { calendar.isDate($0, inSameDayAs: input.assembledAt) } ?? false }
        let compared = comparison(input: input, previous: previous)
        let results = finished(input: input, previous: previous)
        guard input.tableMatchesCompletedResults == true else {
            return HSVSupplement(comparison: compared, finished: results, remainingCount: open.count, todayCount: today.count,
                rest: nil, today: nil, conditional: [], optimumExample: [], optimumCount: 0,
                note: "Keine gemeinsame Restspieltag-Festlegung: Tabelle, absolvierte Spiele und errechnete Saisonpunkte lassen sich nicht vollständig abgleichen. Möglich sind Quellenverzug, fehlende Resultate oder Punktabzüge.")
        }
        do {
            let rest = try enumerate(table: input.table, games: open, ownID: input.ownGame?.id)
            let day = try enumerate(table: input.table, games: today, ownID: nil)
            return HSVSupplement(comparison: compared, finished: results, remainingCount: open.count, todayCount: today.count,
                rest: rest.bounds, today: day.bounds, conditional: rest.conditional,
                optimumExample: rest.example, optimumCount: rest.optimumCount,
                note: "Vollständiger 1/X/2-Punktevergleich aller laut Quelle offenen Partien dieses Spieltags. Keine exakten Resultate, Tordifferenzen, Wahrscheinlichkeiten oder späteren anderen Spieltage modelliert. Heute-Bereich variiert nur die heute terminierten offenen Partien; alle anderen Werte bleiben unverändert.")
        } catch is CancellationError { throw CancellationError() }
        catch {
            return HSVSupplement(comparison: compared, finished: results, remainingCount: open.count, todayCount: today.count,
                rest: nil, today: nil, conditional: [], optimumExample: [], optimumCount: 0, note: error.localizedDescription)
        }
    }
    static func wishReason(_ wish: HSVWish) -> String {
        guard !wish.variants.isEmpty else { return "Keine Varianten verfügbar." }
        for position in [16, 17, 18] {
            let values = wish.variants.map { position == 16 ? $0.gap16 : (position == 17 ? $0.gap17 : $0.gap18) }
            if let low = values.min(), let high = values.max(), low != high {
                return "Relevant für Abstand zu Platz \(position): je nach Ergebnis \(low) bis \(high) Punkte, bei sonst unveränderter Tabelle."
            }
        }
        if Set(wish.variants.map(\.bestRank)).count > 1 || Set(wish.variants.map(\.worstRank)).count > 1 {
            return "Abstände zu Platz 16–18 bleiben gleich; der Unterschied betrifft den Punkterang nach oben. Keine exakte Platzierung ohne künftige Tordifferenzen."
        }
        return "In allen verglichenen Varianten gleiche Abstände und gleiche Punkterang-Spanne."
    }

    static func summary(input: HSVAnalysisInput, supplement: HSVSupplement) -> String {
        guard let hsv = input.table.first(where: { OpenLigaIdentity.same($0.name, "Hamburger SV") }),
              let sixteenth = input.table.first(where: { $0.rank == 16 }) else { return "Ausgangsdaten unvollständig." }
        var text = ["HSV: \(hsv.points) Punkte, Platz \(hsv.rank). Abstand zu Platz 16 (\(sixteenth.name)): \(hsv.points - sixteenth.points) Punkte."]
        if let comparison = supplement.comparison {
            text.append("Seit dem Vergleichsstand vom \(comparison.previousAt.formatted(date: .abbreviated, time: .shortened)): HSV-Punkte \(comparison.oldPoints) → \(comparison.newPoints), Abstand zu Platz 16 \(comparison.oldGap16) → \(comparison.newGap16).")
        } else { text.append("Für diesen Spieltag ist kein früherer passender Vergleichsbericht gespeichert.") }
        if let day = supplement.today, supplement.todayCount > 0 {
            if day.min16 == day.max16 {
                text.append("Im Modell bleibt Δ16 bei allen Varianten der heute terminierten offenen Partien konstant bei \(day.min16).")
            } else { text.append("Die heute terminierten offenen Partien ergeben im Modell einen Δ16-Korridor von \(day.min16) bis \(day.max16).") }
        }
        if let rest = supplement.rest {
            if supplement.remainingCount == 0 { text.append("Laut Quelle sind alle Partien dieses Spieltags beendet.") }
            else { text.append("Für den gesamten restlichen Spieltag reicht Δ16 rechnerisch von \(rest.min16) bis \(rest.max16).") }
        } else { text.append("Eine gemeinsame Restspieltag-Aussage ist mit diesem Datenstand nicht freigegeben.") }
        return text.joined(separator: "\n\n")
    }
}
