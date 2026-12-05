import Foundation

// Presentation only: the existing joint optimizer remains authoritative.
enum SBHSVOutcomeTone: String { case favorable, equivalent, secondaryLoss, primaryLoss }
struct SBHSVProjectedRow: Identifiable, Equatable {
    let name: String
    let sourceRank: Int
    let sourcePoints: Int
    let sourcePlayed: Int
    let sourceGoalDifference: Int
    let points: Int
    let bestRank: Int
    let worstRank: Int
    var id: String { OpenLigaIdentity.canonical(name) }
    var delta: Int { points - sourcePoints }
    var rankText: String { bestRank == worstRank ? String(bestRank) : "\(bestRank)–\(worstRank)" }
    func includes(_ rank: Int) -> Bool { bestRank <= rank && rank <= worstRank }
}
enum SBHSVWorkspaceLogic {
    static let gameMinimumWidth: CGFloat = 440
    static let tableWidth: CGFloat = 330
    static let paneSpacing: CGFloat = 12
    static let wideMinimumWidth: CGFloat = 800
    static let gameViewportHeight: CGFloat = 980
    static let tableViewportHeight: CGFloat = 900
    static func rankRange(_ points: [Int], at index: Int) -> ClosedRange<Int>? {
        guard points.indices.contains(index) else { return nil }
        let value = points[index]
        return (1 + points.filter { $0 > value }.count)...points.filter { $0 >= value }.count
    }
    static func tone(_ metric: HSVFanMetric, best: HSVFanMetric, goal: HSVFanGoal, neutral: Bool) -> SBHSVOutcomeTone {
        if neutral { return .equivalent }
        let left = HSVFanMath.priority(metric, goal: goal), right = HSVFanMath.priority(best, goal: goal)
        guard let first = left.indices.first(where: { left[$0] != right[$0] }) else { return .favorable }
        if left[first] > right[first] { return .favorable }
        return first < (goal == .safety ? 1 : 2) ? .primaryLoss : .secondaryLoss
    }
    static func games(_ data: HSVFanData, round: Int) -> [HSVFixture] {
        SBMatchdayLogic.games(data, round: round).sorted {
            let a = data.involves($0), b = data.involves($1)
            if a != b { return a }
            if $0.kickoff != $1.kickoff { return ($0.kickoff ?? .distantFuture) < ($1.kickoff ?? .distantFuture) }
            return $0.id < $1.id
        }
    }
    static func rows(_ data: HSVFanData, result: HSVFanJoint, boundary: Int, goal: HSVFanGoal) throws -> [SBHSVProjectedRow] {
        // Reject stale/mismatched packages before showing their table.
        _ = try SBMatchdayLogic.proof(data, result: result, boundary: boundary, goal: goal)
        var points = data.table.map(\.points)
        for game in SBMatchdayLogic.games(data, round: result.round) where !game.finished {
            if data.live, let old = data.defaults[game.id] { try HSVFanMath.apply(old, fixture: game, table: data.table, points: &points, sign: -1) }
            guard let outcome = result.choices[game.id] else { throw HSVAnalysisError.problem("Ausgang im Tabellenpaket fehlt.") }
            try HSVFanMath.apply(outcome, fixture: game, table: data.table, points: &points)
        }
        guard points.allSatisfy({ $0 >= 0 }), let hsv = HSVFanMath.index(data.league.hsvName, table: data.table),
              try HSVFanMath.metric(points: points, hsv: hsv, boundary: boundary) == result.best else {
            throw HSVAnalysisError.problem("Punktetabelle und Ergebnispaket passen nicht zusammen.")
        }
        return data.table.indices.map { index in
            let source = data.table[index], range = rankRange(points, at: index)!
            return SBHSVProjectedRow(name: source.name, sourceRank: source.rank, sourcePoints: source.points,
                sourcePlayed: source.played, sourceGoalDifference: source.goalDifference,
                points: points[index], bestRank: range.lowerBound, worstRank: range.upperBound)
        }.sorted {
            if $0.points != $1.points { return $0.points > $1.points }
            return $0.sourceRank < $1.sourceRank
        }
    }
}


// Formatting only: never substitute an optimized outcome for a reported score.
enum SBHSVCompactPresentation {
    static func score(_ game: HSVFixture) -> String {
        guard let home = game.homeScore, let away = game.awayScore, home >= 0, away >= 0 else { return "–:–" }
        return "\(home):\(away)"
    }
    static func status(_ game: HSVFixture, now: Date) -> String {
        let hasScore = game.homeScore.map { $0 >= 0 } == true && game.awayScore.map { $0 >= 0 } == true
        if game.finished { return hasScore ? "Endstand" : "Ende · Stand fehlt" }
        if hasScore { return "Gemeldet*" }
        if let kickoff = game.kickoff, kickoff > now { return "Geplant " + kickoff.formatted(date: .omitted, time: .shortened) }
        return "Status offen"
    }
    static func code(_ outcome: HSVSimOutcome) -> String {
        switch outcome { case .home: return "1"; case .draw: return "X"; case .away: return "2" }
    }
}


// Compare only an explicitly mapped source outcome, never guess from missing scores.
enum SBHSVLiveWishRelation: String { case pending, matches, equivalent, secondaryLoss, primaryLoss, unavailable }
enum SBHSVLiveWishLogic {
    static func relation(_ reason: SBMatchdayReason, reported: HSVSimOutcome?, best: HSVFanMetric,
                         goal: HSVFanGoal) -> SBHSVLiveWishRelation {
        guard let reported else { return .pending }
        guard let item = reason.alternatives.first(where: { $0.outcome == reported }) else { return .unavailable }
        if reported == reason.chosen { return .matches }
        switch SBHSVWorkspaceLogic.tone(item.metric, best: best, goal: goal, neutral: reason.neutral) {
        case .favorable, .equivalent: return .equivalent
        case .secondaryLoss: return .secondaryLoss
        case .primaryLoss: return .primaryLoss
        }
    }
    static func rankTransition(_ row: SBHSVProjectedRow) -> String { "\(row.sourceRank)→\(row.rankText)" }
}
