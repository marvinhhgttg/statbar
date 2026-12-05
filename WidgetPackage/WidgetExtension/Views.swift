import SwiftUI
import WidgetKit

struct SBWFooter: View {
    let entry: SBWEntry
    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            if let warning = entry.warning { Text(warning).foregroundStyle(.orange).lineLimit(2) }
            if let date = entry.fetchedAt {
                HStack(spacing: 3) {
                    Text(entry.stale ? "Gespeichert/veraltet · Abruf" : "Netzabruf")
                    Text(date, style: .time)
                }
            }
            Text("OpenLigaDB · ODbL 1.0").lineLimit(1).minimumScaleFactor(0.75)
            Text("Gemeldete Stände · kein Live-Nachweis").font(.system(size: 8)).lineLimit(1).minimumScaleFactor(0.7)
        }.font(.system(size: 9)).foregroundStyle(.secondary)
    }
}
struct SBWTableView: View {
    @Environment(\.widgetFamily) private var family
    let entry: SBWEntry
    private var limit: Int {
        if entry.detailed { return family == .systemLarge ? 5 : (family == .systemMedium ? 2 : 1) }
        return family == .systemLarge ? 11 : (family == .systemMedium ? 4 : 3)
    }
    private var isPortrait: Bool {
        if #available(macOS 27.0, *) { return family == .systemExtraLargePortrait }
        return false
    }
    var body: some View {
        Group {
            if isPortrait { SBWPortraitTableContent(entry: entry) }
            else { regularContent }
        }
        .widgetURL(entry.url).containerBackground(.background, for: .widget)
    }
    private var regularContent: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(entry.title).font(.headline).lineLimit(1).minimumScaleFactor(0.7)
            Text(verbatim: "\(entry.season)/\(entry.season + 1)").font(.caption2).foregroundStyle(.secondary)
            if entry.hidden {
                Label("Spoilerschutz", systemImage: "eye.slash")
                Text("Tabelle in der Widget-Konfiguration freigeben").font(.caption).foregroundStyle(.secondary)
            } else if let table = entry.table, !table.rows.isEmpty {
                Text(table.provisional ? "Vorläufige Live-Tabelle*" : "Quellentabelle").font(.caption2).foregroundStyle(.secondary)
                if !entry.detailed {
                    HStack { Text("#  Verein"); Spacer(); Text("Sp.   TD   Pkt.").monospaced() }.font(.system(size: 10)).foregroundStyle(.secondary)
                }
                ForEach(Array(table.rows.prefix(limit).enumerated()), id: \.element.teamInfoId) { index, row in
                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 3) {
                            Text("\(index + 1)").frame(width: 15, alignment: .trailing)
                            Text(row.teamName).lineLimit(1).minimumScaleFactor(0.65)
                            if !entry.detailed {
                                Spacer(minLength: 1)
                                Text("\(row.matches)").frame(width: 20, alignment: .trailing)
                                Text("\(row.goalDiff)").frame(width: 23, alignment: .trailing)
                                Text("\(row.points)").bold().frame(width: 24, alignment: .trailing)
                            }
                        }.font(.system(size: family == .systemSmall ? 10 : 12)).monospacedDigit()
                        if entry.detailed {
                            Text("Sp. \(row.matches) · S \(row.won) · U \(row.draw) · N \(row.lost) · Pkt. \(row.points)")
                                .font(.system(size: 10)).lineLimit(1).minimumScaleFactor(0.65)
                            let goals = row.goals.map(String.init) ?? "–", against = row.opponentGoals.map(String.init) ?? "–"
                            let form = SBWMath.form(team: row.teamInfoId, games: entry.games, at: entry.date)
                            Text("Tore \(goals):\(against) · Form \(form.isEmpty ? "offen" : form)")
                                .font(.system(size: 10)).foregroundStyle(.secondary).lineLimit(1).minimumScaleFactor(0.65)
                        }
                    }
                }
                if table.rows.count > limit { Text("+\(table.rows.count - limit) · vollständige Tabelle in StatBar").font(.system(size: 9)) }
                if table.provisional { Text("*Gleichstände nicht abschließend aufgelöst").font(.system(size: 8)).foregroundStyle(.secondary) }
            } else if entry.warning == nil { Text("Noch keine Tabelle verfügbar").font(.caption) }
            Spacer(minLength: 0)
            SBWFooter(entry: entry)
        }
    }
}
struct SBWPortraitTableContent: View {
    let entry: SBWEntry

