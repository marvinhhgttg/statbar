import Foundation

struct HSVTableTeam: Codable, Equatable, Sendable, Identifiable {
    let name: String
    let points: Int
    let played: Int
    let goalDifference: Int
    let rank: Int
    var id: String { name }
}
struct HSVFixture: Codable, Equatable, Sendable, Identifiable {
    let id: Int
    let home: String
    let away: String
    let kickoff: Date?
    let finished: Bool
    let homeScore: Int?
    let awayScore: Int?
    let round: Int?
    let sourceUpdate: String?
    var involvesHSV: Bool { OpenLigaIdentity.same(home, "Hamburger SV") || OpenLigaIdentity.same(away, "Hamburger SV") }
    var scoreText: String {
        if let homeScore, let awayScore { return "\(homeScore):\(awayScore)" }
        return "Endstand fehlt"
    }
    func state(now: Date) -> String {
        if finished { return "Beendet gemeldet · \(scoreText)" }
        if let kickoff, kickoff > now { return "Geplant: \(kickoff.formatted(date: .abbreviated, time: .shortened))" }
        return "Spielstatus offen · kein bestätigter Live-Status"
    }
}
struct HSVAnalysisInput: Codable, Sendable {
    let assembledAt: Date
    let season: Int
    let table: [HSVTableTeam]
    let round: Int?
    let fixtures: [HSVFixture]
    let ownGame: HSVFixture?
    let nextGame: HSVFixture?
    let hsvForm: [String]
    let opponentForm: [String]
    let hasWeekendGames: Bool
    let stale: Bool
    let lastScoreNetwork: Date?
    let lastTableNetwork: Date?
    var tableMatchesCompletedResults: Bool? = nil
}
struct HSVProjection: Codable, Equatable, Sendable, Identifiable {
    let label: String
    let hsvPoints: Int
    let gap16: Int
    let gap17: Int
    let gap18: Int
    let bestRank: Int
    let worstRank: Int
    var id: String { label }
    var priority: [Int] { [gap16, gap17, gap18, -bestRank, -worstRank] }
    var rankText: String { bestRank == worstRank ? "\(bestRank)" : "\(bestRank)–\(worstRank)" }
}
struct HSVWish: Codable, Sendable, Identifiable {
    let fixture: HSVFixture
    let preferred: [String]
    let variants: [HSVProjection]
    var id: Int { fixture.id }
    var recommendation: String {
        if preferred.count == 3 { return "Gleichwertig nach den verwendeten Punkte-Kriterien" }
        if Set(preferred) == Set(["Heimsieg", "Auswärtssieg"]) { return "Kein Unentschieden · Sieg eines der beiden Teams" }
        return preferred.joined(separator: " oder ")
    }
}
struct HSVAnalysisReport: Codable, Identifiable {
    let id: String
    let createdAt: Date
    let phase: String
    let input: HSVAnalysisInput
    let baseline: HSVProjection
    let scenarios: [HSVProjection]
    let wishes: [HSVWish]
    let narrative: String
    let engine: String
    let note: String?
    var supplement: HSVSupplement? = nil
}
struct HSVAnalysisConfiguration: Codable, Equatable {
    var automatic = true
    var weekdays = [1, 6, 7]
    var hour = 7
    var minute = 0
    var useOllama = true
    var endpoint = "http://127.0.0.1:11434"
    var model = ""
    var notifyWhenReady = true
}
enum HSVAnalysisError: LocalizedError {
    case problem(String)
    var errorDescription: String? { if case .problem(let value) = self { return value }; return nil }
}

enum HSVSchedule {
    static var calendar: Calendar {
        var value = Calendar(identifier: .gregorian)
        value.timeZone = TimeZone(identifier: "Europe/Berlin")!
        return value
    }
    static func dayKey(_ now: Date) -> String {
        let c = calendar.dateComponents([.year, .month, .day], from: now)
        return String(format: "%04d-%02d-%02d", c.year!, c.month!, c.day!)
    }
    static func due(now: Date, config: HSVAnalysisConfiguration, completed: String?) -> Bool {
        guard config.automatic, config.weekdays.contains(calendar.component(.weekday, from: now)),
              completed != dayKey(now) else { return false }
        let value = calendar.component(.hour, from: now) * 60 + calendar.component(.minute, from: now)
        return value >= min(23, max(0, config.hour)) * 60 + min(59, max(0, config.minute))
    }
    static func weekend(containing now: Date) -> DateInterval {
        let day = calendar.startOfDay(for: now)
        let weekday = calendar.component(.weekday, from: now)
        let offset: Int
        if weekday == 1 { offset = -2 }
        else if weekday == 7 { offset = -1 }
        else { offset = 6 - weekday }
        let friday = calendar.date(byAdding: .day, value: offset, to: day)!
        return DateInterval(start: friday, end: calendar.date(byAdding: .day, value: 3, to: friday)!)
    }
    static func phase(now: Date, fixtures: [HSVFixture]) -> String {
        if !fixtures.isEmpty && fixtures.allSatisfy(\.finished) { return "Abschlussbilanz" }
        switch calendar.component(.weekday, from: now) {
        case 6: return "Freitagsvorschau"
        case 7: return "Samstags-Zwischenbilanz"
        case 1: return "Sonntagsbilanz"
        default: return "Manueller Spieltagscheck"
        }
    }
}

