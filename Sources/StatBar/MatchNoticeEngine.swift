import Foundation
import UserNotifications

@MainActor
final class MatchNoticeEngine {
    static let shared = MatchNoticeEngine()
    private let center = UNUserNotificationCenter.current()
    private let defaults = UserDefaults.standard
    private var snapshots: [String: MatchNoticeSnapshot] = [:]
    private var lastMatches: [Match] = []
    private var notchEventWarm = Set<String>()
    private var reminderGeneration = UUID()
    private var inFlight = Set<String>()
    private init() {
        if let data = defaults.data(forKey: "StatBar.Notice.Snapshots.v2"),
           let value = try? JSONDecoder().decode([String: MatchNoticeSnapshot].self, from: data) { snapshots = value }
    }
    func preferencesChanged() {
        reconcile(lastMatches, options: .load(), now: Date())
        NotificationCenter.default.post(name: Notification.Name("StatBar.MatchNotice.PrefsChanged.v2"), object: nil)
    }
    private func allowed(_ match: Match, options: MatchNoticeOptions) -> Bool {
        if HSVFanCenter.shared.manages(match) { return false }
        let p = UserPreferencesManager.shared
        guard p.enabledLeagues.contains(match.league) else { return false }
        if !options.onlyFollowed { return true }
        return MatchFocus.involvesFollowedTeam(match, followedTeams: p.followedTeams)
            || (options.includePins && MatchBoard.shared.isPinned(match))
    }
    func process(current: [Match]) {
        let now = Date(), options = MatchNoticeOptions.load()
        lastMatches = current
        reconcile(current, options: options, now: now)
        snapshots = snapshots.filter { now.timeIntervalSince($0.value.seen) < 7 * 86400 }
        for match in current {
            guard !MatchNoticeLogic.isStale(match) else { continue }
            let notchWasWarm = notchEventWarm.contains(match.matchID)
            notchEventWarm.insert(match.matchID)
            let old = snapshots[match.matchID]
            let changed = old.map { $0.home != match.homeScore || $0.away != match.awayScore || $0.hasScore != match.hasReportedScore || $0.final != match.isFinal } ?? false
            let revision = (old?.revision ?? 0) + (changed ? 1 : 0)
            let change = MatchNoticeLogic.classify(old: old, current: match, now: now)
            snapshots[match.matchID] = MatchNoticeSnapshot(home: match.homeScore, away: match.awayScore,
                hasScore: match.hasReportedScore, final: match.isFinal, seen: now, revision: revision)
            guard allowed(match, options: options) else { continue }
            let line = "\(match.homeTeam) \(match.homeScore):\(match.awayScore) \(match.awayTeam)"
            let id = "statbar.matchnotice.v2.\(match.matchID).\(revision)"
            switch change {
            case .none: break
            case .final:
                if options.finals { post(id: "statbar.matchnotice.v2.final.\(match.matchID).\(match.homeScore):\(match.awayScore)", title: "Endergebnis gemeldet", body: line + "\nDie Quelle meldet das Spiel als beendet.", match: match, sound: options.sound, notchEvent: notchWasWarm && old?.hasScore == true ? .ended : nil) }
            case .resumed:
                if (match.isFinal && options.finals) || (!match.isFinal && options.scores) {
                    post(id: id, title: "Stand nach Unterbrechung aktualisiert", body: line + (match.isFinal ? "\nAls beendet gemeldet." : "\nKein bestätigter Live-Status."), match: match, sound: options.sound)
                }
            case .correction:
                if options.corrections {
                    let before = old.map { "\($0.home):\($0.away)" } ?? "unbekannt"
                    post(id: id, title: match.isFinal ? "Endstand korrigiert" : "Spielstand korrigiert", body: line + "\nVorher gemeldet: \(before). Keine Aussage über den Grund der Korrektur.", match: match, sound: options.sound, notchEvent: notchWasWarm && old?.hasScore == true ? .correction : nil)
                }
            case .score:
                guard options.scores, let old else { continue }
                if notchWasWarm && old.hasScore { SBNotchEventFocus.shared.enqueue(id: id, match: match, kind: .score) }
                if let team = MatchNoticeLogic.singleGoal(old: old, current: match) {
                    Task { await self.postGoalIfVerified(match, team: team, revision: revision, id: id, line: line, sound: options.sound, notchEligible: notchWasWarm && old.hasScore) }
                } else { post(id: id, title: "Spielstand aktualisiert", body: line, match: match, sound: options.sound, notchEvent: notchWasWarm && old.hasScore ? .score : nil) }
            }
        }
        if let data = try? JSONEncoder().encode(snapshots) { defaults.set(data, forKey: "StatBar.Notice.Snapshots.v2") }
    }
    private func postGoalIfVerified(_ match: Match, team: String, revision: Int, id: String, line: String, sound: Bool, notchEligible: Bool) async {
        let detail = await APIService.shared.fetchMatchDetail(for: match)
        guard snapshots[match.matchID]?.revision == revision,
              let seen = snapshots[match.matchID]?.seen, Date().timeIntervalSince(seen) < 180,
              MatchNoticeOptions.load().scores, allowed(match, options: .load()) else { return }
        let score = "\(match.homeScore):\(match.awayScore)"
        let freshDetail = detail.map { !$0.info.contains { $0.value.lowercased().contains("abruf fehlgeschlagen") || $0.value.lowercased().contains("gespeicherte daten") } } ?? false
        let goal = freshDetail ? detail?.events.first(where: { event in
            guard case .goal = event.kind else { return false }
            return event.text == score || event.text.hasPrefix(score + " ")
        }) : nil
        if let goal {
            let extra = String(goal.text.dropFirst(score.count)).trimmingCharacters(in: CharacterSet.whitespacesAndNewlines.union(CharacterSet(charactersIn: "·")))
            let clock = goal.clock.isEmpty ? "" : " · Quelle: \(goal.clock)"
            post(id: id, title: "Tor für \(team) gemeldet", body: line + "\n" + extra + clock, match: match, sound: sound, notchEvent: notchEligible ? .goal : nil)
        } else { post(id: id, title: "Spielstand aktualisiert", body: line + "\nKein eindeutiger neuer Toreintrag verfügbar.", match: match, sound: sound, notchEvent: notchEligible ? .score : nil) }
    }
    private func reconcile(_ matches: [Match], options: MatchNoticeOptions, now: Date) {
        reminderGeneration = UUID(); let generation = reminderGeneration
        let plans = Array(matches.filter { allowed($0, options: options) }.flatMap { MatchNoticeLogic.reminders(for: $0, options: options, now: now) }.sorted { $0.fireAt < $1.fireAt }.prefix(40))
        let staleIDs = Set(matches.filter { MatchNoticeLogic.isStale($0) && allowed($0, options: options) }.map(\.matchID))
        var leads = Set<Int>()
        if options.reminder { leads.insert(options.leadMinutes); if options.extraFive { leads.insert(5) } }
        if options.plannedStart { leads.insert(0) }
        let retainedLeads = leads
        center.getPendingNotificationRequests { [weak self] requests in
            let held = Set(requests.filter { request in
                guard request.identifier.hasPrefix(MatchNoticeLogic.reminderPrefix),
                      let matchID = request.content.userInfo["noticeMatchID"] as? String, staleIDs.contains(matchID),
                      let lead = request.identifier.split(separator: ".").last.flatMap({ Int($0) }), retainedLeads.contains(lead),
                      let trigger = request.trigger as? UNCalendarNotificationTrigger,
                      let next = trigger.nextTriggerDate(), next > now else { return false }
                return true
            }.map(\.identifier))
            var existing: [String: String] = [:]
            for request in requests where request.identifier.hasPrefix(MatchNoticeLogic.reminderPrefix) {
                existing[request.identifier] = request.content.userInfo["noticeFingerprint"] as? String ?? ""
            }
            Task { @MainActor [weak self, existing, held] in
                guard let self, self.reminderGeneration == generation else { return }
                let wanted = Set(plans.map(\.id)).union(held)
                self.center.removePendingNotificationRequests(withIdentifiers: existing.keys.filter { !wanted.contains($0) })
                for plan in plans where existing[plan.id] != plan.fingerprint {
                    let content = self.content(title: plan.title, body: plan.body, matchID: plan.matchID, league: plan.league, sound: options.sound)
                    content.userInfo["noticeFingerprint"] = plan.fingerprint
                    content.userInfo["noticeKind"] = plan.id.hasSuffix(".0") ? "planned" : "reminder"
                    content.userInfo["noticeKickoff"] = plan.kickoff.timeIntervalSince1970
                    content.userInfo["noticeFireAt"] = plan.fireAt.timeIntervalSince1970
                    var calendar = Calendar(identifier: .gregorian); calendar.timeZone = TimeZone(secondsFromGMT: 0)!
                    var components = calendar.dateComponents([.year, .month, .day, .hour, .minute, .second], from: plan.fireAt)
                    components.calendar = calendar; components.timeZone = calendar.timeZone
                    let trigger = UNCalendarNotificationTrigger(dateMatching: components, repeats: false)
                    self.center.add(UNNotificationRequest(identifier: plan.id, content: content, trigger: trigger)) { error in
                        if let error { Log.notifications.error("Anstoß-Erinnerung: \(error.localizedDescription, privacy: .public)") }
                    }
                }
            }
        }
    }
    private func content(title: String, body: String, matchID: String?, league: String?, sound: Bool) -> UNMutableNotificationContent {
        let c = UNMutableNotificationContent(); c.title = title; c.body = body
        c.categoryIdentifier = "STATBAR_MATCH"; c.interruptionLevel = .active
        if sound { c.sound = .default }
        if let matchID, let league { c.userInfo = ["noticeMatchID": matchID, "noticeLeague": league] }
        return c
    }
    private func post(id: String, title: String, body: String, match: Match, sound: Bool, notchEvent: SBNotchEventKind? = nil) {
        guard !HSVFanCenter.shared.spoiler else { return }
        var ledger = defaults.dictionary(forKey: "StatBar.Notice.Registered.v2") as? [String: Date] ?? [:]
        ledger = ledger.filter { Date().timeIntervalSince($0.value) < 7 * 86400 }
        guard ledger[id] == nil, !inFlight.contains(id) else { return }; inFlight.insert(id)
        if let notchEvent { SBNotchEventFocus.shared.enqueue(id: id, match: match, kind: notchEvent) }
        let c = content(title: title, body: body, matchID: match.matchID, league: match.league, sound: sound)
        center.add(UNNotificationRequest(identifier: id, content: c, trigger: nil)) { [weak self] error in
            let failure = error?.localizedDescription
            Task { @MainActor [weak self] in
                guard let self else { return }; self.inFlight.remove(id)
                if let failure { Log.notifications.error("Spielmitteilung: \(failure, privacy: .public)") }
                else {
                    var values = self.defaults.dictionary(forKey: "StatBar.Notice.Registered.v2") as? [String: Date] ?? [:]
                    values = values.filter { Date().timeIntervalSince($0.value) < 7 * 86400 }; values[id] = Date()
                    self.defaults.set(values, forKey: "StatBar.Notice.Registered.v2")
                }
            }
        }
    }
    func testNotification() {
        let c = content(title: "StatBar · Testmitteilung", body: "Dies ist ein Funktionstest, kein echtes Spielereignis.", matchID: nil, league: nil, sound: MatchNoticeOptions.load().sound)
        center.add(UNNotificationRequest(identifier: "statbar.notice.test.\(UUID().uuidString)", content: c, trigger: nil)) { error in
            if let error { Log.notifications.error("Testmitteilung: \(error.localizedDescription, privacy: .public)") }
        }
    }
}
