import Foundation
import SwiftUI

// StatBar detailed league tables, reference layout v1. Compact tables stay separate.
enum SBReferenceTableField: String, CaseIterable, Identifiable, Sendable {
    case played, wins, draws, losses, goals, difference, points, form, next
    var id: String { rawValue }
    var title: String {
        switch self {
        case .played: return "SP"
        case .wins: return "S"
        case .draws: return "U"
        case .losses: return "N"
        case .goals: return "+/-"
        case .difference: return "TD"
        case .points: return "PKT"
        case .form: return "Form"
        case .next: return "Nächste"
        }
    }
    var explanation: String {
        switch self {
        case .played: return "Spiele laut angezeigtem Tabellenstand"
        case .wins: return "Siege"
        case .draws: return "Unentschieden"
        case .losses: return "Niederlagen"
        case .goals: return "Erzielte Tore und Gegentore"
        case .difference: return "Tordifferenz"
        case .points: return "Punkte laut angezeigtem Tabellenstand"
        case .form: return "Fünf abgeschlossene Ligaspiele: ältestes links, jüngstes rechts unterstrichen"
        case .next: return "Nächster datierter Gegner aus dem gespeicherten Liga-Saisonbestand"
        }
    }
    var width: CGFloat {
        switch self {
        case .played: return 34
        case .wins, .draws, .losses: return 30
        case .goals: return 64
        case .difference, .points: return 44
        case .form: return 166
        case .next: return 50
        }
    }
}
enum SBReferenceTableLayout {
    static let rank: CGFloat = 26
    static let minimumTeam: CGFloat = 230
    static let gap: CGFloat = 8
    static let horizontalPadding: CGFloat = 10
    static func scale(_ value: CGFloat) -> CGFloat { value.isFinite ? min(4, max(1, value)) : 1 }
    static func fixedWidth(scale raw: CGFloat) -> CGFloat {
        let fields = SBReferenceTableField.allCases
        return (rank + fields.reduce(CGFloat(0)) { $0 + $1.width } + CGFloat(fields.count + 1) * gap + 2 * horizontalPadding) * scale(raw)
    }
    static func minimumWidth(scale raw: CGFloat) -> CGFloat { fixedWidth(scale: raw) + minimumTeam * scale(raw) }
    static func width(viewport: CGFloat, scale: CGFloat) -> CGFloat {
        max(viewport.isFinite ? max(1, viewport) : 1, minimumWidth(scale: scale))
    }
    static func teamWidth(total: CGFloat, scale raw: CGFloat) -> CGFloat {
        max(minimumTeam * scale(raw), total - fixedWidth(scale: raw))
    }
}
enum SBReferenceTableValues {
    static func count(_ value: String) -> String {
        guard let number = Int(value.trimmingCharacters(in: .whitespacesAndNewlines)), number >= 0 else { return "–" }
        return String(number)
    }
    static func points(_ value: String) -> String {
        guard let number = Int(value.trimmingCharacters(in: .whitespacesAndNewlines)) else { return "–" }
        return String(number)
    }
    static func goals(for home: Int?, against away: Int?) -> String {
        guard let home, let away, home >= 0, away >= 0 else { return "–" }
        return "\(home)-\(away)"
    }
    static func difference(_ raw: String) -> String {
        let normalized = raw.trimmingCharacters(in: .whitespacesAndNewlines).replacingOccurrences(of: "−", with: "-")
        guard let number = Int(normalized) else { return "–" }
        return number > 0 ? "+\(number)" : String(number)
    }
    static func form(_ newestFirst: [String]) -> [String] {
        Array(StatBarTableValues.form(newestFirst).reversed())
    }
    static func opponent(_ detail: String?) -> String? {
        guard let detail else { return nil }
        let name = detail.components(separatedBy: " · ").first?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        guard !name.isEmpty, !["–", "-", "Termin offen"].contains(name) else { return nil }
        return name
    }
    static func badgeVisible(_ row: StandingsRow, online: Bool, now: Date) -> Bool {
        guard online, row.isProvisionalLive, row.isTableFresh, row.liveScore != nil, let date = row.tableFetchedAt else { return false }
        return (0...90.0).contains(now.timeIntervalSince(date))
    }
    static func value(_ field: SBReferenceTableField, row: StandingsRow) -> String {
        switch field {
        case .played: return count(row.played)
        case .wins: return StatBarTableValues.record(row.record)[0]
        case .draws: return StatBarTableValues.record(row.record)[1]
        case .losses: return StatBarTableValues.record(row.record)[2]
        case .goals: return goals(for: row.goalsFor, against: row.goalsAgainst)
        case .difference: return difference(row.goalDiff)
        case .points: return points(row.points)
        case .form, .next: return "–"
        }
    }
}
@MainActor
struct SBReferenceDetailedLeagueTable: View {
    let rows: [StandingsRow]
    let leagueID: String
    let scrollKey: String
    @ObservedObject private var experience = TableExperience.shared
    @ScaledMetric(relativeTo: .body) private var fontSize: CGFloat = 14
    private var scale: CGFloat { SBReferenceTableLayout.scale(fontSize / 14) }
    var body: some View {
        GeometryReader { geometry in
            let viewport = max(1, geometry.size.width)
            let width = SBReferenceTableLayout.width(viewport: viewport, scale: scale)
            let narrow = width > viewport + 1
            VStack(alignment: .leading, spacing: 0) {
                ScrollView(.horizontal, showsIndicators: true) {
                    VStack(alignment: .leading, spacing: 0) {
                        header(width: width)
                        RememberedScroll(key: scrollKey + "|reference-detailed-v1") {
                            VStack(spacing: 0) {
                                ForEach(rows) { row in
                                    SBReferenceDetailedRow(row: row, leagueID: leagueID, width: width, scale: scale,
                                        movement: TableExperienceMath.movement(row, anchor: experience.anchor(leagueID)),
                                        change: experience.changes[leagueID]?[row.id], extras: experience.extras[leagueID]?[row.id])
                                }
                                if rows.isEmpty { Text("Keine Tabelle verfügbar.").font(.system(size: 14 * scale)).padding(16) }
                            }.frame(width: width, alignment: .leading).fixedSize(horizontal: false, vertical: true).padding(.bottom, 8)
                        }.frame(width: width).frame(maxHeight: .infinity)
                    }.frame(width: width, height: max(1, geometry.size.height - 25 * scale - 18), alignment: .top).padding(.bottom, 18)
                }.frame(width: viewport).frame(maxHeight: .infinity)
                Text(narrow ? "Seitwärts scrollen · Form: ältestes links, jüngstes rechts unterstrichen" : "Form: ältestes links, jüngstes rechts unterstrichen · – = nicht verfügbar")
                    .font(.system(size: 11 * scale)).foregroundStyle(.secondary).lineLimit(1).minimumScaleFactor(0.7)
                    .frame(height: 25 * scale, alignment: .leading).padding(.horizontal, 10)
            }.frame(width: viewport, height: max(1, geometry.size.height), alignment: .topLeading).clipped()
        }
    }
    private func header(width: CGFloat) -> some View {
        HStack(spacing: SBReferenceTableLayout.gap * scale) {
            Text("#").frame(width: SBReferenceTableLayout.rank * scale, alignment: .leading)
            Text("Verein").frame(width: SBReferenceTableLayout.teamWidth(total: width, scale: scale), alignment: .leading)
            ForEach(SBReferenceTableField.allCases) { field in
                Text(field.title).frame(width: field.width * scale, alignment: .center).help(field.explanation)
            }
        }.font(.system(size: 12 * scale, weight: .semibold)).foregroundStyle(.secondary)
            .padding(.horizontal, SBReferenceTableLayout.horizontalPadding * scale).frame(height: 36 * scale)
            .accessibilityAddTraits(.isHeader)
    }
}
@MainActor
private struct SBReferenceDetailedRow: View {
    let row: StandingsRow
    let leagueID: String
    let width: CGFloat
    let scale: CGFloat
    let movement: Int?
    let change: TableCellChange?
    let extras: TableClubExtras?
    @ObservedObject private var network = NetworkMonitor.shared
    @Environment(\.accessibilityReduceMotion) private var reducedMotion
    @State private var flashing = false
    private var active: Bool { SBReferenceTableValues.badgeVisible(row, online: network.isOnline, now: Date()) }
    var body: some View {
        HStack(spacing: SBReferenceTableLayout.gap * scale) {
            rank
            team.frame(width: SBReferenceTableLayout.teamWidth(total: width, scale: scale), alignment: .leading)
            ForEach(SBReferenceTableField.allCases) { field in
                Group {
                    if field == .form { form }
                    else if field == .next { opponent }
                    else { number(field) }
                }.frame(width: field.width * scale, alignment: .center)
            }
        }.font(.system(size: 14 * scale)).foregroundStyle(.primary).monospacedDigit()
            .padding(.horizontal, SBReferenceTableLayout.horizontalPadding * scale).padding(.vertical, 4 * scale)
            .frame(width: width, alignment: .leading).frame(minHeight: 40 * scale, alignment: .leading)
            .background(row.isMatchTeam ? Color.accentColor.opacity(0.08) : Color.clear, in: RoundedRectangle(cornerRadius: 6))
            .help(change?.text ?? row.team)
            .task(id: change?.at) {
                guard let change, (0...12.0).contains(Date().timeIntervalSince(change.at)), network.isOnline else { flashing = false; return }
                if reducedMotion { flashing = true } else { withAnimation(.easeOut(duration: 0.15)) { flashing = true } }
                do { try await Task.sleep(for: .seconds(3)) } catch { return }
                if reducedMotion { flashing = false } else { withAnimation(.easeOut(duration: 0.25)) { flashing = false } }
            }
    }
    private var rank: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(row.rank).fontWeight(.semibold)
            if let movement, movement != 0 {
                Text("\(movement > 0 ? "↑" : "↓")\(abs(movement))")
                    .font(.system(size: 9 * scale, weight: .semibold)).foregroundStyle(movement > 0 ? Color.green : Color.red)
            }
        }.frame(width: SBReferenceTableLayout.rank * scale, alignment: .leading)
            .background(flashing && change?.rank == true ? Color.yellow.opacity(0.2) : Color.clear)
            .accessibilityLabel("Platz \(row.rank)")
    }
    private var team: some View {
        HStack(spacing: 8 * scale) {
            LogoView(teamID: row.team, sport: .soccer, league: leagueID, label: row.team, size: 21 * scale)
                .id(leagueID + "|" + row.id)
            Text(row.team).fontWeight(row.isMatchTeam ? .semibold : .regular).lineLimit(2)
                .fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading)
            badge
        }
    }
    private var badge: some View {
        Group {
            if active, let score = row.liveScore {
                Text("\(score.home) - \(score.away)").font(.system(size: 12 * scale, weight: .semibold))
                    .foregroundStyle(.white).lineLimit(1).minimumScaleFactor(0.65)
                    .frame(width: 44 * scale, height: 23 * scale)
                    .background(score.outcome.badgeColor, in: RoundedRectangle(cornerRadius: 5))
                    .background(flashing && change?.score == true ? Color.yellow.opacity(0.2) : Color.clear)
                    .help("Gemeldeter Spielstand Heim:Gast \(score.text) · \(score.outcome.description) für \(row.team). Laufend-Status unbestätigt.")
                    .accessibilityLabel("Gemeldeter Spielstand Heim zu Gast \(score.home) zu \(score.away). \(score.outcome.description) für \(row.team). Kein bestätigter Live-Status.")
            } else { Color.clear.frame(width: 44 * scale, height: 23 * scale).accessibilityHidden(true) }
        }.frame(width: 44 * scale)
    }
    private func number(_ field: SBReferenceTableField) -> some View {
        Text(SBReferenceTableValues.value(field, row: row)).fontWeight(field == .points ? .bold : (field == .difference ? .semibold : .regular))
            .lineLimit(1).minimumScaleFactor(0.65)
            .background(flashing && field == .points && change?.points == true ? Color.yellow.opacity(0.2) : Color.clear)
            .accessibilityLabel(field.explanation + ": " + SBReferenceTableValues.value(field, row: row))
    }
    private var form: some View {
        HStack(spacing: 9 * scale) {
            ForEach(Array(SBReferenceTableValues.form(extras?.form ?? []).enumerated()), id: \.offset) { entry in
                VStack(spacing: 3 * scale) {
                    Text(entry.element).font(.system(size: 12 * scale, weight: .semibold)).foregroundStyle(.white)
                        .frame(width: 26 * scale, height: 26 * scale)
                        .background(color(entry.element), in: RoundedRectangle(cornerRadius: 5))
                    Capsule().fill(entry.offset == 4 && entry.element != "–" ? color(entry.element) : Color.clear)
                        .frame(width: 18 * scale, height: 1.5 * scale)
                }.accessibilityLabel(formLabel(entry.element, latest: entry.offset == 4))
            }
        }.help(SBReferenceTableField.form.explanation)
    }
    private func color(_ result: String) -> Color {
        switch result {
        case "S": return Color(red: 0.25, green: 0.57, blue: 0.40)
        case "N": return Color(red: 0.78, green: 0.27, blue: 0.25)
        case "U": return Color(red: 0.57, green: 0.59, blue: 0.60)
        default: return Color.gray.opacity(0.32)
        }
    }
    private func formLabel(_ value: String, latest: Bool) -> String {
        let result = value == "S" ? "Sieg" : value == "U" ? "Unentschieden" : value == "N" ? "Niederlage" : "Nicht verfügbar"
        return (latest ? "Jüngstes abgeschlossenes Ligaspiel: " : "Abgeschlossenes Ligaspiel: ") + result
    }
    @ViewBuilder private var opponent: some View {
        if let name = SBReferenceTableValues.opponent(extras?.next) {
            LogoView(teamID: name, sport: .soccer, league: leagueID, label: name, size: 23 * scale)
                .id(leagueID + "|next|" + name)
                .help("Geplanter nächster Gegner laut gespeichertem Liga-Saisonbestand: " + (extras?.next ?? name))
                .accessibilityLabel("Nächster geplanter Gegner: " + name)
        } else { Text("–").foregroundStyle(.secondary).accessibilityLabel("Nächster Gegner nicht verfügbar") }
    }
}
