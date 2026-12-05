import SwiftUI

/// A team's page: recent results, upcoming fixtures, and the league table with
/// the team highlighted. Built from ESPN's team-schedule endpoint plus league
/// standings (`APIService.fetchTeamPage`). Reached by tapping a team in the
/// match-detail header; sits above the detail scene in the popup's back stack.
struct TeamPage: Equatable, Sendable {
    /// Display name the page is for, as the open match spelled it.
    let team: String
    /// Played games, newest-first.
    let results: [TeamGame]
    /// Upcoming fixtures, soonest-first.
    let fixtures: [TeamGame]
    /// League table, the team's row flagged `isMatchTeam`.
    let standings: [StandingsRow]

    var isEmpty: Bool { results.isEmpty && fixtures.isEmpty && standings.isEmpty }
}

/// What the controller needs to open and render a team page: the team's identity
/// (for the schedule fetch and the header) before the page data lands.
struct TeamPageContext: Equatable {
    let teamID: String
    let teamName: String
    let leagueID: String
    let sport: Sport
    let logoURL: String?
}

/// One game on a team's schedule — a played result or an upcoming fixture.
struct TeamGame: Identifiable, Equatable, Sendable {
    let id: String
    /// Short date, e.g. "14 May 26". Empty when the feed omits it.
    let date: String
    /// Opponent abbreviation (or name), e.g. "CHE".
    let opponent: String
    /// "vs" (home) or "@" (away).
    let homeAway: String
    /// Score line in this team's order, e.g. "2–1". Empty for upcoming games.
    let line: String
    let outcome: FormResult.Outcome
    let played: Bool
    let kickoff: Date?
}

struct TeamPageScene: View {
    @ObservedObject var controller: PopupController
    @ObservedObject private var liveTables = LiveLeagueTables.shared
    let context: TeamPageContext

