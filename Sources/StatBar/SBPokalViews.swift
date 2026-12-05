import AppKit
import Combine
import SwiftUI

@MainActor
final class SBPokalStore: ObservableObject {
    static let shared = SBPokalStore()
    @Published private(set) var snapshots: [SBPokalCompetition: SBPokalSnapshot] = [:]
    @Published private(set) var loading: Set<SBPokalCompetition> = []
    func accept(_ snapshot: SBPokalSnapshot) {
        if let old = snapshots[snapshot.competition], old.assembledAt > snapshot.assembledAt { return }
        snapshots[snapshot.competition] = snapshot
    }
    func refresh(_ competition: SBPokalCompetition) async {
        guard !loading.contains(competition) else { return }
        loading.insert(competition); defer { loading.remove(competition) }
        if let snapshot = await OpenLigaDBProvider.shared.cupSnapshot(competition) { accept(snapshot) }
    }
}
@MainActor
enum SBPokalMigration {
    static func applyOnce() {
        let defaults = UserDefaults.standard, key = "StatBar.DFBPokal.Added.v1"
        guard !defaults.bool(forKey: key) else { return }
        let prefs = UserPreferencesManager.shared
        defaults.set(Array(prefs.enabledLeagues), forKey: "StatBar.DFBPokal.PreviousEnabled.v1")
        prefs.enabledLeagues = prefs.enabledLeagues.union(SBPokalCompetition.allCases.map(\.rawValue))
        defaults.set(true, forKey: key)
    }
}
@MainActor
final class SBPokalMenu: NSObject {
    static let shared = SBPokalMenu()
    static func install(into menu: NSMenu) {
        for (offset, competition) in SBPokalCompetition.allCases.enumerated() {
            let item = NSMenuItem(title: competition.title + " …", action: #selector(SBPokalMenu.openCup(_:)), keyEquivalent: "")
            item.target = shared; item.representedObject = competition.rawValue
            item.isEnabled = !HSVFanCenter.shared.spoiler
            item.image = NSImage(systemSymbolName: "trophy", accessibilityDescription: "DFB-Pokal")
            item.attributedTitle = NSAttributedString(string: item.title, attributes: [
                .font: NSFont.systemFont(ofSize: UserPreferencesManager.shared.largeText ? 18 : 16, weight: .semibold),
                .foregroundColor: item.isEnabled ? NSColor.controlAccentColor : NSColor.secondaryLabelColor])
            menu.insertItem(item, at: min(2 + offset, menu.numberOfItems))
        }
    }
    @objc private func openCup(_ sender: NSMenuItem) {
        guard let id = sender.representedObject as? String, let competition = SBPokalCompetition(rawValue: id) else { return }
        SBPokalWindow.shared.show(competition)
    }
}
@MainActor
final class SBPokalWindow {
    static let shared = SBPokalWindow()
    func show(_ competition: SBPokalCompetition = .men) {
        guard !HSVFanCenter.shared.spoiler else { return }
        SBUnifiedWindow.shared.show(section: .games, mode: .all, leagueID: competition.rawValue)
    }
    func open(_ match: Match) { guard !HSVFanCenter.shared.spoiler else { return }; AppDelegate.openDFBPokalMatch(match) }
}
@MainActor
struct SBPokalView: View {
    @State private var competition: SBPokalCompetition
    @State private var round = -1
    @State private var hsvOnly = false
    @ObservedObject private var store = SBPokalStore.shared
    var embedded = false
    var query = ""
    var period: SBUnifiedPeriod = .all
    var day: Date? = nil
    var open: ((Match) -> Void)? = nil
    init(_ competition: SBPokalCompetition, embedded: Bool = false, query: String = "", period: SBUnifiedPeriod = .all, day: Date? = nil, open: ((Match) -> Void)? = nil) {
        _competition = State(initialValue: competition); self.embedded = embedded; self.query = query; self.period = period; self.day = day; self.open = open
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if !embedded { HStack {
                Text("DFB-Pokal").sbFont(24, weight: .semibold).foregroundStyle(Theme.accent)
                Spacer()
                Picker("Wettbewerb", selection: $competition) {
                    Text("Männer").tag(SBPokalCompetition.men); Text("Frauen").tag(SBPokalCompetition.women)
                }.pickerStyle(.segmented).frame(maxWidth: 260)
                Button("Aktualisieren") { Task { await store.refresh(competition) } }.disabled(store.loading.contains(competition))
            }
            }
            Text("Alle verfügbaren Runden – auch ohne HSV.").sbFont(14).foregroundStyle(.secondary)
            if store.loading.contains(competition) { ProgressView("Pokal-Daten prüfen …").controlSize(.small) }
            if let snapshot = store.snapshots[competition] { contents(snapshot) }
            else { Text("Noch keine Pokaldaten geladen. Fehlende Daten sind kein Beleg für ein HSV-Ausscheiden.").sbFont(16); Spacer() }
        }.padding(embedded ? 0 : 20)
        .onChange(of: period) { value in if embedded && value == .today { round = -1; hsvOnly = false } }
        .onChange(of: day) { _ in if embedded && period == .today { round = -1; hsvOnly = false } }
        .task(id: competition) {
            let selected = competition; round = -1; hsvOnly = false
            await store.refresh(selected)
            guard !Task.isCancelled, selected == competition else { return }
            if let snapshot = store.snapshots[selected] { round = embedded && period == .today ? -1 : SBPokalLogic.initialRound(snapshot.games, now: Date()) }
        }
    }
    private func contents(_ snapshot: SBPokalSnapshot) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Saison \(snapshot.season)/\(snapshot.season + 1) · " + (snapshot.fetchedAt.map { "Saisonbasis abgerufen: " + $0.formatted(date: .abbreviated, time: .standard) } ?? "Abrufstand nicht bestätigt")).sbFont(14).foregroundStyle(.secondary)
            if snapshot.stale { Text("Abruf fehlgeschlagen oder Daten nicht frisch bestätigt – gespeicherter Stand.").sbFont(14).foregroundStyle(.orange) }
            hsvStatus(snapshot)
            HStack {
                Picker("Runde", selection: $round) {
                    Text("Alle angelegten Runden").tag(-1)
                    ForEach(Array(Set(snapshot.games.map { $0.group?.groupOrderID ?? Int.min })).sorted(), id: \.self) { id in
                        Text(snapshot.games.first { ($0.group?.groupOrderID ?? Int.min) == id }.map(SBPokalLogic.roundName) ?? "Runde offen").tag(id)
                    }
                }.disabled(store.loading.contains(competition))
                Toggle("Nur HSV", isOn: $hsvOnly).toggleStyle(.checkbox)
            }
            let games = SBPokalLogic.games(snapshot.games, round: round, hsvOnly: hsvOnly, competition: competition)
            let matches = games.map { $0.asMatch(leagueID: competition.rawValue, stale: snapshot.stale) }
            let visible = Set(SBUnifiedLogic.filtered(matches, leagueID: nil, period: period, query: query, day: day).map(\.matchID))
            let displayed = games.filter { visible.contains($0.asMatch(leagueID: competition.rawValue, stale: snapshot.stale).matchID) }
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 14) {
                    if snapshot.games.isEmpty { Text("Die Quelle liefert noch keine nutzbaren Partien für diesen Wettbewerb. Kein Ausscheiden oder Turnierende daraus abgeleitet.").sbFont(16) }
                    else if displayed.isEmpty { Text("Keine Partien für diesen Filter. Der Wettbewerb bleibt unabhängig von der HSV-Teilnahme verfügbar.").sbFont(16) }
                    if round != -1 { roundTeams(displayed) }
                    ForEach(displayed, id: \.matchID) { game in gameRow(game, stale: snapshot.stale) }
                    Text("Nur von OpenLigaDB angelegte Partien und Runden. Spätere Auslosungen, Paarungen und Gewinner werden nicht erfunden. Keine Ligatabelle und keine Punkte-Simulation.").sbFont(14).foregroundStyle(.secondary)
                    Text("Quelle: OpenLigaDB · ODbL 1.0. Abruf-/Fehlerstatus oben; Phasenergebnisse und Quellenstand stehen in den Spieldetails.").sbFont(14).foregroundStyle(.secondary)
                }.frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }
    private func hsvStatus(_ snapshot: SBPokalSnapshot) -> some View {
        let own = snapshot.games.filter { competition.involves($0) }.sorted {
            if $0.group?.groupOrderID != $1.group?.groupOrderID { return ($0.group?.groupOrderID ?? 0) > ($1.group?.groupOrderID ?? 0) }
            return ($0.kickoff ?? .distantPast) > ($1.kickoff ?? .distantPast)
        }
        return Group {
            if let game = own.first {
                let result = SBPokalLogic.resolve(game)
                if let winner = result.winner {
                    let hsvID = OpenLigaIdentity.same(game.team1.teamName, competition.hsvName) ? game.team1.teamId : game.team2.teamId
                    Text(winner == hsvID ? "HSV: Weiterkommen in \(SBPokalLogic.roundName(game)) gemeldet." : "HSV: Ausscheiden in \(SBPokalLogic.roundName(game)) gemeldet. Alle weiteren Runden bleiben sichtbar.").sbFont(16, weight: .semibold)
                } else { Text("HSV · \(SBPokalLogic.roundName(game)): " + (game.matchIsFinished ? "Entscheidung nicht eindeutig belegt." : "Partie angelegt; Weiterkommen offen.")).sbFont(16) }
            } else { Text("Keine HSV-Partie im verfügbaren Datensatz. Daraus wird kein Ausscheiden abgeleitet.").sbFont(14).foregroundStyle(.secondary) }
        }
    }
    private func roundTeams(_ games: [OLGame]) -> some View {
        let teams = Set(games.flatMap { [$0.team1.teamName, $0.team2.teamName] }).sorted()
        let winners = Set(games.compactMap { game -> String? in
            guard let id = SBPokalLogic.resolve(game).winner else { return nil }
            return id == game.team1.teamId ? game.team1.teamName : game.team2.teamName
        }).sorted()
        return DisclosureGroup("Teams dieser Auswahl (\(teams.count)) · gemeldete Rundensieger (\(winners.count))") {
            VStack(alignment: .leading, spacing: 7) {
                Text("Angesetzt: " + teams.joined(separator: ", ")).sbFont(14)
                Text(winners.isEmpty ? "Noch keine eindeutigen Rundensieger gemeldet." : "Rundensieger: " + winners.joined(separator: ", ")).sbFont(14)
                Text("Keine vollständige Liste aller noch im Turnier befindlichen Teams, wenn Partien oder Runden in der Quelle fehlen.").sbFont(14).foregroundStyle(.secondary)
            }
        }
    }
    private func gameRow(_ game: OLGame, stale: Bool) -> some View {
        let match = game.asMatch(leagueID: competition.rawValue, stale: stale)
        let result = SBPokalLogic.resolve(game)
        return VStack(alignment: .leading, spacing: 6) {
            BoardMatchRow(match: match, open: open)
            if let winner = result.winner {
                Text("Weiterkommen gemeldet: " + (winner == game.team1.teamId ? game.team1.teamName : game.team2.teamName)).sbFont(14).foregroundStyle(.secondary)
            } else if let problem = result.problem { Text(problem).sbFont(14).foregroundStyle(.orange) }
        }
    }
}
