import SwiftUI

@MainActor
struct SBPinChronologyControls: View {
    let pins: [PinnedGame]
    @Binding var selection: String
    let compact: Bool
    init(pins: [PinnedGame], selection: Binding<String>, compact: Bool) {
        self.pins = pins; _selection = selection; self.compact = compact
    }
    private var options: [LeagueDefinition] {
        let known = LeagueCatalog.all, knownIDs = Set(known.map(\.id))
        let extra = Set(pins.map { $0.match.league }).subtracting(knownIDs).sorted().map {
            LeagueDefinition(id: $0, sport: .soccer, displayName: $0)
        }
        return known + extra
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Anstoß aufsteigend · Termine offen zuletzt").sbFont(14).foregroundStyle(.secondary)
            LazyVGrid(columns: [GridItem(.adaptive(minimum: compact ? 105 : 125), spacing: 7)], alignment: .leading, spacing: 7) {
                chip("Alle (\(pins.count))", id: "", full: "Alle angehefteten Spiele")
                ForEach(options) { league in
                    let count = pins.filter { $0.match.league == league.id }.count
                    chip("\(SBPinChronology.label(league.id, fallback: league.displayName)) (\(count))", id: league.id,
                        full: league.displayName + (UserPreferencesManager.shared.enabledLeagues.contains(league.id) ? "" : " · Abruf pausiert; gespeicherte Pins bleiben erhalten"))
                }
            }
        }
        .onAppear { sanitize() }
        .onChange(of: options.map(\.id)) { _ in sanitize() }
    }
    private func sanitize() {
        if !selection.isEmpty && !options.contains(where: { $0.id == selection }) { selection = "" }
    }
    private func chip(_ text: String, id: String, full: String) -> some View {
        Button { selection = id } label: {
            Text(text).sbFont(compact ? 14 : 16, weight: selection == id ? .semibold : .regular)
                .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, minHeight: 25).padding(.horizontal, 9).padding(.vertical, 5)
                .foregroundStyle(selection == id ? Theme.accent : Color.primary)
                .background(selection == id ? Theme.accent.opacity(0.16) : Color.secondary.opacity(0.08), in: RoundedRectangle(cornerRadius: 8))
                .overlay(RoundedRectangle(cornerRadius: 8).stroke(selection == id ? Theme.accent : Color.secondary.opacity(0.25), lineWidth: 1))
        }.buttonStyle(.plain).help(full)
        .accessibilityAddTraits(selection == id ? .isSelected : [])
    }
}