enum HSVAnalysisMath {
    static func validate(_ table: [HSVTableTeam]) throws {
        guard table.count == 18, Set(table.map { OpenLigaIdentity.canonical($0.name) }).count == 18,
              Set(table.map(\.rank)) == Set(1...18),
              table.allSatisfy({ $0.played >= 0 && !$0.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }),
              table.contains(where: { OpenLigaIdentity.same($0.name, "Hamburger SV") }) else {
            throw HSVAnalysisError.problem("Keine vollständige, eindeutig lesbare Bundesliga-Tabelle mit HSV verfügbar.")
        }
        let ordered = table.sorted { $0.rank < $1.rank }
        guard zip(ordered, ordered.dropFirst()).allSatisfy({ $0.0.points >= $0.1.points }) else {
            throw HSVAnalysisError.problem("Quelltabelle ist zwischen Rang und Punkten widersprüchlich. Bitte später erneut aktualisieren.")
        }
    }
    static func projection(table: [HSVTableTeam], fixture: HSVFixture? = nil,
                           homePoints: Int = 0, awayPoints: Int = 0, label: String) throws -> HSVProjection {
        try validate(table)
        var points = Dictionary(uniqueKeysWithValues: table.map { (OpenLigaIdentity.canonical($0.name), $0.points) })
        if let fixture {
            let home = OpenLigaIdentity.canonical(fixture.home)
            let away = OpenLigaIdentity.canonical(fixture.away)
            guard home != away, let hp = points[home], let ap = points[away] else {
                throw HSVAnalysisError.problem("Begegnung passt nicht eindeutig zur Ausgangstabelle.")
            }
            points[home] = hp + homePoints
            points[away] = ap + awayPoints
        }
        guard let hsv = points[OpenLigaIdentity.canonical("Hamburger SV")] else {
            throw HSVAnalysisError.problem("HSV nicht gefunden.")
        }
        let sorted = points.values.sorted(by: >)
        return HSVProjection(label: label, hsvPoints: hsv, gap16: hsv - sorted[15],
            gap17: hsv - sorted[16], gap18: hsv - sorted[17],
            bestRank: 1 + sorted.filter { $0 > hsv }.count,
            worstRank: sorted.filter { $0 >= hsv }.count)
    }
    static func variants(table: [HSVTableTeam], fixture: HSVFixture) throws -> [HSVProjection] {
        try [("Heimsieg", 3, 0), ("Unentschieden", 1, 1), ("Auswärtssieg", 0, 3)].map {
            try projection(table: table, fixture: fixture, homePoints: $0.1, awayPoints: $0.2, label: $0.0)
        }
    }
    static func better(_ a: [Int], than b: [Int]) -> Bool {
        for (lhs, rhs) in zip(a, b) { if lhs != rhs { return lhs > rhs } }
        return false
    }
    static func scenarios(_ input: HSVAnalysisInput) throws -> [HSVProjection] {
        guard let game = input.ownGame, !game.finished, let kickoff = game.kickoff,
              kickoff > input.assembledAt else { return [] }
        let home = OpenLigaIdentity.same(game.home, "Hamburger SV")
        return try [("HSV-Sieg", 3, 0), ("HSV-Unentschieden", 1, 1), ("HSV-Niederlage", 0, 3)].map {
            try projection(table: input.table, fixture: game,
                homePoints: home ? $0.1 : $0.2, awayPoints: home ? $0.2 : $0.1, label: $0.0)
        }
    }
    static func wishes(_ input: HSVAnalysisInput) throws -> [HSVWish] {
        try input.fixtures.filter { !$0.involvesHSV && !$0.finished && ($0.kickoff ?? .distantPast) > input.assembledAt }.map { fixture in
            let options = try variants(table: input.table, fixture: fixture)
            var best = options[0]
            for option in options.dropFirst() where better(option.priority, than: best.priority) { best = option }
            let preferred = options.filter { $0.priority == best.priority }.map(\.label)
            return HSVWish(fixture: fixture, preferred: preferred, variants: options)
        }
    }
}
