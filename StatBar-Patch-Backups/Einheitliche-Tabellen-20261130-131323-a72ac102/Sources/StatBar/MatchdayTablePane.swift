import SwiftUI

struct MatchdayTablePane: View {
    let leagueID: String
    var fallback: [StandingsRow] = []
    var highlighted: [String] = []
    let scrollKey: String
    var inWindow = false
    var openWindow: (() -> Void)? = nil
    @ObservedObject private var store = LiveLeagueTables.shared
    @ObservedObject private var experience = TableExperience.shared
    @AppStorage("StatBar.TableDetailed.v2") private var detailed = false
    @AppStorage("StatBar.HSVNeighborhood.v2") private var neighborhood = false
    @State private var details = false
    private var rows: [StandingsRow] { store.rows(leagueID: leagueID, fallback: fallback, highlighted: highlighted) }
    private var visible: [StandingsRow] { neighborhood ? TableExperienceMath.neighborhood(rows) : rows }
    private var hsv: StandingsRow? { leagueID == "ger.1" ? rows.first { OpenLigaIdentity.same($0.team, "Hamburger SV") } : nil }
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            VStack(alignment: .leading, spacing: 7) {
                if leagueID == FrauenBundesliga.leagueID,
                   let women = rows.first(where: { OpenLigaIdentity.same($0.team, FrauenBundesliga.hsvName) }) {
                    Text("HSV-Frauen · Platz \(women.rank) · \(women.points) Punkte")
                        .font(.system(size: 13, weight: .semibold))
                }
                if let hsv {
                    VStack(alignment: .leading, spacing: 3) {
                        HStack {
                            Text("HSV · Platz \(hsv.rank) · \(hsv.points) Punkte").font(.system(size: 13, weight: .semibold))
                            Spacer(minLength: 4)
                            if let projection = TableExperienceMath.hsvProjection(rows) {
                                Text("Δ16 \(projection.gap16 > 0 ? "+" : "")\(projection.gap16)")
                                    .font(.system(size: 12, weight: .semibold)).monospacedDigit()
                                    .help("HSV-Punkte minus Punkte auf Platz 16. Positiv = Vorsprung, negativ = Rückstand.")
                            } else { Text("Δ16 offen").font(.caption).foregroundStyle(.secondary) }
                        }
                        Text(experience.extras[leagueID]?[hsv.id]?.next.map { "Nächster Gegner: \($0)" } ?? "Nächster Gegner: noch nicht verfügbar")
                            .font(.system(size: 11)).foregroundStyle(.secondary).lineLimit(2)
                    }
                }
                HStack(spacing: 8) {
                    Picker("Darstellung", selection: $detailed) {
                        Text("Kompakt").tag(false)
                        Text("Ausführlich").tag(true)
                    }.labelsHidden().pickerStyle(.menu).fixedSize()
                    if hsv != nil { Toggle("HSV-Umfeld", isOn: $neighborhood).toggleStyle(.checkbox).font(.caption) }
                    Spacer(minLength: 2)
                    Menu {
                        Button("Vergleich hier beginnen") { experience.activate(leagueID, rows: rows, reset: true) }
                            .disabled(!TableExperienceMath.isFresh(rows, now: Date()))
                        if !inWindow {
                            Button("Tabelle im Fenster öffnen …") {
                                if let openWindow { openWindow() } else { TablesWindow.shared.show(leagueID: leagueID) }
                            }
                        }
                    } label: { Image(systemName: "ellipsis.circle") }.menuStyle(.borderlessButton).fixedSize()
                }
                CompactTableStatus(rows: rows, leagueID: leagueID, expanded: $details)
                if let anchor = experience.anchor(leagueID) {
                    Text("Pfeile seit gespeicherter Tabellenansicht \(anchor.capturedAt.formatted(date: .abbreviated, time: .shortened))")
                        .font(.system(size: 10)).foregroundStyle(.secondary)
                } else {
                    Text("Vergleich beginnt mit der ersten vollständigen, frischen Tabellenansicht.")
                        .font(.system(size: 10)).foregroundStyle(.secondary)
                }
            }
            .fixedSize(horizontal: false, vertical: true)
            .background(PopupHeightReporter(extra: 8 + 25 + (detailed ? 16 : 0)))
            GeometryReader { geometry in
                ScrollView(.horizontal, showsIndicators: detailed) {
                    VStack(spacing: 0) {
                        columns
                            .frame(height: 25)
                            .background(Theme.surface)
                        Divider()
                        RememberedScroll(key: scrollKey + (detailed ? "|full" : "|compact") + (neighborhood ? "|hsv" : "|all")) {
                            VStack(spacing: 1) {
                                ForEach(visible) { row in
                                    MatchdayLeagueRow(row: row, leagueID: leagueID, detailed: detailed,
                                        movement: TableExperienceMath.movement(row, anchor: experience.anchor(leagueID)),
                                        change: experience.changes[leagueID]?[row.id], extras: experience.extras[leagueID]?[row.id])
                                }
                                if visible.isEmpty { Text("Keine Tabelle verfügbar.").font(.callout).padding(12) }
                            }.frame(maxWidth: .infinity, alignment: .leading).fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    .frame(width: detailed ? max(940, geometry.size.width) : geometry.size.width, height: max(1, geometry.size.height - (detailed ? 16 : 0)))
                }
            }
        }
        .onAppear { experience.activate(leagueID, rows: rows) }
        .onChange(of: rows) { incoming in experience.activate(leagueID, rows: incoming) }
        .task(id: leagueID) { await store.refresh(leagueID: leagueID) }
    }
    private var columns: some View {
        HStack(spacing: 5) {
            Text("#").frame(width: 20, alignment: .trailing)
            Text("Δ").frame(width: 24)
            Text("Verein").frame(maxWidth: .infinity, alignment: .leading)
            Text("Live").frame(width: 52)
            Text("Sp.").frame(width: 25, alignment: .trailing)
            if detailed {
                Text("S").frame(width: 22, alignment: .trailing)
                Text("U").frame(width: 22, alignment: .trailing)
                Text("N").frame(width: 22, alignment: .trailing)
                Text("Tore").frame(width: 54, alignment: .trailing)
            }
            Text("TD").frame(width: 33, alignment: .trailing)
            Text("Pkt.").frame(width: 28, alignment: .trailing)
            if detailed {
                Text("Form · neu links").frame(width: 107)
                Text("Nächster Gegner").frame(width: 140, alignment: .leading)
            }
        }.font(.system(size: 11, weight: .semibold)).foregroundStyle(.secondary).padding(.horizontal, 4)
    }
}

