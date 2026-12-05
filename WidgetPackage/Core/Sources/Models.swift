import Foundation
import Combine

enum SBWLeague: String, Codable, CaseIterable, Sendable {
    case bundesliga = "bl1", second = "bl2", women = "ffb1", cup = "dfb", womenCup = "dfbf"
    var hostID: String { switch self {
        case .bundesliga: "ger.1"; case .second: "ger.2"; case .women: "ger.1.w"
        case .cup: "ger.dfb"; case .womenCup: "ger.dfb.w"
    } }
    var name: String { switch self {
        case .bundesliga: "Bundesliga"; case .second: "2. Bundesliga"; case .women: "Frauen-Bundesliga"
        case .cup: "DFB-Pokal Männer"; case .womenCup: "DFB-Pokal Frauen"
    } }
    var isCup: Bool { self == .cup || self == .womenCup }
    var teamCount: Int { isCup ? 0 : (self == .women ? 14 : 18) }
}
struct SBWKey: Hashable, Codable, Sendable {
    let league: SBWLeague
    let season: Int
    let matchID: Int
    var id: String { "\(league.rawValue)|\(season)|\(matchID)" }
    init(league: SBWLeague, season: Int, matchID: Int) {
        self.league = league; self.season = season; self.matchID = matchID
    }
    init?(_ id: String) {
        let p = id.split(separator: "|", omittingEmptySubsequences: false)
        guard p.count == 3, let league = SBWLeague(rawValue: String(p[0])),
              let season = Int(p[1]), (2000...2100).contains(season),
              let matchID = Int(p[2]), matchID > 0 else { return nil }
        self.init(league: league, season: season, matchID: matchID)
    }
}
struct SBWTeam: Codable, Sendable { let teamId: Int; let teamName: String }
struct SBWResult: Codable, Sendable {
    let pointsTeam1: Int; let pointsTeam2: Int
    let resultTypeID: Int?; let resultTypeKind: String?
    var phase: Int? {
        if let kind = resultTypeKind, !kind.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            switch kind.lowercased() {
            case "halftime": return 0
            case "after90minutes": return 1
            case "afterextratime": return 2
            case "afterpenalties": return 3
            default: return nil
            }
        }
        switch resultTypeID { case 1: return 0; case 2: return 1; case 4: return 2; case 5: return 3; default: return nil }
    }
}
struct SBWGoal: Codable, Sendable { let goalID: Int; let scoreTeam1: Int; let scoreTeam2: Int }
struct SBWScore: Hashable, Sendable {
    let home: Int; let away: Int; let phase: Int
    var text: String { "\(home):\(away)" }
    var label: String { switch phase {
        case 0: "Halbzeitstand"; case 1: "Gemeldeter Stand"; case 2: "Nach Verlängerung"
        case 3: "Elfmeterschießen · Quellenwert"; default: "Gemeldeter Torstand"
    } }
}
struct SBWGame: Codable, Sendable {
    let matchID: Int; let leagueSeason: Int; let leagueShortcut: String
    let matchDateTimeUTC: String?; let matchIsFinished: Bool; let lastUpdateDateTime: String?
    let team1: SBWTeam; let team2: SBWTeam
    let matchResults: [SBWResult]?; let goals: [SBWGoal]?
    var group: SBWHSVGroup? = nil
    var kickoff: Date? { matchDateTimeUTC.flatMap(SBWMath.utc) }
    var key: SBWKey? {
        guard let league = SBWLeague(rawValue: leagueShortcut), matchID > 0 else { return nil }
        return SBWKey(league: league, season: leagueSeason, matchID: matchID)
    }
    func score(at now: Date) -> SBWScore? {
        if !matchIsFinished, let kickoff, kickoff > now { return nil }
        let known = (matchResults ?? []).filter { $0.phase != nil }
        if let phase = known.compactMap(\.phase).max() {
            let scores = Set(known.filter { $0.phase == phase }.map {
                SBWScore(home: $0.pointsTeam1, away: $0.pointsTeam2, phase: phase)
            })
            guard scores.count == 1, let score = scores.first, score.home >= 0, score.away >= 0 else { return nil }
            if !matchIsFinished, phase == 0, let goal = (goals ?? []).max(by: { $0.goalID < $1.goalID }),
               goal.scoreTeam1 >= 0, goal.scoreTeam2 >= 0 {
                return SBWScore(home: goal.scoreTeam1, away: goal.scoreTeam2, phase: -1)
            }
            return score
        }
        if !matchIsFinished, let goal = (goals ?? []).max(by: { $0.goalID < $1.goalID }),
           goal.scoreTeam1 >= 0, goal.scoreTeam2 >= 0 {
            return SBWScore(home: goal.scoreTeam1, away: goal.scoreTeam2, phase: -1)
        }
        return nil
    }
    func confirmedFinal(at now: Date) -> Bool {
        guard matchIsFinished, kickoff.map({ $0 <= now }) ?? true, let score = score(at: now), score.phase >= 1,
              !(matchResults ?? []).contains(where: { $0.phase == nil }) else { return false }
        guard let league = SBWLeague(rawValue: leagueShortcut) else { return false }
        if !league.isCup { return score.phase == 1 }
        if score.phase > 1, (matchResults ?? []).contains(where: { $0.phase == 1 && $0.pointsTeam1 != $0.pointsTeam2 }) { return false }
        if score.phase == 3, (matchResults ?? []).contains(where: { $0.phase == 2 && $0.pointsTeam1 != $0.pointsTeam2 }) { return false }
        return score.home != score.away
    }
    func status(at now: Date) -> String {
        if confirmedFinal(at: now) {
            guard let score = score(at: now) else { return "Status offen" }
            return score.phase >= 2 ? score.label : "Endstand gemeldet"
        }
        if matchIsFinished { return "Beendet gemeldet · Endstand/Entscheidung offen" }
        if let score = score(at: now) { return score.label + " · Live-Status unbestätigt" }
        if let kickoff, kickoff > now { return "Geplanter Anstoß" }
        return "Status offen · kein bestätigter Live-Beginn"
    }
}
struct SBWTableRow: Codable, Sendable {
    let teamInfoId: Int; let teamName: String
    var matches: Int; var won: Int; var draw: Int; var lost: Int
    var goalDiff: Int; var points: Int; var goals: Int?; var opponentGoals: Int?
}
struct SBWTable: Sendable { let rows: [SBWTableRow]; let provisional: Bool }
struct SBWSnapshot<Value: Sendable>: Sendable {
    let value: Value; let fetchedAt: Date; let stale: Bool
    var isOld: Bool { Date().timeIntervalSince(fetchedAt) > 20 * 60 || fetchedAt > Date().addingTimeInterval(60) }
}
enum SBWMath {
    static func season(at date: Date = Date()) -> Int {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Berlin")!
        let year = calendar.component(.year, from: date)
        return calendar.component(.month, from: date) >= 7 ? year : year - 1
    }
    static func utc(_ text: String) -> Date? {
        let fractional = ISO8601DateFormatter()
        fractional.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let date = fractional.date(from: text) { return date }
        let normal = ISO8601DateFormatter(); normal.formatOptions = [.withInternetDateTime]
        return normal.date(from: text)
    }
    static func day(_ games: [SBWGame], at date: Date, calendar: Calendar = .current) -> [SBWGame] {
        guard let day = calendar.dateInterval(of: .day, for: date) else { return [] }
        return games.filter { game in
            guard let kickoff = game.kickoff else { return false }
            return kickoff >= day.start && kickoff < day.end
        }.sorted { ($0.kickoff ?? .distantFuture, $0.key?.id ?? "") < ($1.kickoff ?? .distantFuture, $1.key?.id ?? "") }
    }
    static func form(team: Int, games: [SBWGame], at now: Date) -> String {
        games.filter { ($0.team1.teamId == team || $0.team2.teamId == team) && $0.confirmedFinal(at: now) }
            .sorted { ($0.kickoff ?? .distantPast) > ($1.kickoff ?? .distantPast) }.prefix(5).compactMap { game in
                guard let score = game.score(at: now) else { return nil }
                let home = game.team1.teamId == team
                let ours = home ? score.home : score.away, theirs = home ? score.away : score.home
                return ours == theirs ? "U" : (ours > theirs ? "S" : "N")
            }.joined(separator: " ")
    }
    static func project(_ base: [SBWTableRow], games: [SBWGame], league: SBWLeague,
                        at now: Date, fresh: Bool) -> SBWTable {
        let unchanged = SBWTable(rows: base, provisional: false)
        guard fresh, !league.isCup, base.count == league.teamCount,
              Set(base.map(\.teamInfoId)).count == base.count else { return unchanged }
        let scope = games.filter { $0.leagueShortcut == league.rawValue }
        guard Set(scope.map(\.leagueSeason)).count <= 1 else { return unchanged }
        let finished = scope.filter { $0.confirmedFinal(at: now) }
        // A season-ledger check prevents adding scores already reflected by the source table.
        for row in base {
            let own = finished.filter { $0.team1.teamId == row.teamInfoId || $0.team2.teamId == row.teamInfoId }
            var wins = 0, draws = 0, losses = 0, goals = 0, against = 0
            for game in own {
                guard let score = game.score(at: now), score.phase == 1 else { return unchanged }
                let home = game.team1.teamId == row.teamInfoId
                let a = home ? score.home : score.away, b = home ? score.away : score.home
                goals += a; against += b
                if a == b { draws += 1 } else if a > b { wins += 1 } else { losses += 1 }
            }
            guard row.matches == own.count, row.won == wins, row.draw == draws, row.lost == losses,
                  row.points == wins * 3 + draws, row.goals == goals, row.opponentGoals == against,
                  row.goalDiff == goals - against else { return unchanged }
        }
        let active = scope.filter { game in
            guard !game.matchIsFinished, let kickoff = game.kickoff, let score = game.score(at: now), (score.phase == 1 || score.phase == -1) else { return false }
            return kickoff <= now && now.timeIntervalSince(kickoff) <= 4 * 3600
        }
        guard !active.isEmpty, Set(active.map(\.matchID)).count == active.count else { return unchanged }
        let participating = active.flatMap { [$0.team1.teamId, $0.team2.teamId] }
        guard Set(participating).count == participating.count else { return unchanged }
        var rows = base
        for game in active {
            guard let score = game.score(at: now),
                  let h = rows.firstIndex(where: { $0.teamInfoId == game.team1.teamId }),
                  let a = rows.firstIndex(where: { $0.teamInfoId == game.team2.teamId }) else { return unchanged }
            for (index, ours, theirs) in [(h, score.home, score.away), (a, score.away, score.home)] {
                rows[index].matches += 1; rows[index].goals = (rows[index].goals ?? 0) + ours
                rows[index].opponentGoals = (rows[index].opponentGoals ?? 0) + theirs
                rows[index].goalDiff += ours - theirs
                if ours > theirs { rows[index].won += 1; rows[index].points += 3 }
                else if ours == theirs { rows[index].draw += 1; rows[index].points += 1 }
                else { rows[index].lost += 1 }
            }
        }
        let original = Dictionary(uniqueKeysWithValues: base.enumerated().map { ($0.element.teamInfoId, $0.offset) })
        rows.sort {
            if $0.points != $1.points { return $0.points > $1.points }
            if $0.goalDiff != $1.goalDiff { return $0.goalDiff > $1.goalDiff }
            if $0.goals != $1.goals { return ($0.goals ?? 0) > ($1.goals ?? 0) }
            return original[$0.teamInfoId, default: 0] < original[$1.teamInfoId, default: 0]
        }
        return SBWTable(rows: rows, provisional: true)
    }
}

