import Foundation

// StatBar Frauen-Bundesliga v1
// Names are deliberately distinct: the legacy follow identity is sport + name.
enum FrauenBundesliga {
    static let leagueID = "ger.1.w"
    static let shortcut = "ffb1"
    static let teamCount = 14
    static let hsvName = "Hamburger SV (Frauen)"
    static var hsvTeam: Team { Team(sport: .soccer, name: hsvName, abbreviation: "HSV-F") }
    static func label(_ raw: String) -> String {
        var stem = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        for ending in [" (Frauen)", " Frauen", " (F)"] {
            if stem.lowercased().hasSuffix(ending.lowercased()) {
                stem = String(stem.dropLast(ending.count)).trimmingCharacters(in: .whitespacesAndNewlines)
                break
            }
        }
        if ["hsv", "hamburger sv", "hamburg sv"].contains(OpenLigaIdentity.canonical(stem)) { stem = "Hamburger SV" }
        return stem + " (Frauen)"
    }
    static func normalize(_ team: OLTeam, leagueID: String) -> OLTeam {
        guard leagueID == Self.leagueID else { return team }
        let short = team.shortName.map { $0.hasSuffix("-F") ? $0 : $0 + "-F" }
        return OLTeam(teamId: team.teamId, teamName: label(team.teamName), shortName: short, teamIconUrl: team.teamIconUrl)
    }
    static func normalize(_ game: OLGame, leagueID: String) -> OLGame {
        guard leagueID == Self.leagueID else { return game }
        return OLGame(matchID: game.matchID, matchDateTimeUTC: game.matchDateTimeUTC,
            matchIsFinished: game.matchIsFinished, lastUpdateDateTime: game.lastUpdateDateTime, group: game.group,
            team1: normalize(game.team1, leagueID: leagueID), team2: normalize(game.team2, leagueID: leagueID),
            matchResults: game.matchResults, goals: game.goals, location: game.location, numberOfViewers: game.numberOfViewers)
    }
    static func normalize(_ row: OLTableRow, leagueID: String) -> OLTableRow {
        guard leagueID == Self.leagueID else { return row }
        return OLTableRow(teamInfoId: row.teamInfoId, teamName: label(row.teamName), matches: row.matches,
            won: row.won, draw: row.draw, lost: row.lost, goalDiff: row.goalDiff, points: row.points,
            goals: row.goals, opponentGoals: row.opponentGoals)
    }
}
@MainActor
enum FrauenBundesligaMigration {
    static func applyOnce() {
        let defaults = UserDefaults.standard, key = "StatBar.FrauenBundesliga.Added.v1"
        guard !defaults.bool(forKey: key) else { return }
        let prefs = UserPreferencesManager.shared
        var enabled = prefs.enabledLeagues; enabled.insert(FrauenBundesliga.leagueID); prefs.enabledLeagues = enabled
        // Never remove another followed club if the user's ten slots are full.
        _ = prefs.addTeam(FrauenBundesliga.hsvTeam)
        defaults.set(true, forKey: key)
    }
}
