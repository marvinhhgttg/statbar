import Foundation

// Build 22: Elo-Prognose wie in Mein HSV (meinhsv.pplx.app).
// Eigene Elo-Werte aus OpenLigaDB-Ergebnissen mehrerer Spielzeiten und Ligen (1.–3. Liga),
// Auf- und Absteiger nehmen ihre Stärke mit. Aus dem Elo-Abstand werden Sieg/Remis/Niederlage
// per geordnetem Logit berechnet, dessen zwei Parameter an den Vorjahren geeicht sind.
// Reine Rechenlogik ohne UI- und Netzabhängigkeit.

struct HSVEloMatch: Sendable, Equatable {
    let id: Int
    let season: Int
    let tier: Int
    let home: String
    let away: String
    let kickoff: Date
    let homeGoals: Int?
    let awayGoals: Int?
    let finished: Bool
}

struct HSVEloProbabilities: Sendable, Equatable {
    let home: Double
    let draw: Double
    let away: Double
    /// Aus Sicht eines Teams: Sieg, Remis, Niederlage
    func perspective(homeTeam: Bool) -> (win: Double, draw: Double, loss: Double) {
        homeTeam ? (home, draw, away) : (away, draw, home)
    }
}

struct HSVEloCalibration: Sendable, Equatable {
    let scale: Double
    let drawWidth: Double
    let samples: Int
}

struct HSVEloModel: Sendable {
    static let k = 22.0, homeAdvantage = 55.0, regress = 0.2
    static let anchor: [Int: Double] = [1: 1600, 2: 1420, 3: 1260]

    let ratings: [String: Double]
    let calibration: HSVEloCalibration
    let firstSeason: Int?

    /// - Parameters:
    ///   - matches: alle Partien (beliebige Ligen und Spielzeiten)
    ///   - currentSeason: Spielzeit, deren Spiele nicht zur Eichung zählen
    ///   - key: Namensnormierung (z. B. OpenLigaIdentity.canonical)
    static func build(_ matches: [HSVEloMatch], currentSeason: Int, key: (String) -> String = { $0 }) -> HSVEloModel {
        var rating: [String: Double] = [:]
        var samples: [(dr: Double, outcome: Int)] = []
        let seasons = Set(matches.map(\.season)).sorted()
        for season in seasons {
            let ofSeason = matches.filter { $0.season == season }
            // Saisonstart: Liga-Zugehörigkeit, neue Teams auf den Ligaanker, alle 20 % zur Mitte ihrer Liga
            var tierOf: [String: Int] = [:]
            for match in ofSeason { tierOf[key(match.home)] = match.tier; tierOf[key(match.away)] = match.tier }
            for (team, tier) in tierOf {
                let base = anchor[tier] ?? 1260
                if let old = rating[team] { rating[team] = (1 - regress) * old + regress * base }
                else { rating[team] = base - (tier == 1 ? 60 : 0) }
            }
            for match in ofSeason.filter({ $0.finished }).sorted(by: { $0.kickoff < $1.kickoff }) {
                guard let hg = match.homeGoals, let ag = match.awayGoals else { continue }
                let h = key(match.home), a = key(match.away)
                let dr = rating[h, default: 1400] + homeAdvantage - rating[a, default: 1400]
                if season < currentSeason { samples.append((dr, hg > ag ? 0 : hg == ag ? 1 : 2)) }
                let expected = 1 / (1 + pow(10, -dr / 400))
                let score = hg > ag ? 1.0 : hg == ag ? 0.5 : 0.0
                let delta = k * marginMultiplier(abs(hg - ag)) * (score - expected)
                rating[h, default: 1400] += delta
                rating[a, default: 1400] -= delta
            }
        }
        return HSVEloModel(ratings: rating, calibration: calibrate(samples), firstSeason: seasons.first)
    }

    static func marginMultiplier(_ goalDifference: Int) -> Double {
        goalDifference <= 1 ? 1 : goalDifference == 2 ? 1.5 : Double(11 + goalDifference) / 8
    }

    func rating(_ team: String, key: (String) -> String = { $0 }) -> Double? { ratings[key(team)] }

    func probabilities(home: String, away: String, key: (String) -> String = { $0 }) -> HSVEloProbabilities {
        let dr = (ratings[key(home)] ?? 1400) + Self.homeAdvantage - (ratings[key(away)] ?? 1400)
        return Self.probabilities(eloDifference: dr, calibration: calibration)
    }

    static func probabilities(eloDifference dr: Double, calibration: HSVEloCalibration) -> HSVEloProbabilities {
        let z = dr / calibration.scale, c = calibration.drawWidth
        let away = logistic(-c - z), home = 1 - logistic(c - z)
        return HSVEloProbabilities(home: home, draw: max(0, 1 - home - away), away: away)
    }

    private static func logistic(_ x: Double) -> Double { 1 / (1 + exp(-x)) }

    /// Gittersuche über Skala und Remis-Breite (maximale Log-Likelihood); zu wenige Spiele: bewährte Standardwerte.
    static func calibrate(_ samples: [(dr: Double, outcome: Int)]) -> HSVEloCalibration {
        guard samples.count >= 200 else { return HSVEloCalibration(scale: 170, drawWidth: 0.62, samples: samples.count) }
        var best = (scale: 170.0, width: 0.62, ll: -Double.infinity)
        var scale = 90.0
        while scale <= 320 {
            var width = 0.30
            while width <= 1.0001 {
                var ll = 0.0
                for sample in samples {
                    let z = sample.dr / scale
                    let away = logistic(-width - z), home = 1 - logistic(width - z)
                    let p = sample.outcome == 0 ? home : sample.outcome == 2 ? away : 1 - home - away
                    ll += log(max(1e-9, p))
                }
                if ll > best.ll { best = (scale, width, ll) }
                width += 0.01
            }
            scale += 5
        }
        return HSVEloCalibration(scale: best.scale, drawWidth: best.width, samples: samples.count)
    }
}
