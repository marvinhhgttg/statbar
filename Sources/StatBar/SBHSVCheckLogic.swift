import Foundation

enum SBHSVCheckTone: String { case positive, neutral, warning, negative }
enum SBHSVCheckLogic {
    static let wideMinimumWidth: CGFloat = 1020
    static func signed(_ value: Int) -> String { value > 0 ? "+\(value)" : String(value) }
    static func gapTone(_ value: Int) -> SBHSVCheckTone { value > 0 ? .positive : value < 0 ? .negative : .neutral }
    static func rangeTone(_ low: Int, _ high: Int) -> SBHSVCheckTone {
        guard low <= high else { return .warning }
        if low > 0 { return .positive }
        if high < 0 { return .negative }
        return low == 0 && high == 0 ? .neutral : .warning
    }
    static func span(_ low: Int, _ high: Int, signed: Bool = false) -> String {
        let format: (Int) -> String = signed ? { Self.signed($0) } : { String($0) }
        return low == high ? format(low) : format(low) + " bis " + format(high)
    }
    static func equalOptions(_ rows: [HSVProjection]) -> Bool {
        guard rows.count > 1, let first = rows.first else { return false }
        return rows.allSatisfy { $0.priority == first.priority && $0.hsvPoints == first.hsvPoints }
    }
    static func optionTone(_ value: HSVProjection, among rows: [HSVProjection]) -> SBHSVCheckTone {
        guard let best = rows.max(by: { HSVAnalysisMath.better($1.priority, than: $0.priority) }) else { return .neutral }
        if rows.count < 2 || rows.allSatisfy({ $0.priority == best.priority }) { return .neutral }
        if value.priority == best.priority { return .positive }
        return value.gap16 < best.gap16 ? .negative : .warning
    }
    static func own(_ input: HSVAnalysisInput) -> HSVFixture? { input.ownGame ?? input.fixtures.first(where: \.involvesHSV) }
    static func others(_ input: HSVAnalysisInput) -> [HSVFixture] {
        let ownID = own(input)?.id
        return input.fixtures.filter { $0.id != ownID }.sorted {
            if $0.kickoff != $1.kickoff { return ($0.kickoff ?? .distantFuture) < ($1.kickoff ?? .distantFuture) }
            return $0.id < $1.id
        }
    }
    static func consistent(_ report: HSVAnalysisReport) -> Bool {
        guard Set(report.input.fixtures.map(\.id)).count == report.input.fixtures.count,
              Set(report.wishes.map(\.id)).count == report.wishes.count,
              let baseline = try? HSVAnalysisMath.projection(table: report.input.table, label: report.baseline.label) else { return false }
        return baseline == report.baseline
    }
}


