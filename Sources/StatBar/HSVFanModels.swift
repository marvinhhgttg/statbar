import Foundation

// StatBar HSV fan center v1: deterministic points-only model.
enum HSVFanSelection: String, Codable, CaseIterable, Identifiable {
    case men, women, both
    var id: String { rawValue }
    var title: String { self == .men ? "HSV Männer" : self == .women ? "HSV Frauen" : "Beide" }
    var leagues: [HSVSimLeague] { self == .both ? [.men, .women] : [self == .men ? .men : .women] }
}
enum HSVFanFocus: String, Codable, CaseIterable, Identifiable {
    case fixed, competition, conference
    var id: String { rawValue }
    var title: String { self == .fixed ? "HSV fest" : self == .competition ? "HSV + Konkurrenz" : "Freie Konferenz" }
}
enum HSVFanRetention: String, Codable, CaseIterable, Identifiable {
    case none, minutes, morning, manual
    var id: String { rawValue }
    var title: String {
        switch self {
        case .none: return "Direkt zur nächsten Partie"
        case .minutes: return "Für die gewählte Minutenzahl"
        case .morning: return "Bis zum nächsten Morgen (08:00)"
        case .manual: return "Bis zum manuellen Wechsel"
        }
    }
}
enum HSVFanGoal: String, Codable, CaseIterable, Identifiable, Sendable {
    case safety, climb
    var id: String { rawValue }
    var title: String { self == .safety ? "Nach unten absichern" : "Nach oben klettern" }
}
struct HSVFanSettings: Codable, Equatable {
    var enabled = true
    var selection: HSVFanSelection = .men
    var focus: HSVFanFocus = .competition
    var activeLeague: HSVSimLeague = .men
    var rotate = true
    var rotationSeconds = 15
    var retention: HSVFanRetention = .morning
    var retentionMinutes = 120
    var menGoal: HSVFanGoal = .safety
    var womenGoal: HSVFanGoal = .safety
    var menBoundary = 16
    var womenBoundary = 13
    var menTarget = 0
    var womenTarget = 0
    var spoiler = false
    var reminder = true
    var reminderMinutes = 15
    var scores = true
    var finals = true
    var competitionAlerts = false
    var threshold = 3
    var reviewAlerts = false
    var sound = true
    var effectiveLeague: HSVSimLeague { selection.leagues.contains(activeLeague) ? activeLeague : selection.leagues[0] }
    func goal(_ league: HSVSimLeague) -> HSVFanGoal { league == .men ? menGoal : womenGoal }
    func boundary(_ league: HSVSimLeague) -> Int { min(league.teamCount, max(1, league == .men ? menBoundary : womenBoundary)) }
    func target(_ league: HSVSimLeague, rank: Int) -> Int {
        let n = league == .men ? menTarget : womenTarget
        return n == 0 ? max(1, rank - 1) : min(league.teamCount, max(1, n))
    }
}
struct HSVFanData: Codable, Sendable {
    let league: HSVSimLeague
    let season: Int
    let table: [HSVTableTeam]
    let fixtures: [HSVFixture]
    let at: Date
    let tableAt: Date
    let gamesAt: Date
    let live: Bool
    let defaults: [Int: HSVSimOutcome]
    init(_ snapshot: HSVSimSnapshot) {
        league = snapshot.league; season = snapshot.season; table = snapshot.table
        fixtures = snapshot.fixtures; at = snapshot.assembledAt
        tableAt = snapshot.tableNetwork; gamesAt = snapshot.gamesNetwork
        live = snapshot.liveBasis; defaults = snapshot.liveDefaults
    }
    var own: HSVTableTeam? { table.first { OpenLigaIdentity.same($0.name, league.hsvName) } }
    func involves(_ game: HSVFixture) -> Bool { league.involves(game) }
    func next(now: Date) -> HSVFixture? {
        fixtures.filter { involves($0) && !$0.finished && ($0.kickoff ?? .distantPast) > now }
            .min { ($0.kickoff ?? .distantFuture) < ($1.kickoff ?? .distantFuture) }
    }
    func currentRound(now: Date) -> Int? {
        let recent = fixtures.filter { game in
            guard involves(game), game.round != nil, let date = game.kickoff else { return false }
            return date <= now && now.timeIntervalSince(date) < 4 * 86400
        }.max { ($0.kickoff ?? .distantPast) < ($1.kickoff ?? .distantPast) }
        if let round = recent?.round, fixtures.contains(where: { $0.round == round && !$0.finished }) { return round }
        return next(now: now)?.round
    }
    func fresh(now: Date) -> Bool {
        [at, tableAt, gamesAt].allSatisfy { (-5.0...180.0).contains(now.timeIntervalSince($0)) }
    }
}
struct HSVFanMetric: Equatable, Sendable {
    let points: Int
    let best: Int
    let worst: Int
    let gap: Int
    var lowerGaps: [Int] = []
    var rankText: String { best == worst ? "\(best)" : "\(best)–\(worst)" }
}
struct HSVFanVariant: Identifiable, Sendable {
    let outcome: HSVSimOutcome
    let metric: HSVFanMetric
    var id: Int { outcome.rawValue }
}
struct HSVFanWish: Identifiable, Sendable {
    let fixture: HSVFixture
    let variants: [HSVFanVariant]
    let preferred: [HSVSimOutcome]
    let explanation: String
    let influence: Int
    var id: Int { fixture.id }
    var recommendation: String { preferred.count == 3 ? "Alle Ausgänge gleichwertig" : preferred.map(\.label).joined(separator: " oder ") }
}
struct HSVFanJoint: Sendable {
    let round: Int
    let count: Int
    let equivalents: Int
    let best: HSVFanMetric
    let lowGap: Int
    let highGap: Int
    let choices: [Int: HSVSimOutcome]
}
struct HSVFanCheckpoint: Codable {
    let league: HSVSimLeague
    let season: Int
    let at: Date
    let table: [HSVTableTeam]
    let boundary: Int
}
struct HSVFanRoundAnchor: Codable {
    let round: Int
    let checkpoint: HSVFanCheckpoint
    let beforeStart: Bool
}
struct HSVFanReview: Codable, Identifiable {
    let id: String
    let league: HSVSimLeague
    let season: Int
    let round: Int
    let at: Date
    let text: String
}
enum HSVFanMath {
    // Build 21: identical pure ranking functions in app and widget targets.
    static func priority21(gap: Int, best: Int, worst: Int, points: Int, lower: [Int], climb: Bool) -> [Int] {
        (climb ? [-best, -worst, gap, points] : [gap, -best, -worst, points]) + lower
    }
    static func reason21(value: [Int], best: [Int], rows: [[Int]], boundary: Int, climb: Bool) -> String {
        guard value.count >= 4, best.count == value.count, rows.allSatisfy({ $0.count == value.count }) else { return "Vergleichsgrundlage unvollständig" }
        if rows.allSatisfy({ $0 == value }) { return "Alle Ausgänge auf aktueller Live-Basis gleichwertig" }
        let favorable = value == best
        let index = favorable ? best.indices.first(where: { i in rows.contains { $0[i] != best[i] } })
            : best.indices.first(where: { value[$0] != best[$0] })
        guard let index else { return "Günstig auf aktueller Live-Basis" }
        if index >= 4 {
            let rank = boundary + index - 3
            return (favorable ? "Günstig · Abstand zu Platz \(rank)" : "Abstand zu Platz \(rank): \(best[index] - value[index]) Pkt. weniger als bestmöglich")
                + " · Abstand zu Platz \(boundary) unverändert"
        }
        let gapIndex = climb ? 2 : 0
        if index == gapIndex {
            return favorable ? "Günstig · größter Abstand zu Platz \(boundary)" : "Abstand zu Platz \(boundary): \(best[index] - value[index]) Pkt. weniger als bestmöglich"
        }
        if index == 3 { return favorable ? "Günstig · HSV-Punkte" : "HSV-Punkte \(value[3]) statt \(best[3])" }
        let rankIndex = climb ? 0 : 1
        func rank(_ keys: [Int]) -> String {
            let first = -keys[rankIndex], last = -keys[rankIndex + 1]
            return first == last ? String(first) : "\(first)–\(last)"
        }
        return favorable ? "Günstig · Punkterang" : "Punkterang \(rank(value)) statt \(rank(best))"
    }
    static func policy(goal: HSVFanGoal, boundary: Int, teamCount: Int) -> String {
        let main = goal == .safety ? "Abstand zu Platz \(boundary) → Punkterang → HSV-Punkte" : "Punkterang → Abstand zu Platz \(boundary) → HSV-Punkte"
        guard boundary < teamCount else { return main }
        return main + " → Abstand " + ((boundary + 1)...teamCount).map(String.init).joined(separator: "/")
    }
    static func lowerText(_ value: HSVFanMetric, boundary: Int) -> String {
        value.lowerGaps.enumerated().map { "Δ\(boundary + $0.offset + 1) \(signed($0.element))" }.joined(separator: " · ")
    }

