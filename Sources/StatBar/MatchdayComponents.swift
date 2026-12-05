import SwiftUI

struct MatchdayMetric: View {
    let title: String
    let value: String
    let caption: String
    var tone: Color = .primary
    @Environment(\.sbPopupOpacity) private var surfaceOpacity
    @ScaledMetric(relativeTo: .title) private var valueSize: CGFloat = 30
    init(title: String, value: String, caption: String, tone: Color = .primary) {
        self.title = title; self.value = value; self.caption = caption; self.tone = tone
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            Text(title).sbFont(14, weight: .medium).foregroundStyle(.secondary)
            Text(value).font(.system(size: valueSize, weight: .bold, design: .default)).monospacedDigit()
                .foregroundStyle(tone).lineLimit(1).minimumScaleFactor(0.75)
            Text(caption).sbFont(14).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, minHeight: 100, alignment: .topLeading).padding(16)
        .background(Theme.surface.opacity(surfaceOpacity), in: RoundedRectangle(cornerRadius: Theme.Radius.card, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: Theme.Radius.card, style: .continuous).strokeBorder(Theme.hairline))
        .accessibilityElement(children: .ignore).accessibilityLabel("\(title), \(value), \(caption)")
    }
}

struct MatchdayStatus: View {
    let message: String
    var busy = false
    var body: some View {
        HStack(alignment: .top, spacing: 9) {
            if busy { ProgressView().controlSize(.small).padding(.top, 2) }
            else { Image(systemName: "info.circle").foregroundStyle(.secondary).padding(.top, 2) }
            Text(message).sbFont(16).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true).textSelection(.enabled)
            Spacer(minLength: 0)
        }.padding(11).frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.inset, in: RoundedRectangle(cornerRadius: 10)).accessibilityElement(children: .combine)
    }
}