// StatBar HSV portrait widget v1: shared, versioned data; no private container paths.
struct SBWHSVPolicy: Codable, Equatable, Sendable {
    var version = 1
    let enabled: Bool
    let spoiler: Bool
    var goal: String? = nil
    var boundary: Int? = nil
    var effectiveGoal: String { goal ?? "safety" }
    var effectiveBoundary: Int { boundary ?? 16 }
    var allowed: Bool { version == 1 && enabled && !spoiler }
}
struct SBWHSVTeam: Codable, Sendable { let name: String; let points: Int }
struct SBWHSVFixture: Codable, Equatable, Sendable, Identifiable {
    let id: Int; let home: String; let away: String; let kickoff: Date?
    let finished: Bool; let homeScore: Int?; let awayScore: Int?; let included: Int?
    var outcome: Int? {
        guard let h = homeScore, let a = awayScore, h >= 0, a >= 0 else { return nil }
        return h == a ? 1 : (h > a ? 0 : 2)
    }
    var hsv: Bool { SBWHSVMath.isHSV(home) || SBWHSVMath.isHSV(away) }
    var score: String? { outcome == nil ? nil : "\(homeScore!):\(awayScore!)" }
}
struct SBWHSVMetric: Codable, Equatable, Sendable {
    let points: Int; let gap16: Int; let gap17: Int; let gap18: Int; let best: Int; let worst: Int
    var targetGap: Int? = nil
    var lowerGaps: [Int]? = nil
    var comparisonBoundary: Int? = nil
    var climb: Bool? = nil
    var boundary: Int { comparisonBoundary ?? 16 }
    var gap: Int { targetGap ?? gap16 }
    var lower: [Int] { lowerGaps ?? [gap17, gap18] }
    var priority: [Int] { SBWHSVMath.priority21(gap: gap, best: best, worst: worst, points: points, lower: lower, climb: climb ?? false) }
    var rank: String { best == worst ? String(best) : "\(best)–\(worst)" }
}
struct SBWHSVInput: Codable, Sendable {
    var version = 1
    let season: Int; let round: Int
    var at: Date; var tableAt: Date; var gamesAt: Date
    let table: [SBWHSVTeam]; let games: [SBWHSVFixture]
    var goal: String? = nil
    var boundary: Int? = nil
    var effectiveGoal: String { goal ?? "safety" }
    var effectiveBoundary: Int { boundary ?? 16 }
    var fetchedAt: Date { min(at, min(tableAt, gamesAt)) }
    func fresh(_ now: Date) -> Bool {
        [at, tableAt, gamesAt].allSatisfy { (-5.0...300.0).contains(now.timeIntervalSince($0)) }
    }
    func semanticData() -> Data? {
        var copy = self
        copy.at = Date(timeIntervalSince1970: 0); copy.tableAt = copy.at; copy.gamesAt = copy.at
        let encoder = JSONEncoder(); encoder.outputFormatting = .sortedKeys
        return try? encoder.encode(copy)
    }
}
enum SBWHSVTone: String, Codable, Sendable { case good, equal, secondary, bad }
struct SBWHSVVariants: Sendable {
    let rows: [SBWHSVMetric]; let selected: Int?
    var best: SBWHSVMetric { rows.max { $0.priority.lexicographicallyPrecedes($1.priority) }! }
    var preferred: [Int] { rows.indices.filter { rows[$0].priority == best.priority } }
    var tone: SBWHSVTone? {
        guard let selected else { return nil }
        if rows.allSatisfy({ $0.priority == rows[selected].priority }) { return .equal }
        if rows[selected].priority == best.priority { return .good }
        let left = rows[selected].priority, right = best.priority
        let first = left.indices.first { left[$0] != right[$0] }!
        return first < ((rows[selected].climb ?? false) ? 2 : 1) ? .bad : .secondary
    }
    var explanation: String {
        guard let selected else { return preferred.count == 3 ? "Alle Ausgänge gleichwertig" : "Günstig wäre: " + preferred.map { ["Heimsieg","Remis","Auswärtssieg"][$0] }.joined(separator: "/") }
        return SBWHSVMath.reason21(value: rows[selected].priority, best: best.priority,
            rows: rows.map(\.priority), boundary: best.boundary, climb: best.climb ?? false)
    }
    var compactExplanation: String {
        guard let selected else { return explanation }
        switch tone {
        case .equal?: return "Gleichwertig"
        case .good?: return "Günstig"
        case .bad?: return "Hauptziel schlechter"
        case .secondary?:
            let left = rows[selected].priority, right = best.priority
            if let i = left.indices.first(where: { left[$0] != right[$0] }), i >= 4 {
                return "Nebenziel Δ\(best.boundary + i - 3) schlechter"
            }
            return "Nebenziel schlechter"
        case nil: return "Nicht bewertet"
        }
    }
}
enum SBWHSVMath {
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

