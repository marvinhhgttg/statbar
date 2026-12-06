import Foundation

// Build 22: lädt die Ergebnis-Historie für das Elo-Modell (aktuelle und vier vorherige Spielzeiten,
// 1. bis 3. Liga) direkt von OpenLigaDB und hält das Modell sechs Stunden im Speicher.
// Eigener, sparsamer Abruf: vergangene Spielzeiten nur einmal pro App-Start, die laufende bei Bedarf neu.

/// Einzelne fehlerhafte Einträge überspringen statt die ganze Spielzeit zu verwerfen
struct HSVEloLenient<T: Decodable>: Decodable {
    let value: T?
    init(from decoder: Decoder) throws { value = try? T(from: decoder) }
}

struct HSVEloRawMatch: Decodable {
    struct Team: Decodable { let teamName: String }
    struct Result: Decodable { let resultTypeID: Int?; let pointsTeam1: Int?; let pointsTeam2: Int? }
    let matchID: Int
    let matchDateTimeUTC: String?
    let matchIsFinished: Bool?
    let team1: Team
    let team2: Team
    let matchResults: [Result]?
}

actor HSVEloService {
    static let shared = HSVEloService()
    private var pastCache: [String: [HSVEloMatch]] = [:]
    private var model: (season: Int, at: Date, value: HSVEloModel)?
    private let session: URLSession = {
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 20
        return URLSession(configuration: config)
    }()

    static let leagues: [(shortcut: String, tier: Int)] = [("bl1", 1), ("bl2", 2), ("bl3", 3)]

    func model(season: Int, maxAge: TimeInterval = 6 * 3600) async -> HSVEloModel? {
        if let model, model.season == season, Date().timeIntervalSince(model.at) < maxAge { return model.value }
        var all: [HSVEloMatch] = []
        for year in (season - 4)...season {
            for league in Self.leagues {
                let key = "\(league.shortcut)/\(year)"
                if year < season, let cached = pastCache[key] { all += cached; continue }
                guard let matches = await load(key, season: year, tier: league.tier) else { continue }
                if year < season { pastCache[key] = matches }
                all += matches
            }
        }
        guard all.contains(where: { $0.season == season }) else { return model?.value }
        let value = HSVEloModel.build(all, currentSeason: season, key: OpenLigaIdentity.canonical)
        model = (season, Date(), value)
        return value
    }

    private func load(_ key: String, season: Int, tier: Int) async -> [HSVEloMatch]? {
        guard let url = URL(string: "https://api.openligadb.de/getmatchdata/\(key)") else { return nil }
        do {
            let (data, response) = try await session.data(from: url)
            guard (response as? HTTPURLResponse)?.statusCode == 200 else { return nil }
            return Self.parse(try JSONDecoder().decode([HSVEloLenient<HSVEloRawMatch>].self, from: data).compactMap(\.value), season: season, tier: tier)
        } catch { return nil }
    }

    static func parse(_ raw: [HSVEloRawMatch], season: Int, tier: Int) -> [HSVEloMatch] {
        let iso = ISO8601DateFormatter()
        return raw.compactMap { match in
            guard let stamp = match.matchDateTimeUTC, let kickoff = iso.date(from: stamp) else { return nil }
            let final = match.matchResults?.first { $0.resultTypeID == 2 }
            return HSVEloMatch(id: match.matchID, season: season, tier: tier, home: match.team1.teamName, away: match.team2.teamName,
                kickoff: kickoff, homeGoals: final?.pointsTeam1, awayGoals: final?.pointsTeam2,
                finished: (match.matchIsFinished ?? false) && final != nil)
        }
    }
}
