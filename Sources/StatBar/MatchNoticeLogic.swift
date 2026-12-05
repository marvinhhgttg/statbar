import Foundation

struct MatchNoticeOptions: Sendable {
    var reminder = true
    var leadMinutes = 15
    var extraFive = false
    var plannedStart = false
    var scores = true
    var finals = true
    var corrections = true
    var sound = true
    var onlyFollowed = true
    var includePins = true
    var activePolling = true
    static func load(_ d: UserDefaults = .standard) -> Self {
        func flag(_ key: String, _ fallback: Bool) -> Bool { d.object(forKey: key) as? Bool ?? fallback }
        var v = Self()
        v.reminder = flag("StatBarNotifyMatchStarting", true)
        v.scores = flag("StatBarNotifyGoals", true)
        v.finals = flag("StatBarNotifyFinalScore", true)
        let lead = d.object(forKey: "StatBar.Notice.Lead.v2") as? Int ?? 15
        v.leadMinutes = [5, 10, 15, 30].contains(lead) ? lead : 15
        v.extraFive = flag("StatBar.Notice.ExtraFive.v2", false)
        v.plannedStart = flag("StatBar.Notice.PlannedStart.v2", false)
        v.corrections = flag("StatBar.Notice.Corrections.v2", true)
        v.sound = flag("StatBar.Notice.Sound.v2", true)
        v.onlyFollowed = flag("StatBar.Notice.OnlyFollowed.v2", true)
        v.includePins = flag("StatBar.Notice.IncludePins.v2", true)
        v.activePolling = flag("StatBar.Notice.ActivePolling.v2", true)
        return v
    }
}
struct MatchNoticeSnapshot: Codable, Sendable {
    let home: Int
    let away: Int
    let hasScore: Bool
    let final: Bool
    let seen: Date
    let revision: Int
}
struct MatchReminderPlan: Sendable {
    let id: String
    let title: String
    let body: String
    let fireAt: Date
    let kickoff: Date
    let matchID: String
    let league: String
    let fingerprint: String
}
enum MatchNoticeChange: Equatable { case none, score, correction, final, resumed }
enum MatchNoticeLogic {
    static let reminderPrefix = "statbar.matchnotice.v2.reminder."
    static func isStale(_ match: Match) -> Bool {
        let value = match.detail.lowercased()
        return value.contains("abruf fehlgeschlagen") || value.contains("gespeicherte daten")
    }
    static func classify(old: MatchNoticeSnapshot?, current: Match, now: Date) -> MatchNoticeChange {
        guard let old, now >= old.seen, !isStale(current), current.hasReportedScore else { return .none }
        let changed = !old.hasScore || old.home != current.homeScore || old.away != current.awayScore || old.final != current.isFinal
        guard changed else { return .none }
        guard let kickoff = current.kickoff, kickoff <= now, now.timeIntervalSince(kickoff) <= 6 * 3600 else { return .none }
        if now.timeIntervalSince(old.seen) > 180 { return .resumed }
        if current.isFinal && !old.final { return .final }
        if current.isFinal && old.final && old.hasScore && (old.home != current.homeScore || old.away != current.awayScore) { return .correction }
        if old.hasScore && (current.homeScore < old.home || current.awayScore < old.away) { return .correction }
        if old.hasScore && (old.home != current.homeScore || old.away != current.awayScore) { return .score }
        if !old.hasScore && current.homeScore + current.awayScore > 0 { return .score }
        return .none
    }
    static func singleGoal(old: MatchNoticeSnapshot, current: Match) -> String? {
        guard old.hasScore, !old.final, !current.isFinal else { return nil }
        let h = current.homeScore - old.home, a = current.awayScore - old.away
        if h == 1 && a == 0 { return current.homeTeam }
        if h == 0 && a == 1 { return current.awayTeam }
        return nil
    }
    static func reminders(for match: Match, options: MatchNoticeOptions, now: Date) -> [MatchReminderPlan] {
        guard !match.isFinal, !isStale(match), let kickoff = match.kickoff,
              kickoff > now, kickoff.timeIntervalSince(now) <= 7 * 86400 else { return [] }
        var leads = Set<Int>()
        if options.reminder { leads.insert(options.leadMinutes); if options.extraFive { leads.insert(5) } }
        if options.plannedStart { leads.insert(0) }
        return leads.sorted(by: >).compactMap { lead in
            let fire = kickoff.addingTimeInterval(-Double(lead) * 60)
            guard fire.timeIntervalSince(now) > 5 else { return nil }
            let title = lead == 0 ? "Geplanter Spielbeginn" : "Anstoß-Erinnerung · \(lead) Minuten vorher"
            let body = "\(match.homeTeam) – \(match.awayTeam)\nGeplant: \(kickoff.formatted(date: .abbreviated, time: .shortened)). Termin laut zuletzt geladenem Spielplan; kein bestätigter Anstoß."
            let id = reminderPrefix + match.matchID + ".\(lead)"
            return MatchReminderPlan(id: id, title: title, body: body, fireAt: fire, kickoff: kickoff,
                matchID: match.matchID, league: match.league,
                fingerprint: "\(Int(kickoff.timeIntervalSince1970))|\(lead)|\(options.sound)|\(match.homeTeam)|\(match.awayTeam)")
        }
    }
    static func pollInterval(matches: [Match], idle: TimeInterval, active: TimeInterval, enabled: Bool, now: Date) -> TimeInterval {
        let quiet = max(60, idle)
        guard enabled else { return quiet }
        let open = matches.filter { !$0.isFinal }
        if open.contains(where: { match in
            guard let kickoff = match.kickoff else { return false }
            return now >= kickoff.addingTimeInterval(-15 * 60) && now <= kickoff.addingTimeInterval(3 * 3600)
        }) { return max(60, active) }
        let until = open.compactMap(\.kickoff).map { $0.addingTimeInterval(-15 * 60).timeIntervalSince(now) }.filter { $0 > 0 }.min()
        return min(quiet, max(60, until ?? quiet))
    }
}