    static func hideResults(enabled: Bool, spoiler: Bool) -> Bool { enabled && spoiler }
    static func signed(_ value: Int) -> String { value > 0 ? "+\(value)" : String(value) }
    static func metric(points: [Int], hsv: Int, boundary: Int) throws -> HSVFanMetric {
        guard points.indices.contains(hsv), (1...points.count).contains(boundary) else {
            throw HSVAnalysisError.problem("Tabellenziel oder HSV-Zuordnung ungültig.")
        }
        let ours = points[hsv], sorted = points.sorted(by: >)
        return HSVFanMetric(points: ours, best: 1 + points.filter { $0 > ours }.count,
            worst: points.filter { $0 >= ours }.count, gap: ours - sorted[boundary - 1],
            lowerGaps: sorted.dropFirst(boundary).map { ours - $0 })
    }
    static func priority(_ value: HSVFanMetric, goal: HSVFanGoal) -> [Int] {
        priority21(gap: value.gap, best: value.best, worst: value.worst, points: value.points,
            lower: value.lowerGaps, climb: goal == .climb)
    }
    static func index(_ name: String, table: [HSVTableTeam]) -> Int? { table.firstIndex { OpenLigaIdentity.same($0.name, name) } }
    static func apply(_ outcome: HSVSimOutcome, fixture: HSVFixture, table: [HSVTableTeam], points: inout [Int], sign: Int = 1) throws {
        guard let h = index(fixture.home, table: table), let a = index(fixture.away, table: table), h != a else {
            throw HSVAnalysisError.problem("Partie nicht eindeutig zuordenbar.")
        }
        points[h] += sign * outcome.homePoints; points[a] += sign * outcome.awayPoints
    }
    static func variant(_ data: HSVFanData, fixture: HSVFixture, outcome: HSVSimOutcome, boundary: Int) throws -> HSVFanMetric {
        guard !fixture.finished, let hsv = index(data.league.hsvName, table: data.table) else {
            throw HSVAnalysisError.problem("Keine offene Partie für diese Berechnung.")
        }
        var points = data.table.map(\.points)
        if data.live, let reported = data.defaults[fixture.id] { try apply(reported, fixture: fixture, table: data.table, points: &points, sign: -1) }
        try apply(outcome, fixture: fixture, table: data.table, points: &points)
        return try metric(points: points, hsv: hsv, boundary: boundary)
    }
    static func wishes(_ data: HSVFanData, round: Int, boundary: Int, goal: HSVFanGoal, now: Date) throws -> [HSVFanWish] {
        try HSVSimRules.validate(data.table, league: data.league)
        return try data.fixtures.filter { game in
            guard game.round == round, !game.finished, !data.involves(game), let date = game.kickoff else { return false }
            return date > now || (now.timeIntervalSince(date) <= 150 * 60 && data.defaults[game.id] != nil)
        }.map { game in
            let variants = try HSVSimOutcome.allCases.map { HSVFanVariant(outcome: $0, metric: try variant(data, fixture: game, outcome: $0, boundary: boundary)) }
            let best = variants.max { HSVAnalysisMath.better(priority($1.metric, goal: goal), than: priority($0.metric, goal: goal)) }!
            let preferred = variants.filter { priority($0.metric, goal: goal) == priority(best.metric, goal: goal) }.map(\.outcome)
            let gaps = variants.map { $0.metric.gap }, ranks = variants.map { $0.metric.best }, worst = variants.map { $0.metric.worst }
            let lowerInfluence = variants.first!.metric.lowerGaps.indices.reduce(0) { total, i in
                let values = variants.map { $0.metric.lowerGaps[i] }
                return total + values.max()! - values.min()!
            }
            let mainInfluence = (gaps.max()! - gaps.min()!) * 10 + ranks.max()! - ranks.min()! + worst.max()! - worst.min()!
            let influence = mainInfluence * 100 + lowerInfluence
            let lowerExplanation = variants.first!.metric.lowerGaps.indices.map { i -> String in
                let values = variants.map { $0.metric.lowerGaps[i] }
                return "Δ\(boundary + i + 1): \(values.min()!) bis \(values.max()!)"
            }.joined(separator: "; ")
            let explanation = preferred.count == 3 ? "Kein Unterschied nach dem gewählten Punkte-Ziel; Tordifferenz wird nicht vorhergesagt." : "\(goal.title): je nach Ausgang Δ\(boundary) von \(gaps.min()!) bis \(gaps.max()!), Punkterang \(ranks.min()!) bis \(worst.max()!). Alle anderen Stände bleiben unverändert."
            return HSVFanWish(fixture: game, variants: variants, preferred: preferred, explanation: explanation + (lowerExplanation.isEmpty ? "" : " Nachrangig: " + lowerExplanation + "."), influence: influence)
        }.sorted { $0.influence == $1.influence ? ($0.fixture.kickoff ?? .distantFuture) < ($1.fixture.kickoff ?? .distantFuture) : $0.influence > $1.influence }
    }
    static func joint(_ data: HSVFanData, round: Int, boundary: Int, goal: HSVFanGoal, now: Date) throws -> HSVFanJoint {
        try HSVSimRules.validate(data.table, league: data.league)
        let all = data.fixtures.filter { $0.round == round }
        let names = all.flatMap { [OpenLigaIdentity.canonical($0.home), OpenLigaIdentity.canonical($0.away)] }
        guard all.count == data.league.gamesPerRound, Set(names).count == data.league.teamCount,
              Set(names) == Set(data.table.map { OpenLigaIdentity.canonical($0.name) }), Set(all.map(\.id)).count == all.count else {
            throw HSVAnalysisError.problem("Runde unvollständig oder Verein mehrfach enthalten. Kein gemeinsames Paket berechnet.")
        }
        let open = all.filter { !$0.finished }
        guard open.allSatisfy({ game in
            guard let date = game.kickoff else { return false }
            return date > now || (now.timeIntervalSince(date) <= 150 * 60 && data.defaults[game.id] != nil)
        }), let hsv = index(data.league.hsvName, table: data.table) else {
            throw HSVAnalysisError.problem("Offene Partie ohne eindeutigen Termin oder aktuellen gemeldeten Stand. Keine Annahmen erfunden.")
        }
        var points = data.table.map(\.points)
        for game in open { if data.live, let outcome = data.defaults[game.id] { try apply(outcome, fixture: game, table: data.table, points: &points, sign: -1) } }
        var count = 0, equivalents = 0, best: HSVFanMetric?
        var selected: [Int: HSVSimOutcome] = [:], winner: [Int: HSVSimOutcome] = [:]
        var low = Int.max, high = Int.min
        func visit(_ i: Int) throws {
            if count % 256 == 0 { try Task.checkCancellation() }
            if i == open.count {
                count += 1
                let value = try metric(points: points, hsv: hsv, boundary: boundary)
                low = min(low, value.gap); high = max(high, value.gap)
                if best == nil || HSVAnalysisMath.better(priority(value, goal: goal), than: priority(best!, goal: goal)) {
                    best = value; winner = selected; equivalents = 1
                } else if priority(value, goal: goal) == priority(best!, goal: goal) { equivalents += 1 }
                return
            }
            for outcome in HSVSimOutcome.allCases {
                selected[open[i].id] = outcome
                try apply(outcome, fixture: open[i], table: data.table, points: &points)
                try visit(i + 1)
                try apply(outcome, fixture: open[i], table: data.table, points: &points, sign: -1)
            }
        }
        try visit(0)
        guard let best else { throw HSVAnalysisError.problem("Keine gültige Kombination.") }
        return HSVFanJoint(round: round, count: count, equivalents: equivalents, best: best, lowGap: low, highGap: high, choices: winner)
    }
    static func comparison(_ old: HSVFanCheckpoint?, data: HSVFanData, boundary: Int) -> String {
        guard let old, old.league == data.league, old.season == data.season,
              let before = old.table.first(where: { OpenLigaIdentity.same($0.name, data.league.hsvName) }), let now = data.own else {
            return "Kein passender gespeicherter Vergleichsstand vorhanden."
        }
        let prefix = "Seit \(old.at.formatted(date: .abbreviated, time: .shortened)): HSV-Punkte \(signed(now.points - before.points)), Tabellenplatz \(before.rank) → \(now.rank)."
        guard old.boundary == boundary else { return prefix + " Tabellenziel gewechselt: kein Abstandsvergleich." }
        guard let a = index(data.league.hsvName, table: old.table), let b = index(data.league.hsvName, table: data.table),
              let m0 = try? metric(points: old.table.map(\.points), hsv: a, boundary: boundary),
              let m1 = try? metric(points: data.table.map(\.points), hsv: b, boundary: boundary) else { return prefix }
        return prefix + " Δ\(boundary): Änderung \(signed(m1.gap - m0.gap)), jetzt \(signed(m1.gap))."
    }
    static func thresholdCrossed(old: Int, new: Int, threshold: Int) -> Bool {
        (old > threshold && new <= threshold) || (old <= threshold && new > threshold)
    }
    static func retentionEnd(_ seen: Date, mode: HSVFanRetention, minutes: Int) -> Date {
        switch mode {
        case .none: return seen
        case .manual: return .distantFuture
        case .minutes: return seen.addingTimeInterval(Double(max(1, minutes)) * 60)
        case .morning: return HSVSchedule.calendar.nextDate(after: seen, matching: DateComponents(hour: 8), matchingPolicy: .nextTime) ?? seen.addingTimeInterval(86400)
        }
    }
}
