import Foundation
import UserNotifications

/// macOS notifications for live match events.
///
/// The score feed is snapshot-only — there are no event objects — so this
/// service diffs each refresh against the previous snapshot to derive events:
/// a match going live, a score change, a finish, and an F1 lead change. Events
/// are filtered by the user's enabled sports and followed teams, then posted
/// through `UNUserNotificationCenter`.
@MainActor
final class NotificationService: NSObject {
    static let shared = NotificationService()

    private let center = UNUserNotificationCenter.current()
    private let defaults = UserDefaults.standard
    private let permissionRequestedKey = "StatBarNotifPermissionRequested"
    private let dedup = NotificationDeduplicator()

    /// Action + category identifiers for the "Open StatBar" button.
    private let openActionID = "STATBAR_OPEN"
    private let categoryID = "STATBAR_MATCH"

    /// Called when the user taps a notification (or its Open button) — wired by
    /// AppDelegate to focus the menu bar popup.
    var onOpenStatBar: (() -> Void)?

    private override init() {
        super.init()
    }

    // MARK: - Setup

    /// Registers the delegate + notification category. Call once at launch.
    func configure(onOpenStatBar: @escaping () -> Void) {
        self.onOpenStatBar = onOpenStatBar
        center.delegate = self

        let openAction = UNNotificationAction(
            identifier: openActionID,
            title: "Open StatBar",
            options: [.foreground]
        )
        let category = UNNotificationCategory(
            identifier: categoryID,
            actions: [openAction],
            intentIdentifiers: [],
            options: []
        )
        let hsvCategory = UNNotificationCategory(identifier: "STATBAR_HSV_ANALYSIS", actions: [], intentIdentifiers: [], options: [])
        let fanCategory = UNNotificationCategory(identifier: "STATBAR_HSV_FAN", actions: [], intentIdentifiers: [], options: [])
        center.setNotificationCategories([category, hsvCategory, fanCategory])
    }

    /// macOS remembers the decision; the Settings button can retry an API error.
    /// A denied decision must still be changed in System Settings.
    func requestPermissionIfNeeded() {
        defaults.set(true, forKey: permissionRequestedKey)

        center.requestAuthorization(options: [.alert, .sound]) { granted, error in
            if let error {
                Log.notifications.error("Authorization request failed: \(error.localizedDescription, privacy: .public)")
            }
            Log.notifications.info("Notification authorization granted: \(granted, privacy: .public)")
            Task { @MainActor in DiagnosticsStore.shared.refreshNotificationAuth() }
        }
    }

    // MARK: - Diff → events

    /// Diffs two snapshots and posts a notification for each derived event the
    /// user opted into. `previous` empty (first refresh) establishes a baseline
    /// and emits no score/final alerts; scheduled kickoff reminders are separate.
    func process(previous: [Match], current: [Match]) {
        MatchNoticeEngine.shared.process(current: current)
    }

    /// Best-effort fuzzy match: the feed uses abbreviations ("ARS") while
    /// followed teams are full names ("Arsenal"). Match if either
    /// string contains the other, or any whole word overlaps.
    private func matchInvolvesFollowedTeam(_ match: Match, teams: [Team]) -> Bool {
        MatchFocus.involvesFollowedTeam(match, followedTeams: teams)
    }

    // MARK: - Notification builders

    private func postKickoffReminder(_ match: Match) {
        guard let kickoff = match.kickoff else { return }
        let id = NotificationDeduplicator.eventID(matchID: match.matchID, type: "kickoff_reminder",
            state: String(Int(kickoff.timeIntervalSince1970)))
        guard dedup.shouldSend(id) else { return }
        post(title: "Anstoß-Erinnerung",
             body: "\(match.homeTeam) – \(match.awayTeam)\nGeplant: \(kickoff.formatted(date: .abbreviated, time: .shortened)). Tatsächlicher Beginn nicht bestätigt.",
             timeSensitive: false)
    }

    private func postScore(_ match: Match) {
        // State = scoreline, so each distinct score fires once but a repeat of
        // the same scoreline across cycles is suppressed.
        let id = NotificationDeduplicator.eventID(
            matchID: match.matchID, type: "score",
            state: "\(match.homeScore)-\(match.awayScore)")
        guard dedup.shouldSend(id) else { return }
        let clock = match.gameClock.isEmpty ? "" : " (\(match.gameClock))"
        post(
            title: "Spielstand aktualisiert",
            body: "\(match.homeTeam) \(match.homeScore)-\(match.awayScore) \(match.awayTeam)\(clock)",
            timeSensitive: false
        )
    }