@MainActor
struct MatchdayScoreCard: View {
    let match: Match
    var selected = false
    var largeText = false
    var flashing = false
    var followedName: String? = nil
    @Environment(\.sbPopupOpacity) private var surfaceOpacity
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    init(match: Match, selected: Bool = false, largeText: Bool = false, flashing: Bool = false, followedName: String? = nil) {
        self.match = match; self.selected = selected; self.largeText = largeText; self.flashing = flashing; self.followedName = followedName
    }
    var body: some View {
        VStack(spacing: 10) {
            HStack(spacing: 6) {
                Text(MatchdayPresentation.state(match)).sbFont(14, weight: .medium).foregroundStyle(.secondary)
                if let kickoff = match.kickoff, match.isFinal || match.hasUnconfirmedStatus {
                    Text(kickoff.formatted(date: .abbreviated, time: .omitted)).sbFont(14).foregroundStyle(.secondary).lineLimit(1)
                }
                Spacer(minLength: 4)
                if selected { Label("Auswahl", systemImage: "checkmark.circle.fill").sbFont(14, weight: .semibold).foregroundStyle(Color.accentColor) }
            }
            HStack(alignment: .center, spacing: 10) {
                team(home: true).frame(maxWidth: .infinity)
                Text(MatchdayPresentation.score(match)).font(Theme.score(largeText ? 30 : (selected ? 27 : 23)))
                    .monospacedDigit().lineLimit(1).minimumScaleFactor(0.8).frame(minWidth: 75)
                team(home: false).frame(maxWidth: .infinity)
            }
            if flashing && selected { Label("Stand aktualisiert", systemImage: "arrow.clockwise").sbFont(14).foregroundStyle(.green) }
            if !match.detail.isEmpty && selected {
                Text(match.detail).sbFont(14).foregroundStyle(.secondary).lineLimit(2).frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .padding(12)
        .background(flashing && selected ? Color.green.opacity(0.10 * surfaceOpacity) : (selected ? Theme.rowFillSelected.opacity(surfaceOpacity) : Theme.surface.opacity(surfaceOpacity)), in: RoundedRectangle(cornerRadius: Theme.Radius.row, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: Theme.Radius.row, style: .continuous).strokeBorder(selected ? Color.accentColor.opacity(0.35) : Theme.hairline))
        .contentShape(RoundedRectangle(cornerRadius: Theme.Radius.row))
        .animation(reduceMotion ? nil : .easeOut(duration: 0.2), value: flashing)
    }
    private func team(home: Bool) -> some View {
        let name = home ? match.homeTeam : match.awayTeam
        let logo = home ? match.homeLogo : match.awayLogo
        return VStack(spacing: 6) {
            LogoView(teamID: name, sport: match.sport, league: match.league, label: name, size: selected ? 28 : 22, overrideURL: logo)
            Text(name).font(.system(size: largeText ? 13 : 12, weight: .semibold))
                .foregroundStyle((followedName.map { OpenLigaIdentity.same($0, name) } ?? false) ? Color.accentColor : Color.primary)
                .lineLimit(2).multilineTextAlignment(.center).frame(maxWidth: .infinity, minHeight: largeText ? 34 : 29, alignment: .top)
        }.accessibilityElement(children: .combine)
    }
}

@MainActor
struct MatchdayHSVOverview: View {
    let report: HSVAnalysisReport
    private var hsv: HSVTableTeam? { report.input.table.first { OpenLigaIdentity.same($0.name, "Hamburger SV") } }
    private var gap: Int? { hsv.flatMap { team in report.input.table.first { $0.rank == 16 }.map { team.points - $0.points } } }
    private var change: Int? { report.supplement?.comparison.map { $0.newGap16 - $0.oldGap16 } }
    var body: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 165), spacing: 12)], alignment: .leading, spacing: 12) {
            MatchdayMetric(title: "HSV-Punkte", value: hsv.map { String($0.points) } ?? "–", caption: hsv.map { "Aus \($0.played) Spielen" } ?? "Kein Tabellenwert")
            MatchdayMetric(title: "Tabellenplatz", value: hsv.map { String($0.rank) } ?? "–", caption: "Gemeldeter Quellenstand")
            MatchdayMetric(title: "Abstand zu Platz 16", value: MatchdayPresentation.signed(gap), caption: "Plus = Vorsprung · Minus = Rückstand", tone: color(gap))
            MatchdayMetric(title: "Veränderung Δ16", value: MatchdayPresentation.signed(change), caption: change == nil ? "Kein Vergleichsstand" : "Seit dem vorherigen Check", tone: color(change))
        }
    }
    private func color(_ value: Int?) -> Color { guard let value, value != 0 else { return .primary }; return value > 0 ? .green : .red }
}

@MainActor
struct MatchdayHSVToolbar: View {
    @ObservedObject private var manager = HSVAnalysisManager.shared
    @Binding var settingsShown: Bool
    init(settingsShown: Binding<Bool>) { self._settingsShown = settingsShown }
    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 14) { branding; Spacer(minLength: 12); actions }
            VStack(alignment: .leading, spacing: 12) { branding; HStack { actions; Spacer(minLength: 0) } }
        }
    }
    private var branding: some View {
        HStack(spacing: 12) {
            AppLogoView(size: 36)
            VStack(alignment: .leading, spacing: 3) {
                Text("HSV-Spieltagscheck").sbFont(25, weight: .bold)
                Text("Dein Spieltag. Deine Szenarien.").sbFont(16).foregroundStyle(.secondary)
            }
        }.fixedSize(horizontal: true, vertical: false)
    }
    private var actions: some View {
        HStack(spacing: 10) {
            Button("Simulation …") { HSVSimulationWindow.shared.show() }.buttonStyle(SBButtonStyle())
            Button { settingsShown.toggle() } label: { Label("Ollama & Automatik", systemImage: "slider.horizontal.3") }.buttonStyle(SBButtonStyle())
            if manager.busy { Button("Abbrechen") { manager.cancel() }.buttonStyle(SBButtonStyle()) }
            Button { manager.request() } label: { Label("Jetzt analysieren", systemImage: "arrow.clockwise") }
                .buttonStyle(SBButtonStyle(prominent: true)).disabled(manager.busy || manager.modelsLoading)
        }.fixedSize(horizontal: true, vertical: false)
    }
}