private struct MatchdayLeagueRow: View {
    let row: StandingsRow
    let leagueID: String
    let detailed: Bool
    let movement: Int?
    let change: TableCellChange?
    let extras: TableClubExtras?
    @Environment(\.accessibilityReduceMotion) private var reducedMotion
    @ObservedObject private var network = NetworkMonitor.shared
    @State private var flashing = false
    @ScaledMetric(relativeTo: .caption) private var rowFont: CGFloat = 13
    private var record: [String] { row.record.split(separator: "-").map(String.init) }
    private func cell(_ text: String, width: CGFloat, changed: Bool = false) -> some View {
        Text(text).frame(width: width, alignment: .trailing)
            .background(flashing && changed ? Color.yellow.opacity(0.22) : Color.clear)
    }
    var body: some View {
        HStack(spacing: 5) {
            cell(row.rank, width: 20, changed: change?.rank == true)
            Group {
                if let movement, movement != 0 {
                    Text("\(movement > 0 ? "↑" : "↓")\(abs(movement))")
                        .foregroundStyle(movement > 0 ? Color.green : Color.red)
                } else { Text("–").foregroundStyle(.tertiary) }
            }.font(.system(size: 10, weight: .semibold)).frame(width: 24)
            ProvisionalTableTeam(name: row.team, active: row.isProvisionalLive && row.isTableFresh && (row.tableFetchedAt.map { Date().timeIntervalSince($0) <= 90 } == true),
                liveScore: row.liveScore).fontWeight(row.isMatchTeam ? .bold : .regular)
            ProvisionalLiveScoreBadge(score: row.liveScore, active: row.isProvisionalLive && row.isTableFresh && (row.tableFetchedAt.map { Date().timeIntervalSince($0) <= 90 } == true), teamName: row.team)
                .background(flashing && change?.score == true ? Color.yellow.opacity(0.22) : Color.clear)
            cell(row.played, width: 25)
            if detailed {
                ForEach(0..<3, id: \.self) { index in cell(record.indices.contains(index) ? record[index] : "–", width: 22) }
                cell(row.goalsFor.flatMap { a in row.goalsAgainst.map { "\(a):\($0)" } } ?? "–", width: 54)
            }
            cell(row.goalDiff, width: 33)
            cell(row.points, width: 28, changed: change?.points == true).fontWeight(.semibold)
            if detailed {
                HStack(spacing: 3) {
                    ForEach(0..<5, id: \.self) { index in
                        let letter = extras.flatMap { $0.form.indices.contains(index) ? $0.form[index] : nil } ?? "–"
                        Text(letter).font(.system(size: 10, weight: .semibold)).foregroundStyle(.white)
                            .frame(width: 19, height: 20)
                            .background(letter == "S" ? Color.green : (letter == "N" ? .red : .gray), in: RoundedRectangle(cornerRadius: 4))
                    }
                }.frame(width: 107)
                Text(extras?.next ?? "–").font(.system(size: 10)).lineLimit(2).frame(width: 140, alignment: .leading)
            }
        }
        .font(.system(size: rowFont)).monospacedDigit().padding(.horizontal, 4).padding(.vertical, 3)
        .background(row.isMatchTeam ? Color.accentColor.opacity(0.10) : Color.clear,
            in: RoundedRectangle(cornerRadius: 5))
        .help(change?.text ?? row.team)
        .task(id: change?.at) {
            guard let change, Date().timeIntervalSince(change.at) < 12, network.isOnline else { flashing = false; return }
            if reducedMotion { flashing = true } else { withAnimation(.easeOut(duration: 0.15)) { flashing = true } }
            do { try await Task.sleep(for: .seconds(3)) } catch { return }
            if reducedMotion { flashing = false } else { withAnimation(.easeOut(duration: 0.25)) { flashing = false } }
        }
    }
}