// StatBar compact current matchday v1. Historical reports are never mutated.
enum SBHSVNowPhase: String, Sendable { case scheduled, reported, finished, unknown }
struct SBHSVNowEvaluation: Sendable {
    let phase: SBHSVNowPhase
    let variants: [HSVProjection]
    let selected: HSVSimOutcome?
    var current: HSVProjection? { selected.map { variants[$0.rawValue] } }
    var preferred: [HSVSimOutcome] {
        guard var best = variants.first else { return [] }
        for row in variants.dropFirst() where HSVAnalysisMath.better(row.priority, than: best.priority) { best = row }
        return HSVSimOutcome.allCases.filter { variants[$0.rawValue].priority == best.priority }
    }
    var selectedTone: SBHSVCheckTone? { current.map { SBHSVCheckLogic.optionTone($0, among: variants) } }
}
enum SBHSVNowLogic {
    static func pauseReason(enabled: Bool, leagueEnabled: Bool, spoiler: Bool, online: Bool) -> String? {
        if !enabled { return "HSV-Zentrale deaktiviert · Abruf pausiert" }
        if !leagueEnabled { return "Bundesliga-Abruf pausiert" }
        if spoiler { return "Spoilerschutz aktiv" }
        if !online { return "Offline · gespeicherter Stand" }
        return nil
    }
    static func scoreOutcome(_ game: HSVFixture) -> HSVSimOutcome? {
        guard let h = game.homeScore, let a = game.awayScore, h >= 0, a >= 0 else { return nil }
        return h == a ? .draw : (h > a ? .home : .away)
    }
    static func phase(_ game: HSVFixture, data: HSVFanData) -> SBHSVNowPhase {
        if game.finished { return scoreOutcome(game) == nil ? .unknown : .finished }
        guard let kickoff = game.kickoff else { return .unknown }
        if kickoff > data.at { return .scheduled }
        if data.live, let outcome = data.defaults[game.id], outcome == scoreOutcome(game),
           (0...Double(150 * 60)).contains(data.at.timeIntervalSince(kickoff)) { return .reported }
        return .unknown
    }
    static func evaluate(_ data: HSVFanData, game: HSVFixture, now: Date) throws -> SBHSVNowEvaluation {
        guard data.league == .men, data.fresh(now: now) else {
            throw HSVAnalysisError.problem("Keine frische Bundesliga-Basis fuer den Spieltagscheck.")
        }
        try HSVAnalysisMath.validate(data.table)
        guard Set(data.fixtures.map(\.id)).count == data.fixtures.count,
              data.fixtures.filter({ $0.id == game.id }) == [game],
              let hsv = HSVFanMath.index("Hamburger SV", table: data.table) else {
            throw HSVAnalysisError.problem("Partie und Datenbasis passen nicht eindeutig zusammen.")
        }
        let state = phase(game, data: data)
        guard state != .unknown else { throw HSVAnalysisError.problem("Spielstatus oder gemeldeter Stand nicht auswertbar.") }
        let included: HSVSimOutcome?
        switch state {
        case .finished:
            guard game.kickoff.map({ $0 <= data.at }) ?? true else {
                throw HSVAnalysisError.problem("Endstand vor geplantem Anstoss widerspruechlich.")
            }
            included = scoreOutcome(game)
        case .reported: included = data.defaults[game.id]
        case .scheduled:
            guard data.defaults[game.id] == nil, game.homeScore == nil, game.awayScore == nil else {
                throw HSVAnalysisError.problem("Zukuenftige Partie mit widerspruechlichem Spielstand.")
            }
            included = nil
        case .unknown: included = nil
        }
        var base = data.table.map(\.points)
        if let included { try HSVFanMath.apply(included, fixture: game, table: data.table, points: &base, sign: -1) }
        let variants = try HSVSimOutcome.allCases.map { outcome -> HSVProjection in
            var points = base
            try HSVFanMath.apply(outcome, fixture: game, table: data.table, points: &points)
            let ours = points[hsv], ordered = points.sorted(by: >)
            return HSVProjection(label: outcome.label, hsvPoints: ours,
                gap16: ours - ordered[15], gap17: ours - ordered[16], gap18: ours - ordered[17],
                bestRank: 1 + points.filter { $0 > ours }.count,
                worstRank: points.filter { $0 >= ours }.count)
        }
        return SBHSVNowEvaluation(phase: state, variants: variants, selected: included)
    }
    static func games(_ data: HSVFanData, round: Int) -> [HSVFixture] {
        func group(_ game: HSVFixture) -> Int {
            if data.involves(game) { return 0 }
            switch phase(game, data: data) { case .reported: return 1; case .scheduled: return 2; case .unknown: return 3; case .finished: return 4 }
        }
        return data.fixtures.filter { $0.round == round }.sorted {
            if group($0) != group($1) { return group($0) < group($1) }
            if $0.kickoff != $1.kickoff { return ($0.kickoff ?? .distantFuture) < ($1.kickoff ?? .distantFuture) }
            return $0.id < $1.id
        }
    }
    static func metric(_ data: HSVFanData) -> HSVProjection? {
        try? HSVAnalysisMath.projection(table: data.table, label: "Aktueller Stand")
    }
}


// StatBar HSV readability fix v1. Formatting only; football calculations unchanged.
enum SBHSVBuild9Presentation {
    static func season(_ year: Int) -> String { String(year) + "/" + String(year + 1) }
    static func reason(current: HSVProjection, variants: [HSVProjection]) -> String {
        guard var best = variants.first else { return "Keine Vergleichsvarianten verfügbar" }
        for row in variants.dropFirst() where HSVAnalysisMath.better(row.priority, than: best.priority) { best = row }
        if variants.allSatisfy({ $0.priority == current.priority }) {
            return "Alle Ausgänge im Punkte-Modell gleichwertig"
        }
        if current.priority == best.priority {
            if variants.contains(where: { $0.gap16 != current.gap16 }) {
                return "Größter Abstand zu Platz 16 im Einzelvergleich"
            }
            if variants.contains(where: { $0.gap17 != current.gap17 }) {
                return "Günstigerer Abstand zu Platz 17 · Abstand zu Platz 16 unverändert"
            }
            if variants.contains(where: { $0.gap18 != current.gap18 }) {
                return "Günstigerer Abstand zu Platz 18 · Abstand zu Platz 16 unverändert"
            }
            return "Günstigerer Punkterang · Abstand zu Platz 16–18 unverändert"
        }
        if current.gap16 < best.gap16 {
            return "Abstand zu Platz 16: \(best.gap16 - current.gap16) Pkt. weniger als bestmöglich"
        }
        if current.gap17 < best.gap17 {
            return "Abstand zu Platz 17 schlechter · Abstand zu Platz 16 gleich gut"
        }
        if current.gap18 < best.gap18 {
            return "Abstand zu Platz 18 schlechter · Abstand zu Platz 16/17 gleich gut"
        }
        return "Punkterang schlechter · Abstand zu Platz 16–18 unverändert"
    }
}
