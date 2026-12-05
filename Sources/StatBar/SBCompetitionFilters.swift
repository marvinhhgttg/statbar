import AppKit
import Combine
import SwiftUI

@MainActor
final class SBCompetitionFilters: ObservableObject {
    static let shared = SBCompetitionFilters()
    private let defaults: UserDefaults
    static let key = "StatBar.Pins.CompetitionView.v1"
    @Published var pinLeagueID: String? { didSet { if let pinLeagueID { defaults.set(pinLeagueID, forKey: Self.key) } else { defaults.removeObject(forKey: Self.key) } } }
    @Published private(set) var revision = 0
    init(defaults: UserDefaults = .standard) { self.defaults = defaults; pinLeagueID = defaults.string(forKey: Self.key) }
    func sanitizePinScope(_ valid: Set<String>) { if let pinLeagueID, !valid.contains(pinLeagueID) { self.pinLeagueID = nil } }
    func setEnabled(_ id: String, on: Bool) {
        let prefs = UserPreferencesManager.shared, supported = Set(LeagueCatalog.all.map(\.id))
        let before = prefs.enabledLeagues
        let after = SBCompetitionFilterLogic.changedEnabled(before, id: id, on: on, supported: supported)
        guard before != after else { return }
        prefs.enabledLeagues = after; revision += 1
        MatchBoard.shared.objectWillChange.send()
        NotificationCenter.default.post(name: MatchBoard.settingsDidChange, object: nil)
        MatchBoard.shared.refresh()
    }
}
@MainActor
private struct SBCompetitionChip: View {
    let title: String
    let selected: Bool
    var compact = false
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            Text(title).sbFont(compact ? 14 : 16, weight: selected ? .semibold : .regular)
                .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, minHeight: 25).padding(.horizontal, 9).padding(.vertical, 5)
                .foregroundStyle(selected ? Theme.accent : Color.primary)
                .background(selected ? Theme.accent.opacity(0.16) : Color.secondary.opacity(0.08), in: RoundedRectangle(cornerRadius: 8))
                .overlay(RoundedRectangle(cornerRadius: 8).stroke(selected ? Theme.accent : Color.secondary.opacity(0.25), lineWidth: 1))
                .contentShape(RoundedRectangle(cornerRadius: 8))
        }.buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}
@MainActor
struct SBPinCompetitionFilter: View {
    let pins: [PinnedGame]
    var compact = false
    @ObservedObject private var filters = SBCompetitionFilters.shared
    init(pins: [PinnedGame], compact: Bool = false) { self.pins = pins; self.compact = compact }
    private var options: [LeagueDefinition] {
        let known = LeagueCatalog.all, ids = Set(known.map(\.id))
        let extra = Set(pins.map { $0.match.league }).subtracting(ids).sorted().map { LeagueDefinition(id: $0, sport: .soccer, displayName: $0) }
        return known + extra
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            Text("Pins filtern · nur Anzeige").sbFont(14).foregroundStyle(.secondary)
            LazyVGrid(columns: [GridItem(.adaptive(minimum: compact ? 105 : 125), spacing: 7)], alignment: .leading, spacing: 7) {
                SBCompetitionChip(title: "Alle (\(pins.count))", selected: filters.pinLeagueID == nil, compact: compact) { filters.pinLeagueID = nil }
                ForEach(options) { league in
                    SBCompetitionChip(title: "\(SBCompetitionFilterLogic.shortName(league.id, fallback: league.displayName)) (\(SBCompetitionFilterLogic.count(pins, leagueID: league.id)))", selected: filters.pinLeagueID == league.id, compact: compact) { filters.pinLeagueID = league.id }
                        .help(league.displayName + (UserPreferencesManager.shared.enabledLeagues.contains(league.id) ? "" : " · Abruf pausiert; gespeicherte Pins bleiben sichtbar"))
                }
            }
            if let id = filters.pinLeagueID, UserPreferencesManager.shared.enabledLeagues.contains(id) {
                Button("Spiele dieses Wettbewerbs öffnen …") { AppDelegate.browseCompetitionQuickly(id) }.sbFont(14)
            }
        }
        .onAppear { filters.sanitizePinScope(Set(options.map(\.id))) }
        .onChange(of: options.map(\.id)) { filters.sanitizePinScope(Set($0)) }
    }
}
@MainActor
struct SBCompetitionQuickSelection: View {
    var selectedID: String? = nil
    var browsing = false
    var select: ((String?) -> Void)? = nil
    @ObservedObject private var filters = SBCompetitionFilters.shared
    init(selectedID: String? = nil, browsing: Bool = false, select: ((String?) -> Void)? = nil) {
        self.selectedID = selectedID; self.browsing = browsing; self.select = select
    }
    private var leagues: [LeagueDefinition] { UserPreferencesManager.shared.activeLeagues }
    private func choose(_ id: String?) { if let select { select(id) } else { AppDelegate.browseCompetitionQuickly(id) } }
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("Wettbewerb öffnen").sbFont(16, weight: .semibold)
                Spacer()
                Menu("Abrufe …") {
                    Text("Datenabrufe aktivieren / pausieren")
                    ForEach(LeagueCatalog.all) { league in
                        Toggle(league.displayName, isOn: Binding(get: { UserPreferencesManager.shared.enabledLeagues.contains(league.id) }, set: { filters.setEnabled(league.id, on: $0) }))
                            .disabled(UserPreferencesManager.shared.enabledLeagues.count == 1 && UserPreferencesManager.shared.enabledLeagues.contains(league.id))
                    }
                    Divider()
                    Text("Mindestens ein Wettbewerb bleibt aktiv. Pins werden nicht gelöscht.")
                }.fixedSize().help("Ändert die abgefragten Wettbewerbe; nicht nur den Anzeigefilter")
            }
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 110), spacing: 7)], alignment: .leading, spacing: 7) {
                SBCompetitionChip(title: "Alle", selected: browsing && selectedID == nil) { choose(nil) }
                ForEach(leagues) { league in
                    SBCompetitionChip(title: SBCompetitionFilterLogic.shortName(league.id, fallback: league.displayName), selected: browsing && selectedID == league.id) { choose(league.id) }.help(league.displayName)
                }
            }
        }
    }
}
