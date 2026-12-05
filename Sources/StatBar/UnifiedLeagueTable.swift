import Foundation
import SwiftUI

// StatBar unified league table v1
// Columns are identical across all MatchdayTablePane callers.
enum StatBarTableField: String, CaseIterable, Identifiable, Sendable {
    case played, wins, draws, losses, goals, points, form, difference
    var id: String { rawValue }
    var title: String {
        switch self {
        case .played: return "Sp."
        case .wins: return "S"
        case .draws: return "U"
        case .losses: return "N"
        case .difference: return "TD"
        case .goals: return "Tore"
        case .points: return "Pkt."
        case .form: return "Form"
        }
    }
    var explanation: String {
        switch self {
        case .played: return "Spiele"
        case .wins: return "Siege"
        case .draws: return "Unentschieden"
        case .losses: return "Niederlagen"
        case .difference: return "Tordifferenz: erzielte Tore minus Gegentore"
        case .goals: return "Torverhältnis: erzielte Tore zu Gegentoren"
        case .points: return "Punkte"
        case .form: return "Letzte fünf abgeschlossene Ligaspiele, neuestes links"
        }
    }
    var width: CGFloat {
        switch self {
        case .played: return 40
        case .wins, .draws, .losses: return 32
        case .difference: return 46
        case .goals: return 70
        case .points: return 48
        case .form: return 128
        }
    }
}
enum StatBarTableLayout: Equatable {
    case columns, cards
    static func fields(detailed: Bool, compactGoalDifference: Bool = false) -> [StatBarTableField] {
        detailed ? [.played, .wins, .draws, .losses, .goals, .points, .form] : [.played, compactGoalDifference ? .difference : .goals, .points]
    }
    static func kind(width: CGFloat, detailed: Bool, scale: CGFloat) -> StatBarTableLayout {
        guard width.isFinite, scale.isFinite else { return .cards }
        return width >= (detailed ? 780 : 370) * max(1, scale) ? .columns : .cards
    }
    static func gridColumns(width: CGFloat, detailed: Bool, scale: CGFloat) -> Int {
        detailed && width >= 360 * max(1, scale) ? 6 : 3
    }
    static func teamWidth(width: CGFloat, detailed: Bool, scale: CGFloat, compactGoalDifference: Bool = false) -> CGFloat {
        let fields = fields(detailed: detailed, compactGoalDifference: compactGoalDifference)
        let used = (26 + 24 + fields.reduce(CGFloat(0)) { $0 + $1.width } + CGFloat(fields.count + 2) * 6) * scale + 16
        return max(100 * scale, width - used)
    }
}
enum StatBarTableValues {
    static func record(_ text: String) -> [String] {
        let parts = text.split(separator: "-", omittingEmptySubsequences: false).map { $0.trimmingCharacters(in: .whitespaces) }
        guard parts.count == 3, parts.allSatisfy({ Int($0).map { $0 >= 0 } == true }) else { return ["–", "–", "–"] }
        return parts
    }
    static func goals(for value: Int?, against: Int?) -> String {
        guard let value, let against, value >= 0, against >= 0 else { return "–" }
        return "\(value):\(against)"
    }
    static func form(_ input: [String]) -> [String] {
        (0..<5).map { index in
            guard input.indices.contains(index), ["S", "U", "N"].contains(input[index]) else { return "–" }
            return input[index]
        }
    }
    static func value(_ field: StatBarTableField, row: StandingsRow) -> String {
        switch field {
        case .played: return row.played
        case .wins: return record(row.record)[0]
        case .draws: return record(row.record)[1]
        case .losses: return record(row.record)[2]
        case .difference: return row.goalDiff
        case .goals: return goals(for: row.goalsFor, against: row.goalsAgainst)
        case .points: return row.points
        case .form: return "–"
        }
    }
}
struct StatBarUnifiedLeagueTable: View {
    let rows: [StandingsRow]
    let leagueID: String
    let detailed: Bool
    let scrollKey: String
    var compactGoalDifference = false
    @ObservedObject private var experience = TableExperience.shared
    @ScaledMetric(relativeTo: .body) private var rowFont: CGFloat = 16
    private var scale: CGFloat { max(1, rowFont / 14) }
    var body: some View {
        if detailed {
            SBReferenceDetailedLeagueTable(rows: rows, leagueID: leagueID, scrollKey: scrollKey)
        } else {
            compactBody
        }
    }
    private var compactBody: some View {
        GeometryReader { geometry in
            let width = max(1, geometry.size.width)
            let layout = StatBarTableLayout.kind(width: width, detailed: detailed, scale: scale)
            VStack(alignment: .leading, spacing: 0) {
                header(width: width, layout: layout)
                if detailed {
                    Text("S = Siege · U = Unentschieden · N = Niederlagen · Form: neuestes Spiel links")
                        .font(.system(size: 14 * scale)).foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true).padding(.horizontal, 8).padding(.vertical, 5)
                }
                Divider()
                RememberedScroll(key: scrollKey + "|unified-v1|" + (detailed ? "full" : "compact")) {
                    VStack(spacing: layout == .cards ? 6 : 2) {
                        ForEach(rows) { row in
                            StatBarUnifiedLeagueRow(row: row, leagueID: leagueID, detailed: detailed, compactGoalDifference: compactGoalDifference,
                                width: width, scale: scale, rowFont: rowFont, layout: layout,
                                movement: TableExperienceMath.movement(row, anchor: experience.anchor(leagueID)),
                                change: experience.changes[leagueID]?[row.id], extras: experience.extras[leagueID]?[row.id])
                        }
                        if rows.isEmpty { Text("Keine Tabelle verfügbar.").font(.system(size: rowFont)).padding(16) }
                    }
                    .frame(width: width, alignment: .leading).fixedSize(horizontal: false, vertical: true)
                    .padding(.bottom, 8)
                }.frame(maxWidth: .infinity, maxHeight: .infinity)
            }.frame(width: width, height: max(1, geometry.size.height), alignment: .top)
        }
    }
    @ViewBuilder private func header(width: CGFloat, layout: StatBarTableLayout) -> some View {
        if layout == .columns {
            HStack(spacing: 6 * scale) {
                Text("#").frame(width: 26 * scale, alignment: .trailing)
                Text("Δ").frame(width: 24 * scale)
                Text("Verein").frame(width: StatBarTableLayout.teamWidth(width: width, detailed: detailed, scale: scale, compactGoalDifference: compactGoalDifference), alignment: .leading)
                ForEach(StatBarTableLayout.fields(detailed: detailed, compactGoalDifference: compactGoalDifference)) { field in
                    Text(field.title).frame(width: field.width * scale, alignment: field == .form ? .center : .trailing).help(field.explanation)
                }
            }.font(.system(size: 14 * scale, weight: .semibold)).foregroundStyle(.secondary)
                .padding(.horizontal, 8).padding(.vertical, 8)
        } else {
            Text(detailed ? "Verein · Spiele · S / U / N · Tore · Punkte · Form" : (compactGoalDifference ? "Verein · Spiele · TD · Punkte" : "Verein · Spiele · Tore · Punkte"))
                .font(.system(size: 14 * scale, weight: .semibold)).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true).padding(8)
        }
    }
}
private struct StatBarUnifiedLeagueRow: View {
    let row: StandingsRow
    let leagueID: String
    let detailed: Bool
    let compactGoalDifference: Bool
    let width: CGFloat
    let scale: CGFloat
    let rowFont: CGFloat
    let layout: StatBarTableLayout
    let movement: Int?
    let change: TableCellChange?
    let extras: TableClubExtras?
    @Environment(\.accessibilityReduceMotion) private var reducedMotion
    @ObservedObject private var network = NetworkMonitor.shared
    @State private var flashing = false
    private var active: Bool {
        network.isOnline && row.isProvisionalLive && row.isTableFresh &&
        row.tableFetchedAt.map { (0...90.0).contains(Date().timeIntervalSince($0)) } == true
    }
    private var fields: [StatBarTableField] { StatBarTableLayout.fields(detailed: detailed, compactGoalDifference: compactGoalDifference) }
    var body: some View {
        Group {
            if layout == .columns { columns } else { card }
        }
        .font(.system(size: rowFont)).monospacedDigit()
        .padding(.horizontal, 8).padding(.vertical, layout == .cards ? 9 : 5)
        .frame(width: width, alignment: .leading)
        .background(row.isMatchTeam ? Color.accentColor.opacity(0.12) : Color.clear, in: RoundedRectangle(cornerRadius: 7))
        .help(change?.text ?? row.team)
        .task(id: change?.at) {
            guard let change, Date().timeIntervalSince(change.at) < 12, network.isOnline else { flashing = false; return }
            if reducedMotion { flashing = true } else { withAnimation(.easeOut(duration: 0.15)) { flashing = true } }
            do { try await Task.sleep(for: .seconds(3)) } catch { return }
            if reducedMotion { flashing = false } else { withAnimation(.easeOut(duration: 0.25)) { flashing = false } }
        }
    }
    private var position: some View {
        Text(row.rank).frame(width: 26 * scale, alignment: .trailing)
            .foregroundStyle(.secondary)
            .background(flashing && change?.rank == true ? Color.yellow.opacity(0.22) : Color.clear)
    }
    private var arrow: some View {
        Group {
            if let movement, movement != 0 {
                Text("\(movement > 0 ? "↑" : "↓")\(abs(movement))").foregroundStyle(movement > 0 ? Color.green : Color.red)
            } else { Text("–").foregroundStyle(.tertiary) }
        }.font(.system(size: 14 * scale, weight: .semibold)).frame(width: 24 * scale)
    }
    private var team: some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 4) {
                if active, let score = row.liveScore { Circle().fill(score.outcome.dotColor).frame(width: 6, height: 6) }
                Text(row.team).fontWeight(row.isMatchTeam ? .bold : .regular)
                    .lineLimit(2).fixedSize(horizontal: false, vertical: true)
            }
            if active, let score = row.liveScore {
                Text("Gemeldet: \(score.text)").font(.system(size: 14 * scale, weight: .semibold))
                    .foregroundStyle(score.outcome.dotColor)
                    .help("Gemeldeter Spielstand Heim:Gast. Kein bestätigter Live-Status.")
            }
        }.frame(maxWidth: .infinity, alignment: .leading)
            .background(flashing && change?.score == true ? Color.yellow.opacity(0.22) : Color.clear)
    }
    private var columns: some View {
        HStack(spacing: 6 * scale) {
            position; arrow
            team.frame(width: StatBarTableLayout.teamWidth(width: width, detailed: detailed, scale: scale, compactGoalDifference: compactGoalDifference))
            ForEach(fields) { field in
                if field == .form { form.frame(width: field.width * scale) }
                else {
                    value(field).frame(width: field.width * scale, alignment: .trailing)
                }
            }
        }
    }
    private var card: some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack(spacing: 6 * scale) { position; arrow; team }
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(minimum: 0), spacing: 6),
                count: StatBarTableLayout.gridColumns(width: width, detailed: detailed, scale: scale)), alignment: .center, spacing: 8) {
                ForEach(fields.filter { $0 != .form }) { field in
                    VStack(spacing: 3) {
                        Text(field.title).font(.system(size: 14 * scale)).foregroundStyle(.secondary)
                        value(field)
                    }.frame(maxWidth: .infinity).help(field.explanation)
                }
            }
            if detailed {
                HStack(spacing: 8) {
                    Text("Form").font(.system(size: 14 * scale)).foregroundStyle(.secondary)
                    form
                    Spacer(minLength: 0)
                }
            }
        }
    }
    private func value(_ field: StatBarTableField) -> some View {
        Text(StatBarTableValues.value(field, row: row))
            .fontWeight(field == .points ? .semibold : .regular)
            .lineLimit(1).fixedSize(horizontal: true, vertical: false)
            .background(flashing && field == .points && change?.points == true ? Color.yellow.opacity(0.22) : Color.clear)
            .accessibilityLabel(field.explanation + ": " + StatBarTableValues.value(field, row: row))
    }
    private var form: some View {
        HStack(spacing: 3 * scale) {
            ForEach(Array(StatBarTableValues.form(extras?.form ?? []).enumerated()), id: \.offset) { item in
                Text(item.element).font(.system(size: 14 * scale, weight: .semibold)).foregroundStyle(.white)
                    .frame(width: 22 * scale, height: 24 * scale)
                    .background(item.element == "S" ? Color.green : (item.element == "N" ? Color.red : Color.gray), in: RoundedRectangle(cornerRadius: 4))
            }
        }.help("Letzte fünf abgeschlossene Ligaspiele dieser Saison. Neuestes links. S = Sieg, U = Unentschieden, N = Niederlage; – = nicht verfügbar.")
    }
}
