import AppKit
import SwiftUI

enum BuildIdentity {
    static var label: String {
        let info = Bundle.main.infoDictionary ?? [:]
        guard let fingerprint = info["StatBarSourceFingerprint"] as? String,
              let built = info["StatBarBuiltAt"] as? String else { return "Entwicklungsstart / Build nicht gekennzeichnet" }
        return "Einheitliche Oberfläche · \(fingerprint.prefix(12)) · \(built)"
    }
}
@MainActor
final class TablesWindow {
    static let shared = TablesWindow()
    var isVisible: Bool { SBUnifiedWindow.shared.isVisible }
    func show(leagueID: String = "ger.1") { SBUnifiedWindow.shared.show(section: .tables, leagueID: leagueID) }
    func setPinned(_ pinned: Bool) { SBUnifiedWindow.shared.setPinned(pinned) }
}
private struct LeagueTablesWindowView: View {
    @State private var leagueID: String
    @AppStorage("StatBar.TablesStayInFront.v2") private var pinned = false
    init(initialLeague: String) { _leagueID = State(initialValue: initialLeague) }
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Tabellen").sbFont(22, weight: .semibold)
                Picker("Liga", selection: $leagueID) {
                    ForEach(LeagueCatalog.all.filter { !SBPokalLogic.isCup($0.id) }) { league in Text(league.displayName).tag(league.id) }
                }.labelsHidden().frame(width: 190)
                Spacer()
                Toggle("Im Vordergrund", isOn: $pinned).toggleStyle(.checkbox)
            }
            MatchdayTablePane(leagueID: leagueID, scrollKey: "window|\(leagueID)", inWindow: true)
                .id(leagueID)
            Text(BuildIdentity.label).sbFont(14).foregroundStyle(.secondary).textSelection(.enabled)
        }
        .padding(16)
        .onChange(of: pinned) { TablesWindow.shared.setPinned($0) }
        .task(id: leagueID) {
            while !Task.isCancelled {
                if TablesWindow.shared.isVisible { await LiveLeagueTables.shared.refresh(leagueID: leagueID) }
                do { try await Task.sleep(for: .seconds(60)) } catch { break }
            }
        }
    }
}
