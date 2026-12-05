import Foundation

@MainActor
enum SBUnifiedNotchActions {
    static func show(_ match: Match) {
        guard UserPreferencesManager.shared.enabledLeagues.contains(match.league), !HSVFanCenter.shared.spoiler else { return }
        if MatchBoard.shared.isPinned(match) { SBNotchPinQuickActions.choose(match) }
        else {
            NotchHSVFocus.shared.selectManual(match)
            if !MatchBoard.shared.config.notchEnabled { MatchBoard.shared.config.notchEnabled = true }
            NotchScoreController.shared.revealForSelection()
        }
    }
}