    var body: some View {
        GeometryReader { geometry in
            let count = max(1, entry.table?.rows.count ?? 18)
            let extra: CGFloat = (entry.warning == nil ? 0.0 : 24.0)
                + (entry.table?.provisional == true ? 18.0 : 0.0)
                + (entry.detailed ? 14.0 : 0.0)
            let rowHeight = max(14.0, min(21.0, (geometry.size.height - 124.0 - extra) / CGFloat(count)))
            let rowFont = max(9.5, min(12.0, rowHeight - 3.0))
            VStack(alignment: .leading, spacing: 4) {
                Text(entry.title)
                    .font(.system(size: 14, weight: .semibold))
                    .lineLimit(1).minimumScaleFactor(0.75)
                Text(verbatim: "\(entry.season)/\(entry.season + 1)")
                    .font(.system(size: 10)).foregroundStyle(.secondary)
                if entry.hidden {
                    Label("Spoilerschutz", systemImage: "eye.slash").font(.subheadline)
                    Text("Tabelle in der Widget-Konfiguration freigeben")
                        .font(.caption).foregroundStyle(.secondary)
                    Spacer(minLength: 0)
                } else if let table = entry.table, !table.rows.isEmpty {
                    Text(table.provisional ? "Vorläufige Live-Tabelle* · vollständig" : "Quellentabelle · vollständig")
                        .font(.system(size: 9)).foregroundStyle(.secondary).lineLimit(1)
                    if entry.detailed {
                        Text("Hochformat zeigt die vollständige Kompaktansicht")
                            .font(.system(size: 8)).foregroundStyle(.secondary).lineLimit(1)
                    }
                    HStack(spacing: 4) {
                        Text("#").frame(width: 19, alignment: .trailing)
                        Text("Verein").frame(maxWidth: .infinity, alignment: .leading)
                        Text("Sp.").frame(width: 23, alignment: .trailing)
                        Text("TD").frame(width: 26, alignment: .trailing)
                        Text("Pkt.").frame(width: 29, alignment: .trailing)
                    }
                    .font(.system(size: 9)).foregroundStyle(.secondary)
                    VStack(spacing: 0) {
                        ForEach(Array(table.rows.enumerated()), id: \.element.teamInfoId) { index, row in
                            HStack(spacing: 4) {
                                Text(verbatim: String(index + 1)).frame(width: 19, alignment: .trailing)
                                Text(verbatim: row.teamName)
                                    .lineLimit(1).minimumScaleFactor(0.7)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                Text(verbatim: String(row.matches)).frame(width: 23, alignment: .trailing)
                                Text(verbatim: String(row.goalDiff)).frame(width: 26, alignment: .trailing)
                                Text(verbatim: String(row.points)).bold().frame(width: 29, alignment: .trailing)
                            }
                            .font(.system(size: rowFont)).monospacedDigit()
                            .frame(height: rowHeight)
                        }
                    }
                    if table.provisional {
                        Text("*Gleichstände nicht abschließend aufgelöst")
                            .font(.system(size: 8)).foregroundStyle(.secondary).lineLimit(2)
                    }
                    Spacer(minLength: 0)
                } else {
                    if entry.warning == nil { Text("Noch keine Tabelle verfügbar").font(.caption) }
                    Spacer(minLength: 0)
                }
                VStack(alignment: .leading, spacing: 2) {
                    if let warning = entry.warning {
                        Text(warning).foregroundStyle(.orange).lineLimit(2)
                    }
                    if let fetchedAt = entry.fetchedAt {
                        HStack(spacing: 3) {
                            Text(entry.stale ? "Gespeichert/veraltet · Abruf" : "Netzabruf")
                            Text(fetchedAt, style: .time)
                        }
                    }
                    Text("OpenLigaDB · ODbL 1.0").lineLimit(1)
                    Text("Gemeldete Stände · kein Live-Nachweis").lineLimit(1).minimumScaleFactor(0.8)
                }
                .font(.system(size: 8)).foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
    }
}

struct SBWMatchView: View {
    @Environment(\.widgetFamily) private var family
    let entry: SBWEntry
    var body: some View {
        VStack(alignment: .leading, spacing: family == .systemSmall ? 3 : 7) {
            Text(entry.title).font(.headline).lineLimit(1).minimumScaleFactor(0.7)
            if let game = entry.match {
                Text(game.team1.teamName).font(family == .systemSmall ? .caption : .subheadline).bold().lineLimit(family == .systemSmall ? 1 : 2)
                if entry.hidden { Label("Ergebnis verborgen", systemImage: "eye.slash").font(.caption) }
                else {
                    Text(game.score(at: entry.timestamp(for: game))?.text ?? "–:–").font(.system(size: family == .systemSmall ? 24 : 32, weight: .bold)).monospacedDigit()
                    Text(game.status(at: entry.timestamp(for: game))).font(.system(size: family == .systemSmall ? 9 : 11)).foregroundStyle(.secondary).lineLimit(family == .systemSmall ? 1 : 2).minimumScaleFactor(0.75)
                }
                Text(game.team2.teamName).font(family == .systemSmall ? .caption : .subheadline).bold().lineLimit(family == .systemSmall ? 1 : 2)
                if let kickoff = game.kickoff {
                    Text(kickoff.formatted(date: family == .systemSmall ? .omitted : .abbreviated, time: .shortened)).font(.caption2)
                    if family != .systemSmall && kickoff > entry.date && !game.matchIsFinished {
                        HStack(spacing: 3) { Text("Geplant in"); Text(kickoff, style: .relative) }.font(.caption2).foregroundStyle(.secondary)
                    }
                } else { Text("Termin offen").font(.caption2) }
                if family != .systemSmall, !entry.hidden, let update = game.lastUpdateDateTime {
                    Text("Quellenstand: " + update).font(.system(size: 9)).foregroundStyle(.secondary).lineLimit(1)
                }
            } else { Text("Widget bearbeiten: Wettbewerb und Partie wählen").font(.caption) }
            Spacer(minLength: 0); SBWFooter(entry: entry)
        }.widgetURL(entry.url).containerBackground(.background, for: .widget)
    }
}
struct SBWDayView: View {
    @Environment(\.widgetFamily) private var family
    let entry: SBWEntry
    private var limit: Int { family == .systemLarge ? 7 : (family == .systemMedium ? 3 : 1) }
    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack { Text("Heute").font(.headline); Spacer(); Text(entry.date, style: .date).font(.caption2) }
            if entry.games.isEmpty {
                Text(entry.warning == nil ? "Keine terminierten Partien laut Quelle" : "Keine vollständige Tagesliste verfügbar").font(.caption)
            }
            ForEach(entry.games.prefix(limit), id: \.key) { game in
                Link(destination: game.key.flatMap { SBWLinks.make("match", league: $0.league, season: $0.season, matchID: $0.matchID) } ?? entry.url!) {
                    VStack(alignment: .leading, spacing: 1) {
                        HStack(spacing: 3) {
                            Text(game.team1.teamName + " – " + game.team2.teamName).lineLimit(1).minimumScaleFactor(0.65)
                            Spacer(minLength: 0)
                            if !entry.hidden { Text(game.score(at: entry.timestamp(for: game))?.text ?? "–:–").bold().monospacedDigit() }
                        }.font(.system(size: 11))
                        HStack(spacing: 3) {
                            if let kickoff = game.kickoff { Text(kickoff, style: .time) }
                            Text(game.key?.league.name ?? "")
                            if !entry.hidden && game.confirmedFinal(at: entry.timestamp(for: game)) { Text("· Ende") }
                        }.font(.system(size: 9)).foregroundStyle(.secondary).lineLimit(1)
                    }
                }.buttonStyle(.plain)
            }
            if entry.games.count > limit { Text("+\(entry.games.count - limit) weitere · StatBar öffnen").font(.system(size: 9)) }
            if entry.hidden { Label("Ergebnisse verborgen", systemImage: "eye.slash").font(.system(size: 9)).foregroundStyle(.secondary) }
            Spacer(minLength: 0); SBWFooter(entry: entry)
        }.widgetURL(entry.url).containerBackground(.background, for: .widget)
    }
}
