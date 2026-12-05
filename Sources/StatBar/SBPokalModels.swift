import Foundation

// StatBar DFB-Pokal v1. Explicit KO semantics; no league-point projection.
enum SBPokalCompetition: String, CaseIterable, Identifiable, Sendable {
    case men = "ger.dfb", women = "ger.dfb.w"
    var id: String { rawValue }
    var shortcut: String { self == .men ? "dfb" : "dfbf" }
    var title: String { self == .men ? "DFB-Pokal · Männer" : "DFB-Pokal · Frauen" }
    var hsvName: String { self == .men ? "Hamburger SV" : FrauenBundesliga.hsvName }
    static func paired(with league: HSVSimLeague) -> Self { league == .men ? .men : .women }
    func involves(_ game: OLGame) -> Bool {
        OpenLigaIdentity.same(game.team1.teamName, hsvName) || OpenLigaIdentity.same(game.team2.teamName, hsvName)
    }
}
enum SBPokalIdentity {
    static func normalize(_ game: OLGame, leagueID: String) -> OLGame {
        FrauenBundesliga.normalize(game, leagueID: leagueID == SBPokalCompetition.women.rawValue ? FrauenBundesliga.leagueID : leagueID)
    }
    static func normalize(_ row: OLTableRow, leagueID: String) -> OLTableRow {
        FrauenBundesliga.normalize(row, leagueID: leagueID)
    }
}
enum SBPokalPhase: Int, Sendable, Comparable {
    case unknown = -1, half = 0, regulation = 1, extra = 2, penalties = 3
    static func < (a: Self, b: Self) -> Bool { a.rawValue < b.rawValue }
    var title: String {
        switch self {
        case .unknown: return "Gemeldeter Stand, Phase nicht zugeordnet"
        case .half: return "Halbzeit"
        case .regulation: return "Nach 90 Minuten"
        case .extra: return "Nach Verlängerung"
        case .penalties: return "Nach Elfmeterschießen (Quellenwert)"
        }
    }
    static func of(_ result: OLResult) -> Self {
        if let kind = result.resultTypeKind, !kind.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            switch kind.lowercased() {
            case "halftime": return .half
            case "after90minutes": return .regulation
            case "afterextratime": return .extra
            case "afterpenalties": return .penalties
            default: return .unknown
            }
        }
        // Compatibility only for old records lacking Kind, never override an explicit Kind.
        switch result.resultTypeID {
        case 1: return .half
        case 2: return .regulation
        case 4: return .extra
        case 5: return .penalties
        default: return .unknown
        }
    }
}
struct SBPokalScore: Equatable, Hashable, Sendable {
    let home: Int
    let away: Int
    var text: String { "\(home):\(away)" }
}
struct SBPokalResolution: Sendable {
    let score: SBPokalScore?
    let phase: SBPokalPhase
    let winner: Int?
    let problem: String?
}
struct SBPokalSnapshot: Sendable {
    let competition: SBPokalCompetition
    let season: Int
    let games: [OLGame]
    let fetchedAt: Date?
    let assembledAt: Date
    let stale: Bool
}
enum SBPokalLogic {
    static func isCup(_ id: String) -> Bool { SBPokalCompetition(rawValue: id) != nil }
    static func acceptsHSV(_ match: Match, league: HSVSimLeague) -> Bool {
        (match.league == league.rawValue || match.league == SBPokalCompetition.paired(with: league).rawValue)
            && (OpenLigaIdentity.same(match.homeTeam, league.hsvName) || OpenLigaIdentity.same(match.awayTeam, league.hsvName))
    }
    static func resolve(_ game: OLGame) -> SBPokalResolution {
        let results = game.matchResults ?? []
        let known = results.filter { SBPokalPhase.of($0) != .unknown }
        let phase = known.map(SBPokalPhase.of).max() ?? .unknown
        let highest = known.filter { SBPokalPhase.of($0) == phase }
        let scores = Set(highest.map { SBPokalScore(home: $0.pointsTeam1, away: $0.pointsTeam2) })
        if scores.count > 1 || highest.contains(where: { $0.pointsTeam1 < 0 || $0.pointsTeam2 < 0 }) {
            return SBPokalResolution(score: nil, phase: phase, winner: nil, problem: "Widersprüchliche oder ungültige Phasenergebnisse; Entscheidung offen.")
        }
        var score = scores.first
        var shownPhase = phase
        // A goal log is a reported score, never proof of a KO decision or its phase.
        if (!game.matchIsFinished && phase <= .regulation) || score == nil {
            if let goal = (game.goals ?? []).filter({ $0.scoreTeam1 >= 0 && $0.scoreTeam2 >= 0 }).max(by: { $0.goalID < $1.goalID }) {
                score = SBPokalScore(home: goal.scoreTeam1, away: goal.scoreTeam2); shownPhase = .unknown
            }
        }
        let unknown = results.contains { SBPokalPhase.of($0) == .unknown }
        let regulation = known.filter { SBPokalPhase.of($0) == .regulation }
        let extra = known.filter { SBPokalPhase.of($0) == .extra }
        let inconsistent90 = phase > .regulation && regulation.contains { $0.pointsTeam1 != $0.pointsTeam2 }
        let inconsistentExtra = phase == .penalties && extra.contains { $0.pointsTeam1 != $0.pointsTeam2 }
        let decreased = regulation.contains { normal in extra.contains { $0.pointsTeam1 < normal.pointsTeam1 || $0.pointsTeam2 < normal.pointsTeam2 } }
        if inconsistent90 || inconsistentExtra || decreased {
            return SBPokalResolution(score: score, phase: shownPhase, winner: nil, problem: "Phasenergebnisse widersprechen einem eindeutigen K.-o.-Verlauf; Entscheidung offen.")
        }
        let decisive = game.matchIsFinished && phase >= .regulation && !unknown && shownPhase == phase
            && game.team1.teamId > 0 && game.team2.teamId > 0 && game.team1.teamId != game.team2.teamId
        let winner: Int?
        if decisive, let score, score.home != score.away { winner = score.home > score.away ? game.team1.teamId : game.team2.teamId }
        else { winner = nil }
        return SBPokalResolution(score: score, phase: shownPhase, winner: winner,
            problem: unknown ? "Nicht zugeordneter Ergebnistyp; Entscheidung nicht eindeutig belegt." : (game.matchIsFinished && winner == nil ? "Beendet gemeldet, aber Weiterkommen nicht eindeutig belegt." : nil))
    }
    static func roundName(_ game: OLGame) -> String {
        if let name = game.group?.groupName, !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return name }
        return game.group.map { "Runde \($0.groupOrderID)" } ?? "Runde nicht zugeordnet"
    }
    static func games(_ input: [OLGame], round: Int = -1, hsvOnly: Bool = false, competition: SBPokalCompetition) -> [OLGame] {
        input.filter { (round == -1 || ($0.group?.groupOrderID ?? Int.min) == round) && (!hsvOnly || competition.involves($0)) }.sorted {
            if $0.group?.groupOrderID != $1.group?.groupOrderID { return ($0.group?.groupOrderID ?? Int.max) < ($1.group?.groupOrderID ?? Int.max) }
            if $0.kickoff != $1.kickoff { return ($0.kickoff ?? .distantFuture) < ($1.kickoff ?? .distantFuture) }
            return $0.matchID < $1.matchID
        }
    }
    static func initialRound(_ games: [OLGame], now: Date) -> Int {
        let open = games.filter { !$0.matchIsFinished && $0.kickoff != nil }.sorted { ($0.kickoff ?? .distantFuture) < ($1.kickoff ?? .distantFuture) }
        let due = open.first { ($0.kickoff ?? .distantFuture) >= now.addingTimeInterval(-2 * 86400) }
        return due?.group?.groupOrderID ?? games.compactMap { $0.group?.groupOrderID }.max() ?? -1
    }
    static func asMatch(_ raw: OLGame, competition: SBPokalCompetition, now: Date, stale: Bool) -> Match {
        let game = SBPokalIdentity.normalize(raw, leagueID: competition.rawValue)
        let result = resolve(game)
        let upcoming = !game.matchIsFinished && (game.kickoff.map { $0 > now } ?? true)
        let visible = upcoming ? nil : result.score
        let final = result.winner != nil
        let status = final ? "final" : (upcoming ? "pre" : (visible != nil ? "reported" : "unknown"))
        let clock = final ? (result.phase == .penalties ? "n.E." : (result.phase == .extra ? "n.V." : "FT")) : (visible != nil ? "Stand" : "offen")
        var detail = competition.title + " · " + roundName(game) + " · Daten: OpenLigaDB (ODbL)"
        if let visible { detail += " · \(result.phase.title): \(visible.text)" }
        if let winner = result.winner { detail += " · Weiterkommen gemeldet: " + (winner == game.team1.teamId ? game.team1.teamName : game.team2.teamName) }
        if let problem = result.problem { detail += " · " + problem }
        if !game.matchIsFinished && !upcoming { detail += " · Live-Status nicht bestätigt" }
        if let update = game.lastUpdateDateTime { detail += " · Quellenstand: " + update }
        if stale { detail += " · Abruf fehlgeschlagen, gespeicherte Daten" }
        return Match(sport: .soccer, league: competition.rawValue, homeTeam: game.team1.teamName, awayTeam: game.team2.teamName,
            homeScore: visible?.home ?? 0, awayScore: visible?.away ?? 0, status: status, gameClock: upcoming ? "" : clock,
            detail: detail, homeLogo: OpenLigaIdentity.safeLogo(game.team1.teamIconUrl), awayLogo: OpenLigaIdentity.safeLogo(game.team2.teamIconUrl),
            kickoff: game.kickoff, gameURL: nil, homeColor: nil, awayColor: nil, espnEventID: "oldb:\(game.matchID)",
            homeTeamID: String(game.team1.teamId), awayTeamID: String(game.team2.teamId), stage: roundName(game))
    }
    static func detail(_ game: OLGame, competition: SBPokalCompetition, stale: Bool) -> MatchDetail {
        let match = asMatch(game, competition: competition, now: Date(), stale: stale)
        let resolution = resolve(game)
        var info = [InfoItem(label: "Wettbewerb", value: competition.title), InfoItem(label: "Runde", value: roundName(game)),
            InfoItem(label: "Datenquelle", value: "OpenLigaDB · https://www.openligadb.de · ODbL 1.0"),
            InfoItem(label: "Status", value: match.detail)]
        for phase in [SBPokalPhase.regulation, .extra, .penalties] {
            let scores = Set((game.matchResults ?? []).filter { SBPokalPhase.of($0) == phase }.map { SBPokalScore(home: $0.pointsTeam1, away: $0.pointsTeam2) })
            if scores.count == 1, let score = scores.first, score.home >= 0, score.away >= 0 { info.append(InfoItem(label: phase.title, value: score.text)) }
        }
        if let problem = resolution.problem { info.append(InfoItem(label: "Entscheidung", value: problem)) }
        if let stadium = game.location?.locationStadium { info.append(InfoItem(label: "Stadion", value: stadium)) }
        if let viewers = game.numberOfViewers { info.append(InfoItem(label: "Zuschauer", value: String(viewers))) }
        info.append(InfoItem(label: "Ergebnisdarstellung", value: "Phasenergebnisse werden getrennt angezeigt. Elfmeterschießen ist der Quellenwert; keine Addition zum Stand nach 90/120 Minuten."))
        info.append(InfoItem(label: "K.-o.-Wettbewerb", value: "Keine Ligatabelle, Ligapunkte oder Berechnung eines Abstands zu Platz 16. Nicht angelegte spätere Runden werden nicht erfunden."))
        let events = (game.goals ?? []).sorted { $0.goalID > $1.goalID }.map { goal in
            KeyEvent(id: String(goal.goalID), clock: goal.matchMinute.map { "\($0)'" } ?? "",
                text: "\(goal.scoreTeam1):\(goal.scoreTeam2) · \(goal.goalGetterName ?? "Torschütze unbekannt")" + (goal.isPenalty == true ? " (Elfmeter)" : "") + (goal.isOwnGoal == true ? " (Eigentor)" : ""), kind: .goal)
        }
        return MatchDetail(matchID: match.matchID, events: events, info: info, standings: [], form: [], headToHead: [])
    }
    static func teamPage(_ games: [OLGame], competition: SBPokalCompetition, id: Int, name: String, stale: Bool) -> TeamPage {
        let schedule = games.filter { $0.team1.teamId == id || $0.team2.teamId == id }.map { game -> TeamGame in
            let result = resolve(game), home = game.team1.teamId == id
            let outcome: FormResult.Outcome = result.winner.map { $0 == id ? .win : .loss } ?? .unknown
            return TeamGame(id: "oldb:\(game.matchID)", date: game.kickoff?.formatted(date: .abbreviated, time: .shortened) ?? "Termin offen",
                opponent: home ? game.team2.teamName : game.team1.teamName, homeAway: home ? "vs" : "@",
                line: game.matchIsFinished ? (result.score.map { home ? $0.text : "\($0.away):\($0.home)" } ?? "Entscheidung offen") + " · " + result.phase.title : "",
                outcome: outcome, played: game.matchIsFinished, kickoff: game.kickoff)
        }
        return TeamPage(team: name, results: schedule.filter(\.played).sorted { ($0.kickoff ?? .distantPast) > ($1.kickoff ?? .distantPast) },
            fixtures: schedule.filter { !$0.played }.sorted { ($0.kickoff ?? .distantFuture) < ($1.kickoff ?? .distantFuture) }, standings: [])
    }
}