    private var page: TeamPage? { controller.teamPageData }
    private var standings: [StandingsRow] {
        liveTables.rows(leagueID: context.leagueID, fallback: page?.standings ?? [], highlighted: [context.teamName])
    }
    private let contentHeight: CGFloat = 320
    @State private var showSchedule = false

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.md) {
            VStack(alignment: .leading, spacing: Theme.Spacing.md) {
                backBar
                header
                Divider()
            }
            .fixedSize(horizontal: false, vertical: true)
            .background(PopupHeightReporter(extra: 2 * Theme.Spacing.lg + Theme.Spacing.md + PopupVerticalSizing.gripHeight))
            content
                .frame(maxHeight: .infinity, alignment: .top)
        }
        .frame(maxHeight: .infinity, alignment: .top)
        .padding(Theme.Spacing.lg)
        .transformPreference(PopupMeasuredHeightKey.self) { [loading = controller.teamPageLoading && page == nil] height in
            if loading { height = 0 }
        }
        .task(id: context.leagueID) { await liveTables.refresh(leagueID: context.leagueID) }
    }

    // MARK: - Back bar

    private var backBar: some View {
        Button { controller.closeTeamPage() } label: {
            HStack(spacing: 3) {
                Image(systemName: "chevron.left").font(.caption.weight(.bold))
                Text("Zurück").font(.subheadline.weight(.semibold))
            }
            .foregroundStyle(Color.accentColor)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help("Zurück zum Spiel")
    }

    // MARK: - Header

    private var header: some View {
        HStack(spacing: Theme.Spacing.sm) {
            LogoView(teamID: context.teamName, sport: context.sport, league: context.leagueID,
                     label: context.teamName, size: 26, overrideURL: context.logoURL)
            VStack(alignment: .leading, spacing: 1) {
                Text(context.teamName)
                    .font(.system(size: 18, weight: .bold, design: .rounded))
                    .lineLimit(1)
                if let line = recordLine {
                    Text(line).font(.caption2).foregroundStyle(.secondary).monospacedDigit()
                }
            }
            Spacer(minLength: 4)
        }
        .statCard(padding: 12, selected: true)
    }

    /// Compact season line pulled from the team's own standings row, when present:
    /// "#4 · P30 · 18-7-5 · 61 pts".
    private var recordLine: String? {
        guard let row = standings.first(where: \.isMatchTeam) else { return nil }
        var parts: [String] = []
        if !row.rank.isEmpty { parts.append("#\(row.rank)") }
        if !row.played.isEmpty { parts.append("\(row.played) Sp.") }
        if !row.record.isEmpty { parts.append(row.record) }
        if !row.points.isEmpty { parts.append("\(row.points) Pkt.") }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }

    // MARK: - Content

    @ViewBuilder
    private var content: some View {
        if controller.teamPageLoading && page == nil {
            centered { ProgressView("Vereinsdaten werden geladen …") }
        } else {
            VStack(alignment: .leading, spacing: 8) {
                DisclosureGroup("Spielplan und letzte Ergebnisse", isExpanded: $showSchedule) {
                    RememberedScroll(key: controller.popupSceneKey + "|schedule", reportHeight: false) {
                        VStack(alignment: .leading, spacing: 8) {
                            if let page {
                                Text("Nächste Termine").font(.caption.weight(.semibold))
                                ForEach(page.fixtures.prefix(6)) { fixtureRow($0) }
                                Text("Letzte Ergebnisse").font(.caption.weight(.semibold))
                                ForEach(page.results.prefix(6)) { resultRow($0) }
                            }
                        }.frame(maxWidth: .infinity, alignment: .leading).fixedSize(horizontal: false, vertical: true)
                    }.frame(height: 150)
                }.font(.system(size: 12)).fixedSize(horizontal: false, vertical: true)
                    .background(PopupHeightReporter(extra: 8))
                MatchdayTablePane(leagueID: context.leagueID, fallback: page?.standings ?? [],
                    highlighted: [context.teamName], scrollKey: controller.popupSceneKey + "|table",
                    openWindow: { controller.dismiss(); TablesWindow.shared.show(leagueID: context.leagueID) })
            }
        }
    }

    private func sectionHeader(_ text: String) -> some View {
        Text(text).font(.caption2.weight(.bold)).foregroundStyle(.tertiary).padding(.top, 2)
    }

    // MARK: - Rows

    private func fixtureRow(_ g: TeamGame) -> some View {
        HStack(spacing: Theme.Spacing.sm) {
            Text(g.homeAway).font(.caption2).foregroundStyle(.tertiary).frame(width: 18, alignment: .leading)
            Text(g.opponent).font(.caption.weight(.semibold)).lineLimit(1)
            Spacer(minLength: 4)
            Text(g.date).font(.caption2).foregroundStyle(.secondary).monospacedDigit()
        }
        .padding(.vertical, 1)
    }

    private func resultRow(_ g: TeamGame) -> some View {
        HStack(spacing: Theme.Spacing.sm) {
            Text(outcomeLetter(g.outcome))
                .font(.system(size: 10, weight: .heavy)).foregroundStyle(.white)
                .frame(width: 16, height: 16)
                .background(outcomeColor(g.outcome), in: RoundedRectangle(cornerRadius: 4, style: .continuous))
            Text(g.homeAway).font(.caption2).foregroundStyle(.tertiary).frame(width: 18, alignment: .leading)
            Text(g.opponent).font(.caption.weight(.semibold)).lineLimit(1)
            Spacer(minLength: 4)
            Text(g.line).font(.caption.weight(.bold)).monospacedDigit()
            Text(g.date).font(.caption2).foregroundStyle(.tertiary).monospacedDigit()
                .frame(width: 58, alignment: .trailing)
        }
        .padding(.vertical, 1)
    }

    private var standingsHeaderRow: some View {
        HStack(spacing: 0) {
            Text("#").frame(width: 20, alignment: .leading)
            Text("Team").frame(maxWidth: .infinity, alignment: .leading)
            Text("Live").frame(width: 52, alignment: .center)
            Text("Sp.").frame(width: 26, alignment: .trailing)
            Text("TD").frame(width: 34, alignment: .trailing)
            Text("Pkt.").frame(width: 30, alignment: .trailing)
        }
        .font(.system(size: 9, weight: .bold)).foregroundStyle(.tertiary)
    }

    private func standingsRow(_ row: StandingsRow) -> some View {
        HStack(spacing: 0) {
            Text(row.rank).frame(width: 20, alignment: .leading).foregroundStyle(.secondary)
            ProvisionalTableTeam(name: row.team, active: row.isProvisionalLive, liveScore: row.liveScore)
                .fontWeight(row.isMatchTeam ? .bold : .regular)
            ProvisionalLiveScoreBadge(score: row.liveScore, active: row.isProvisionalLive, teamName: row.team)
            Text(row.played).frame(width: 26, alignment: .trailing)
            Text(row.goalDiff).frame(width: 34, alignment: .trailing)
            Text(row.points).fontWeight(.semibold).frame(width: 30, alignment: .trailing)
        }
        .font(.system(size: 11)).monospacedDigit()
        .padding(.vertical, 2).padding(.horizontal, 4)
        .background(
            row.isMatchTeam ? Color.accentColor.opacity(0.12) : .clear,
            in: RoundedRectangle(cornerRadius: 4, style: .continuous)
        )
    }

    private func outcomeLetter(_ o: FormResult.Outcome) -> String {
        switch o { case .win: return "S"; case .draw: return "U"; case .loss: return "N"; case .unknown: return "–" }
    }

    private func outcomeColor(_ o: FormResult.Outcome) -> Color {
        switch o {
        case .win: return .green
        case .draw: return .gray
        case .loss: return .red
        case .unknown: return .secondary
        }
    }

    private func centered<C: View>(@ViewBuilder _ content: () -> C) -> some View {
        VStack(spacing: Theme.Spacing.sm) { content() }
            .frame(maxWidth: .infinity)
            .frame(height: 120)
            .background(PopupHeightReporter())
    }
}
