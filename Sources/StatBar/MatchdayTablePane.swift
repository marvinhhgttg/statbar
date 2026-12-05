import SwiftUI

struct MatchdayTablePane: View {
    let leagueID: String
    var fallback: [StandingsRow] = []
    var highlighted: [String] = []
    let scrollKey: String
    var inWindow = false
    var allowRefresh = true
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
        Group {
            if let competition = SBPokalCompetition(rawValue: leagueID) {
                VStack(alignment: .leading, spacing: 10) {
                    Text("K.-o.-Wettbewerb – keine Ligatabelle.")
                    Button("Pokalrunden öffnen …") { SBPokalWindow.shared.show(competition) }
                }
            } else { leagueTableBody }
        }
    }
    private var leagueTableBody: some View {
        VStack(alignment: .leading, spacing: 8) {
            VStack(alignment: .leading, spacing: 7) {
                if leagueID == FrauenBundesliga.leagueID,
                   let women = rows.first(where: { OpenLigaIdentity.same($0.team, FrauenBundesliga.hsvName) }) {
                    Text("HSV-Frauen · Platz \(women.rank) · \(women.points) Punkte")
                        .sbFont(14, weight: .semibold)
                }
                if let hsv {
                    VStack(alignment: .leading, spacing: 3) {
                        HStack {
                            Text("HSV · Platz \(hsv.rank) · \(hsv.points) Punkte").sbFont(14, weight: .semibold)
                            Spacer(minLength: 4)
                            if let projection = TableExperienceMath.hsvProjection(rows) {
                                Text("Abstand zu Platz 16: \(projection.gap16 > 0 ? "+" : "")\(projection.gap16)")
                                    .sbFont(14, weight: .semibold).monospacedDigit()
                                    .help("HSV-Punkte minus Punkte auf Platz 16. Positiv = Vorsprung, negativ = Rückstand.")
                            } else { Text("Abstand zu Platz 16 offen").sbFont(14).foregroundStyle(.secondary) }
                        }
                        Text(experience.extras[leagueID]?[hsv.id]?.next.map { "Nächster Gegner: \($0)" } ?? "Nächster Gegner: noch nicht verfügbar")
                            .sbFont(14).foregroundStyle(.secondary).lineLimit(2)
                    }
                }
                HStack(spacing: 8) {
                    Picker("Darstellung", selection: $detailed) {
                        Text("Kompakt").tag(false)
                        Text("Ausführlich").tag(true)
                    }.labelsHidden().pickerStyle(.menu).fixedSize()
                    if hsv != nil { Toggle("HSV-Umfeld", isOn: $neighborhood).toggleStyle(.checkbox).sbFont(14) }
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
                        .sbFont(14).foregroundStyle(.secondary)
                } else {
                    Text("Vergleich beginnt mit der ersten vollständigen, frischen Tabellenansicht.")
                        .sbFont(14).foregroundStyle(.secondary)
                }
            }
            .fixedSize(horizontal: false, vertical: true)
            .background(PopupHeightReporter(extra: 58))
            TimelineView(.periodic(from: .now, by: 15)) { _ in
                StatBarUnifiedLeagueTable(rows: visible, leagueID: leagueID, detailed: detailed,
                    scrollKey: scrollKey + (neighborhood ? "|hsv" : "|all"))
            }
        }
        .onAppear { experience.activate(leagueID, rows: rows) }
        .onChange(of: rows) { incoming in experience.activate(leagueID, rows: incoming) }
        .task(id: leagueID) { if allowRefresh { await store.refresh(leagueID: leagueID) } }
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
                }.sbFont(14)
            }
            if expanded {
                TableStatusExplanation(rows: rows)
                Text("Abrufzeit ist nicht die Änderungszeit der Quelle. Die Tabelle ist nicht historisch.").sbFont(14)
                if let last = experience.lastChange[leagueID] { Text(last).sbFont(14).lineLimit(8).help(last).textSelection(.enabled) }
                Text("Build: \(BuildIdentity.label)").sbFont(14).textSelection(.enabled)
            }
        }.foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
    }
}
