import Foundation
import AppKit
import SwiftUI

enum SBMenuGroup: String, CaseIterable, Sendable {
    case overview = "Übersicht", analysis = "Analysen", actions = "Aktionen", app = "App"
}
enum SBCommand: String, CaseIterable, Identifiable, Sendable {
    case home, games, tables, check, simulation, conference, mail, refresh, spoiler, settings, quit
    var id: String { rawValue }
    var group: SBMenuGroup {
        switch self {
        case .home, .games, .tables: return .overview
        case .check, .simulation, .conference: return .analysis
        case .mail, .refresh, .spoiler: return .actions
        case .settings, .quit: return .app
        }
    }
    var title: String {
        switch self {
        case .home: return "Mein HSV"
        case .games: return "Spiele"
        case .tables: return "Tabellen"
        case .check: return "Ausführliche Spieltagsanalyse …"
        case .simulation: return "Selbst durchspielen …"
        case .conference: return "Konferenz & angeheftete Spiele …"
        case .mail: return "Angezeigten Bericht mailen …"
        case .refresh: return "Daten aktualisieren"
        case .spoiler: return "Spoilerschutz"
        case .settings: return "Einstellungen …"
        case .quit: return "StatBar beenden"
        }
    }
    var symbol: String {
        switch self {
        case .home: return "house.fill"
        case .games: return "sportscourt"
        case .tables: return "tablecells"
        case .check: return "doc.text.magnifyingglass"
        case .simulation: return "slider.horizontal.3"
        case .conference: return "square.grid.2x2"
        case .mail: return "envelope"
        case .refresh: return "arrow.clockwise"
        case .spoiler: return "eye.slash"
        case .settings: return "gearshape"
        case .quit: return "power"
        }
    }
}
@MainActor
enum SBCommandRouter {
    static func enabled(_ command: SBCommand) -> Bool {
        let spoiler = HSVFanCenter.shared.spoiler
        if [.games, .tables, .simulation, .conference, .mail].contains(command) && spoiler { return false }
        if command == .mail { return HSVAnalysisManager.shared.report != nil && !HSVGMService.shared.busy }
        if command == .refresh { return !HSVFanCenter.shared.loading }
        return true
    }
    static func perform(_ command: SBCommand, league: HSVSimLeague? = nil) {
        guard enabled(command) else { return }
        AppDelegate.performInterfaceCommand(command, league: league)
    }
}
@MainActor
struct SBMainMenu: View {
    @ObservedObject private var center = HSVFanCenter.shared
    @ObservedObject private var reports = HSVAnalysisManager.shared
    @ObservedObject private var mail = HSVGMService.shared
    var body: some View {
        ForEach(SBMenuGroup.allCases, id: \.self) { group in
            Section(group.rawValue) {
                ForEach(SBCommand.allCases.filter { $0.group == group && $0 != .conference }) { command in
                    Button { SBCommandRouter.perform(command) } label: {
                        Label(command == .spoiler && center.spoiler ? "Spoilerschutz beenden" : command.title,
                              systemImage: command == .spoiler && center.spoiler ? "eye" : command.symbol)
                    }.disabled(!SBCommandRouter.enabled(command))
                }
            }
        }
    }
}
@MainActor
struct SBQuickActions: View {
    @ObservedObject private var center = HSVFanCenter.shared
    @ObservedObject private var reports = HSVAnalysisManager.shared
    @ObservedObject private var mail = HSVGMService.shared
    private let actions: [SBCommand] = [.check, .simulation, .tables, .games, .mail, .refresh]
    private func title(_ command: SBCommand) -> String {
        switch command {
        case .check: return "KI-Check"
        case .simulation: return "Simulation"
        case .tables: return "Tabellen"
        case .games: return "Spiele"
        case .mail: return "Mailvorschau"
        case .refresh: return "Neu laden"
        default: return command.title
        }
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label("Schnellzugriff", systemImage: "square.grid.2x2.fill").sbFont(17, weight: .semibold).foregroundStyle(Theme.accent)
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 110), spacing: 10)], alignment: .leading, spacing: 10) {
                ForEach(actions) { command in
                    Button { SBCommandRouter.perform(command) } label: {
                        VStack(alignment: .leading, spacing: 7) {
                            Image(systemName: command.symbol).sbFont(20, weight: .semibold)
                            Text(title(command)).sbFont(16, weight: .semibold).fixedSize(horizontal: false, vertical: true)
                        }.frame(maxWidth: .infinity, minHeight: 55, alignment: .leading)
                    }.disabled(!SBCommandRouter.enabled(command))
                        .help(command == .mail && reports.report == nil ? "Zuerst einen Spieltagscheck erstellen oder einen gespeicherten Bericht öffnen." : command.title)
                }
            }
        }
    }
}
