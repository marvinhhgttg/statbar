import Foundation

// Presentation proofs for the existing joint optimizer; no additional polling.
struct SBOutcomeComparison: Sendable, Identifiable {
    let outcome: HSVSimOutcome
    let metric: HSVFanMetric
    var id: Int { outcome.rawValue }
}
struct SBMatchdayReason: Sendable, Identifiable {
    let fixture: HSVFixture
    let chosen: HSVSimOutcome
    let alternatives: [SBOutcomeComparison]
    let equivalent: [HSVSimOutcome]
    var id: Int { fixture.id }
    var neutral: Bool { equivalent.count == HSVSimOutcome.allCases.count }
}
struct SBMatchdayProof: Sendable {
    let current: HSVFanMetric
    let best: HSVFanMetric
    let reasons: [SBMatchdayReason]
}
enum SBMatchdayLogic {
    static func round(_ data: HSVFanData, now: Date) -> Int? {
        data.currentRound(now: now) ?? data.fixtures.filter {
            data.involves($0) && $0.finished && ($0.kickoff ?? .distantFuture) <= now
        }.max { ($0.kickoff ?? .distantPast) < ($1.kickoff ?? .distantPast) }?.round
    }
    static func games(_ data: HSVFanData, round: Int, othersOnly: Bool = false) -> [HSVFixture] {
        data.fixtures.filter { $0.round == round && (!othersOnly || !data.involves($0)) }.sorted {
            if $0.kickoff != $1.kickoff { return ($0.kickoff ?? .distantFuture) < ($1.kickoff ?? .distantFuture) }
            return $0.id < $1.id
        }
    }
    static func ownGame(_ data: HSVFanData, round: Int) -> HSVFixture? {
        games(data, round: round).first { data.involves($0) }
    }
    static func outcome(_ game: HSVFixture, _ outcome: HSVSimOutcome) -> String {
        switch outcome {
        case .home: return "Sieg \(game.home)"
        case .draw: return "Unentschieden"
        case .away: return "Sieg \(game.away)"
        }
    }
    static func state(_ game: HSVFixture, data: HSVFanData, now: Date) -> String {
        if game.finished { return game.homeScore != nil && game.awayScore != nil ? "Beendet gemeldet · \(game.scoreText)" : "Beendet gemeldet · Endstand fehlt" }
        if data.defaults[game.id] != nil, game.homeScore != nil, game.awayScore != nil {
            return "Gemeldet: \(game.scoreText) · Live-Status unbestätigt"
        }
        return game.state(now: now)
    }
    static func proof(_ data: HSVFanData, result: HSVFanJoint, boundary: Int, goal: HSVFanGoal) throws -> SBMatchdayProof {
        try HSVSimRules.validate(data.table, league: data.league)
        let all = games(data, round: result.round)
        guard all.count == data.league.gamesPerRound,
              Set(all.map(\.id)).count == all.count,
              Set(all.flatMap { [OpenLigaIdentity.canonical($0.home), OpenLigaIdentity.canonical($0.away)] }) == Set(data.table.map { OpenLigaIdentity.canonical($0.name) }),
              let hsv = HSVFanMath.index(data.league.hsvName, table: data.table) else {
            throw HSVAnalysisError.problem("Ergebnispaket passt nicht vollständig zu dieser Liga und Runde.")
        }
        let open = all.filter { !$0.finished }
        guard Set(result.choices.keys) == Set(open.map(\.id)), result.count == open.reduce(1, { n, _ in n * 3 }),
              result.equivalents > 0, result.equivalents <= result.count else {
            throw HSVAnalysisError.problem("Offene Spiele und Ergebnispaket passen nicht mehr zusammen.")
        }
        let current = try HSVFanMath.metric(points: data.table.map(\.points), hsv: hsv, boundary: boundary)
        var points = data.table.map(\.points)
        for game in open {
            if data.live, let old = data.defaults[game.id] { try HSVFanMath.apply(old, fixture: game, table: data.table, points: &points, sign: -1) }
            guard let chosen = result.choices[game.id] else { throw HSVAnalysisError.problem("Ausgang fehlt.") }
            try HSVFanMath.apply(chosen, fixture: game, table: data.table, points: &points)
        }
        let best = try HSVFanMath.metric(points: points, hsv: hsv, boundary: boundary)
        guard best == result.best else { throw HSVAnalysisError.problem("Rechenstand hat sich geändert. Auf den nächsten Berechnungslauf warten.") }
        let priority = HSVFanMath.priority(best, goal: goal)
        var reasons: [SBMatchdayReason] = []
        for game in open {
            guard let chosen = result.choices[game.id] else { continue }
            var variants: [SBOutcomeComparison] = []
            for outcome in HSVSimOutcome.allCases {
                var changed = points
                try HSVFanMath.apply(chosen, fixture: game, table: data.table, points: &changed, sign: -1)
                try HSVFanMath.apply(outcome, fixture: game, table: data.table, points: &changed)
                let metric = try HSVFanMath.metric(points: changed, hsv: hsv, boundary: boundary)
                guard !HSVAnalysisMath.better(HSVFanMath.priority(metric, goal: goal), than: priority) else {
                    throw HSVAnalysisError.problem("Paket passt nicht zum aktuellen Ziel. Neue Berechnung abwarten.")
                }
                variants.append(SBOutcomeComparison(outcome: outcome, metric: metric))
            }
            let equivalent = variants.filter { HSVFanMath.priority($0.metric, goal: goal) == priority }.map(\.outcome)
            reasons.append(SBMatchdayReason(fixture: game, chosen: chosen, alternatives: variants, equivalent: equivalent))
        }
        return SBMatchdayProof(current: current, best: best, reasons: reasons)
    }
}
