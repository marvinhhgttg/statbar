import SwiftUI

@MainActor
final class LiveLeagueTables: ObservableObject {
    static let shared = LiveLeagueTables()
    @Published private var tables: [String: [StandingsRow]] = [:]
    private var refreshing: Set<String> = []
    private var requestedAt: [String: Date] = [:]
    func accept(_ rows: [StandingsRow], leagueID: String) {
        TableExperience.shared.ingest(rows, league: leagueID)
        if tables[leagueID] != rows { tables[leagueID] = rows }
    }
    func rows(leagueID: String, fallback: [StandingsRow], highlighted: [String] = []) -> [StandingsRow] {
        OpenLigaFeatures.highlight(tables[leagueID] ?? fallback, teams: highlighted)
    }
    func markUnavailable(leagueID: String) {
        guard let old = tables[leagueID] else { return }
        accept(old.map { row in
            var copy = row; copy.isProvisionalLive = false; copy.isLiveProjection = false; copy.liveScore = nil; copy.isTableFresh = false
            copy.tableNote = "Tabellenabruf fehlgeschlagen · gespeicherter Stand, keine Live-Fortschreibung."
            return copy
        }, leagueID: leagueID)
    }
    func refresh(leagueID: String) async {
        guard !SBPokalLogic.isCup(leagueID) else { return }
        guard let league = LeagueCatalog.byID(leagueID), !refreshing.contains(leagueID),
              requestedAt[leagueID].map({ Date().timeIntervalSince($0) >= 30 }) ?? true else { return }
        refreshing.insert(leagueID); requestedAt[leagueID] = Date()
        defer { refreshing.remove(leagueID) }
        _ = await OpenLigaDBProvider.shared.fetchStandings(for: league)
        let season = await OpenLigaDBProvider.shared.seasonMatches(leagueID: leagueID)
        TableExperience.shared.setExtras(season, league: leagueID)
    }
}

struct ProvisionalTableTeam: View {
    @ObservedObject private var network = NetworkMonitor.shared
    let name: String
    var active = false
    var liveScore: ProvisionalLiveScore? = nil
    var body: some View {
        HStack(spacing: 5) {
            if active && network.isOnline, let liveScore {
                Circle().fill(liveScore.outcome.dotColor).frame(width: 6, height: 6)
                    .help("\(liveScore.outcome.description) für \(name) nach gemeldetem Stand · Laufend-Status nicht bestätigt")
                    .accessibilityLabel("\(liveScore.outcome.description) nach gemeldetem Stand. Voraussichtlich laufend, Status unbestätigt.")
            }
            Text(name).lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
struct TableStatusExplanation: View {
    @ObservedObject private var network = NetworkMonitor.shared
    let rows: [StandingsRow]
    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            if !network.isOnline { Text("Offline · gespeicherter Stand, Live-Markierung ausgesetzt.") }
            else if let note = rows.first?.tableNote { Text(note) }
            if network.isOnline && rows.contains(where: \.isProvisionalLive) {
                Text("Live-Farben: Führung grün · Unentschieden grau · Rückstand rot. Gemeldeter Stand, Heim:Gast; Laufend-Status unbestätigt (Zeitfenster bis 150 Minuten ab geplantem Anstoß).")
            }
        }
        .sbFont(14).foregroundStyle(.secondary)
        .fixedSize(horizontal: false, vertical: true)
    }
}
struct ProvisionalTableStatus: View {
    let rows: [StandingsRow]
    @State private var expanded = false
    var body: some View { CompactTableStatus(rows: rows, leagueID: "", expanded: $expanded) }
}


struct PopupMeasuredHeightKey: PreferenceKey {
    static var defaultValue: CGFloat { 0 }
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) { value += nextValue() }
}
struct PopupChromeHeightKey: PreferenceKey {
    static var defaultValue: CGFloat { 0 }
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) { value += nextValue() }
}
struct PopupHeightReporter: View {
    var extra: CGFloat = 0
    var chrome = true
    var body: some View {
        GeometryReader { geometry in
            Color.clear.preference(key: PopupMeasuredHeightKey.self, value: geometry.size.height + extra)
                .preference(key: PopupChromeHeightKey.self, value: chrome ? geometry.size.height + extra : 0)
        }
    }
}

// StatBar live-score colors v1

extension ProvisionalLiveScore.Outcome {
    var dotColor: Color {
        switch self {
        case .leading: return .green
        case .draw: return .gray
        case .trailing: return .red
        }
    }
    var badgeColor: Color {
        switch self {
        case .leading: return Color(red: 0.13, green: 0.46, blue: 0.28)
        case .draw: return Color(red: 0.38, green: 0.40, blue: 0.42)
        case .trailing: return Color(red: 0.73, green: 0.22, blue: 0.20)
        }
    }
}

/// A fixed-width column keeps every played-game count aligned, including inactive rows.
struct ProvisionalLiveScoreBadge: View {
    @ObservedObject private var network = NetworkMonitor.shared
    let score: ProvisionalLiveScore?
    var active = false
    let teamName: String
    var body: some View {
        Group {
            if active && network.isOnline, let score {
                Text(score.text)
                    .sbFont(14, weight: .semibold)
                    .monospacedDigit()
                    .foregroundStyle(Color.white)
                    .lineLimit(1)
                    .minimumScaleFactor(0.65)
                    .frame(width: 44, height: 22)
                    .background(score.outcome.badgeColor, in: RoundedRectangle(cornerRadius: 5, style: .continuous))
                    .help("Gemeldeter Stand Heim:Gast \(score.text) · \(score.outcome.description) für \(teamName). Laufend-Status nicht bestätigt.")
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("Gemeldeter Stand Heim zu Gast: \(score.home) zu \(score.away). \(score.outcome.description) für \(teamName). Laufend-Status unbestätigt.")
            } else {
                Color.clear.frame(width: 44, height: 22).accessibilityHidden(true)
            }
        }
        .frame(width: 52)
    }
}
