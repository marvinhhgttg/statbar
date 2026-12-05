import Foundation
import SwiftUI

@MainActor
struct SBPlannedClockBadge: View {
    let match: Match
    @ObservedObject private var center = HSVFanCenter.shared
    @ObservedObject private var board = MatchBoard.shared
    private var stale: Bool { MatchNoticeLogic.isStale(match) || !UserPreferencesManager.shared.enabledLeagues.contains(match.league) }
    private func label(_ now: Date) -> some View {
        Label(SBPlannedClockLogic.state(kickoff: match.kickoff, finished: match.isFinal, stale: stale, now: now).text, systemImage: "clock")
            .sbFont(14).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            .help(SBPlannedClockLogic.help)
    }
    var body: some View {
        if !center.spoiler && !match.isFinal {
            let now = Date()
            if let kickoff = match.kickoff, !stale,
               now.timeIntervalSince(kickoff) >= -6 * 3600,
               now.timeIntervalSince(kickoff) <= 4 * 3600 {
                TimelineView(.periodic(from: kickoff.addingTimeInterval(-6 * 3600), by: 60)) { _ in label(Date()) }
            } else { label(now) }
        }
    }
}
