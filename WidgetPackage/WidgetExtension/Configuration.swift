import AppIntents
import Foundation

enum SBWTableLeague: String, AppEnum {
    case bundesliga, second, women
    static var typeDisplayRepresentation: TypeDisplayRepresentation { "Liga" }
    static var caseDisplayRepresentations: [Self: DisplayRepresentation] {
        [.bundesliga: "Bundesliga", .second: "2. Bundesliga", .women: "Frauen-Bundesliga"]
    }
    var league: SBWLeague { switch self { case .bundesliga: .bundesliga; case .second: .second; case .women: .women } }
}
enum SBWMatchLeague: String, AppEnum {
    case bundesliga, second, women, cup, womenCup
    static var typeDisplayRepresentation: TypeDisplayRepresentation { "Wettbewerb" }
    static var caseDisplayRepresentations: [Self: DisplayRepresentation] {
        [.bundesliga: "Bundesliga", .second: "2. Bundesliga", .women: "Frauen-Bundesliga",
         .cup: "DFB-Pokal Männer", .womenCup: "DFB-Pokal Frauen"]
    }
    var league: SBWLeague { switch self {
        case .bundesliga: .bundesliga; case .second: .second; case .women: .women
        case .cup: .cup; case .womenCup: .womenCup
    } }
}
enum SBWDayScope: String, AppEnum {
    case all, bundesliga, second, women, cup, womenCup
    static var typeDisplayRepresentation: TypeDisplayRepresentation { "Wettbewerbe" }
    static var caseDisplayRepresentations: [Self: DisplayRepresentation] {
        [.all: "Alle fünf Wettbewerbe", .bundesliga: "Bundesliga", .second: "2. Bundesliga", .women: "Frauen-Bundesliga",
         .cup: "DFB-Pokal Männer", .womenCup: "DFB-Pokal Frauen"]
    }
    var leagues: [SBWLeague] {
        switch self { case .all: SBWLeague.allCases
        case .bundesliga: [.bundesliga]; case .second: [.second]; case .women: [.women]
        case .cup: [.cup]; case .womenCup: [.womenCup] }
    }
}
struct SBWTableIntent: WidgetConfigurationIntent {
    static var title: LocalizedStringResource { "Tabelle konfigurieren" }
    @Parameter(title: "Liga", default: .bundesliga) var league: SBWTableLeague
    @Parameter(title: "Saisonbeginn (leer = aktuell)") var season: Int?
    @Parameter(title: "Ausführlich: Sp/S/U/N/Tore/Punkte/Form", default: false) var detailed: Bool
    @Parameter(title: "Ergebnisse und Tabelle ausblenden", default: true) var hideScores: Bool
}
struct SBWMatchIntent: WidgetConfigurationIntent {
    static var title: LocalizedStringResource { "Partie konfigurieren" }
    @Parameter(title: "Wettbewerb", default: .bundesliga) var league: SBWMatchLeague
    @Parameter(title: "Saisonbeginn (leer = aktuell)") var season: Int?
    @Parameter(title: "Partie") var match: SBWMatchEntity?
    @Parameter(title: "Ergebnisse ausblenden", default: true) var hideScores: Bool
}
struct SBWDayIntent: WidgetConfigurationIntent {
    static var title: LocalizedStringResource { "Heutige Spiele konfigurieren" }
    @Parameter(title: "Wettbewerbe", default: .all) var scope: SBWDayScope
    @Parameter(title: "Beendete Partien anzeigen", default: true) var includeFinished: Bool
    @Parameter(title: "Ergebnisse ausblenden", default: true) var hideScores: Bool
}
struct SBWMatchEntity: AppEntity {
    static var typeDisplayRepresentation: TypeDisplayRepresentation { "Partie" }
    static var defaultQuery: SBWMatchQuery { SBWMatchQuery() }
    let id: String
    let label: String
    var displayRepresentation: DisplayRepresentation { DisplayRepresentation(title: "\(label)") }
    init?(_ game: SBWGame) {
        guard let key = game.key else { return nil }
        id = key.id
        let day = game.kickoff?.formatted(date: .abbreviated, time: .shortened) ?? "Termin offen"
        label = "\(game.team1.teamName) – \(game.team2.teamName) · \(day) · \(key.season)/\(key.season + 1)"
    }
}
struct SBWMatchQuery: EntityStringQuery {
    @IntentParameterDependency<SBWMatchIntent>(\.$league) var leagueIntent
    @IntentParameterDependency<SBWMatchIntent>(\.$season) var seasonIntent
    private var league: SBWLeague { leagueIntent?.league.league ?? .bundesliga }
    private var season: Int { seasonIntent?.season ?? SBWMath.season() }
    func entities(for identifiers: [String]) async throws -> [SBWMatchEntity] {
        var result: [SBWMatchEntity] = []
        for id in identifiers {
            guard let key = SBWKey(id) else { continue }
            if let game = try? await SBWClient.shared.match(key).value, let entity = SBWMatchEntity(game) { result.append(entity) }
        }
        return result
    }
    func suggestedEntities() async throws -> [SBWMatchEntity] {
        let games = try await SBWClient.shared.games(league: league, season: season).value
        let now = Date()
        return games.sorted { abs(($0.kickoff ?? .distantPast).timeIntervalSince(now)) < abs(($1.kickoff ?? .distantPast).timeIntervalSince(now)) }
            .prefix(40).compactMap(SBWMatchEntity.init)
    }
    func entities(matching string: String) async throws -> [SBWMatchEntity] {
        let games = try await SBWClient.shared.games(league: league, season: season).value
        let query = string.trimmingCharacters(in: .whitespacesAndNewlines)
        return games.filter { query.isEmpty || ($0.team1.teamName + " " + $0.team2.teamName).localizedStandardContains(query) }
            .sorted { ($0.kickoff ?? .distantFuture) < ($1.kickoff ?? .distantFuture) }.compactMap(SBWMatchEntity.init)
    }
}


struct SBWHSVIntent: WidgetConfigurationIntent {
    static var title: LocalizedStringResource { "HSV-Spieltagscheck konfigurieren" }
    @Parameter(title: "Ergebnisse und Bewertungen ausblenden", default: true) var hideScores: Bool
}