    static func canonical(_ name: String) -> String {
        name.folding(options: [.diacriticInsensitive,.caseInsensitive], locale: Locale(identifier: "de_DE"))
            .lowercased().filter { $0.isLetter || $0.isNumber }
    }
    static func isHSV(_ name: String) -> Bool { ["hamburgersv","hsv"].contains(canonical(name)) }
    static func validate(_ input: SBWHSVInput) throws {
        let names = input.table.map { canonical($0.name) }
        guard input.version == 1, ["safety", "climb"].contains(input.effectiveGoal), (1...18).contains(input.effectiveBoundary),
              (2000...2100).contains(input.season), (1...34).contains(input.round),
              names.count == 18, Set(names).count == 18, !names.contains(""),
              input.table.filter({ isHSV($0.name) }).count == 1,
              input.games.count == 9, Set(input.games.map(\.id)).count == 9,
              input.games.allSatisfy({ $0.id > 0 && canonical($0.home) != canonical($0.away) }),
              Set(input.games.flatMap { [canonical($0.home),canonical($0.away)] }) == Set(names) else { throw SBWError.invalidData }
    }
    static func metric(_ points: [Int], hsv: Int, boundary: Int = 16, climb: Bool = false) -> SBWHSVMetric {
        let ours = points[hsv], ordered = points.sorted(by: >)
        return SBWHSVMetric(points: ours, gap16: ours-ordered[15], gap17: ours-ordered[16], gap18: ours-ordered[17],
            best: 1+points.filter { $0 > ours }.count, worst: points.filter { $0 >= ours }.count,
            targetGap: ours-ordered[boundary-1], lowerGaps: ordered.dropFirst(boundary).map { ours-$0 },
            comparisonBoundary: boundary, climb: climb)
    }
    static func summary(_ input: SBWHSVInput) throws -> SBWHSVMetric {
        try validate(input)
        return metric(input.table.map(\.points), hsv: input.table.firstIndex { isHSV($0.name) }!, boundary: input.effectiveBoundary, climb: input.effectiveGoal == "climb")
    }
    static func evaluate(_ input: SBWHSVInput, game: SBWHSVFixture, now: Date) throws -> SBWHSVVariants {
        try validate(input)
        guard input.fresh(now), input.games.contains(game),
              let h = input.table.firstIndex(where: { canonical($0.name) == canonical(game.home) }),
              let a = input.table.firstIndex(where: { canonical($0.name) == canonical(game.away) }), h != a else { throw SBWError.invalidData }
        let selected: Int?
        if game.finished {
            guard game.kickoff.map({ $0 <= input.at }) ?? true, let outcome = game.outcome, game.included == outcome else { throw SBWError.invalidData }
            selected = outcome
        } else if let kickoff = game.kickoff, kickoff > input.at {
            guard game.outcome == nil, game.homeScore == nil, game.awayScore == nil, game.included == nil else { throw SBWError.invalidData }
            selected = nil
        } else {
            guard let kickoff = game.kickoff, (0...9000.0).contains(input.at.timeIntervalSince(kickoff)),
                  let outcome = game.outcome, game.included == outcome else { throw SBWError.invalidData }
            selected = outcome
        }
        let hsv = input.table.firstIndex { isHSV($0.name) }!
        var points = input.table.map(\.points)
        if let selected { points[h] -= [3,1,0][selected]; points[a] -= [0,1,3][selected] }
        let rows = (0..<3).map { outcome -> SBWHSVMetric in
            var changed = points; changed[h] += [3,1,0][outcome]; changed[a] += [0,1,3][outcome]
            return metric(changed,hsv: hsv, boundary: input.effectiveBoundary, climb: input.effectiveGoal == "climb")
        }
        return SBWHSVVariants(rows: rows, selected: selected)
    }
    static func ordered(_ input: SBWHSVInput) -> [SBWHSVFixture] {
        func group(_ game: SBWHSVFixture) -> Int { game.hsv ? 0 : (game.finished ? 3 : (game.included != nil ? 1 : 2)) }
        return input.games.sorted {
            if group($0) != group($1) { return group($0) < group($1) }
            return ($0.kickoff ?? .distantFuture, $0.id) < ($1.kickoff ?? .distantFuture, $1.id)
        }
    }
}
struct SBWHSVStore: Sendable {
    static let group = "8Z2DKM5LZ9.com.getstatbar.statbar.hsvwidget"
    static let kind = "StatBar.Mac.HSVCheck.v1"
    let directory: URL?
    init(directory: URL? = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: SBWHSVStore.group)) { self.directory = directory }
    private func read<T: Decodable>(_ name: String, as type: T.Type) -> T? {
        guard let directory, let bytes = try? Data(contentsOf: directory.appendingPathComponent(name)), bytes.count <= 1024*1024 else { return nil }
        return try? JSONDecoder().decode(type,from: bytes)
    }
    private func write<T: Encodable>(_ value: T, name: String) throws {
        guard let directory else { throw SBWError.invalidScope }
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try JSONEncoder().encode(value).write(to: directory.appendingPathComponent(name), options: .atomic)
    }
    func policy() -> SBWHSVPolicy? {
        guard let value = read("hsv-policy-v1.json",as: SBWHSVPolicy.self), value.version == 1 else { return nil }; return value
    }
    func setPolicy(_ value: SBWHSVPolicy) throws -> Bool {
        let changed = policy() != value
        if changed { try write(value,name: "hsv-policy-v1.json") }
        if !value.allowed, let directory { try? FileManager.default.removeItem(at: directory.appendingPathComponent("hsv-input-v1.json")) }
        return changed
    }
    func input() -> SBWHSVInput? {
        guard let policy = policy(), policy.allowed, let input = read("hsv-input-v1.json",as: SBWHSVInput.self),
              input.effectiveGoal == policy.effectiveGoal, input.effectiveBoundary == policy.effectiveBoundary,
              (try? SBWHSVMath.validate(input)) != nil else { return nil }
        return input
    }
    func setInput(_ value: SBWHSVInput) throws {
        guard let policy = policy(), policy.allowed, value.effectiveGoal == policy.effectiveGoal,
              value.effectiveBoundary == policy.effectiveBoundary else { throw SBWError.invalidScope }
        try SBWHSVMath.validate(value)
        if let old = input(), old.fetchedAt > value.fetchedAt { return }
        try write(value,name: "hsv-input-v1.json")
    }
}


// Build 13: the Combine callback is explicitly nonisolated and Sendable.
enum SBWHSVPreferencesObservation {
    nonisolated static func observe(_ callback: @escaping @MainActor @Sendable () async -> Void) -> AnyCancellable {
        NotificationCenter.default.publisher(for: UserDefaults.didChangeNotification)
            .receive(on: DispatchQueue.main)
            .sink { @Sendable _ in
                Task { @MainActor in await callback() }
            }
    }
}