struct CompactTableStatus: View {
    let rows: [StandingsRow]
    let leagueID: String
    @Binding var expanded: Bool
    @ObservedObject private var network = NetworkMonitor.shared
    @ObservedObject private var experience = TableExperience.shared
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            TimelineView(.periodic(from: .now, by: 15)) { context in
                HStack {
                    Text(!network.isOnline ? "Offline · gespeicherter Stand" :
                        (!TableExperienceMath.isFresh(rows, now: context.date) ? "Veralteter / unbestätigter Stand" :
                            (rows.contains(where: \.isLiveProjection) ? "Vorläufige Live-Tabelle" : "Quellentabelle")))
                    if let date = rows.first?.tableFetchedAt { Text("· Abruf \(date.formatted(date: .omitted, time: .standard))") }
                    Spacer(minLength: 2)
                    Button(expanded ? "Weniger" : "Details") { expanded.toggle() }.buttonStyle(.plain).foregroundStyle(Color.accentColor)
                }.font(.system(size: 10))
            }
            if expanded {
                TableStatusExplanation(rows: rows)
                Text("Abrufzeit ist nicht die Änderungszeit der Quelle. Die Tabelle ist nicht historisch.").font(.system(size: 10))
                if let last = experience.lastChange[leagueID] { Text(last).font(.system(size: 10)).lineLimit(8).help(last).textSelection(.enabled) }
                Text("Build: \(BuildIdentity.label)").font(.system(size: 10)).textSelection(.enabled)
            }
        }.foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
    }
}