    private func postFinalScore(_ match: Match) {
        let id = NotificationDeduplicator.eventID(
            matchID: match.matchID, type: "final_score",
            state: "\(match.homeScore)-\(match.awayScore)")
        guard dedup.shouldSend(id) else { return }
        post(
            title: "\(match.sport.emoji) Final",
            body: "\(match.homeTeam) \(match.homeScore), \(match.awayTeam) \(match.awayScore)",
            timeSensitive: true
        )
    }

    private func postOvertime(_ match: Match) {
        let id = NotificationDeduplicator.eventID(matchID: match.matchID, type: "overtime")
        guard dedup.shouldSend(id) else { return }
        post(
            title: "\(match.sport.emoji) Overtime!",
            body: "\(match.homeTeam) \(match.homeScore)-\(match.awayScore) \(match.awayTeam) is heading to OT",
            timeSensitive: true
        )
    }

    private func postScoreLeadChange(_ match: Match) {
        let leader = match.homeScore > match.awayScore ? match.homeTeam : match.awayTeam
        // State = scoreline so each distinct lead flip fires once.
        let id = NotificationDeduplicator.eventID(
            matchID: match.matchID, type: "lead_change",
            state: "\(match.homeScore)-\(match.awayScore)")
        guard dedup.shouldSend(id) else { return }
        post(
            title: "\(match.sport.emoji) Lead Change",
            body: "\(leader) now lead \(match.homeTeam) \(match.homeScore)-\(match.awayScore) \(match.awayTeam)",
            timeSensitive: false
        )
    }

    // MARK: - Posting

    private func post(title: String, body: String, timeSensitive: Bool) {
        guard !HSVFanCenter.shared.spoiler else { return }
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = .default
        content.categoryIdentifier = categoryID
        // .timeSensitive only for final scores so in-game updates respect Focus
        // modes.
        content.interruptionLevel = timeSensitive ? .timeSensitive : .active

        let request = UNNotificationRequest(
            identifier: UUID().uuidString,
            content: content,
            trigger: nil
        )
        center.add(request) { error in
            if let error {
                Log.notifications.error("Delivery failed: \(error.localizedDescription, privacy: .public)")
            } else {
                Log.notifications.info("Notification delivered")
            }
        }
    }
}

// MARK: - Delegate

extension NotificationService: UNUserNotificationCenterDelegate {
    /// Show notifications even when StatBar is the active app.
    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification,
        withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        let info = notification.request.content.userInfo
        if UserDefaults.standard.bool(forKey: "StatBar.HSVFan.Spoiler.v1"),
           !["reminder", "planned"].contains(info["noticeKind"] as? String ?? "") {
            completionHandler([]); return
        }
        if info["noticeKind"] as? String == "reminder" {
            let now = Date().timeIntervalSince1970
            let kickoff = info["noticeKickoff"] as? Double ?? .greatestFiniteMagnitude
            let fireAt = info["noticeFireAt"] as? Double ?? now
            if now >= kickoff || now - fireAt > 120 { completionHandler([]); return }
        }
        completionHandler([.banner, .sound])
    }

    /// Tap on the notification or its Open button focuses the popup.
    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse,
        withCompletionHandler completionHandler: @escaping () -> Void
    ) {
        if response.actionIdentifier == UNNotificationDismissActionIdentifier { completionHandler(); return }
        let category = response.notification.request.content.categoryIdentifier
        let info = response.notification.request.content.userInfo
        let matchID = info["noticeMatchID"] as? String ?? info["matchID"] as? String ?? info["eventID"] as? String
        let league = info["noticeLeague"] as? String ?? info["leagueID"] as? String ?? info["league"] as? String
        Task { @MainActor in
            if category == "STATBAR_HSV_FAN" { HSVFanWindow.shared.show() }
            else if category == "STATBAR_HSV_ANALYSIS" { HSVAnalysisWindow.shared.show() }
            else if let matchID, let league { MatchBoard.shared.openEvent(id: matchID, leagueID: league) }
            else { self.onOpenStatBar?() }
        }
        completionHandler()
    }
}
