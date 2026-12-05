import SwiftUI

@MainActor
struct SBHSVOutcomeWorkspace: View {
    let data: HSVFanData
    let result: HSVFanJoint
    let proof: SBMatchdayProof
    let boundary: Int
    let goal: HSVFanGoal
    @ObservedObject private var center = HSVFanCenter.shared
    @State private var basis = false
    @State private var narrowPane = 0
    @State private var detailID: Int?
    private var games: [HSVFixture] { SBHSVWorkspaceLogic.games(data, round: result.round) }
    var body: some View {
        if center.spoiler {
            Label("Spoilerschutz aktiv", systemImage: "eye.slash").sbFont(16)
        } else if let rows = try? SBHSVWorkspaceLogic.rows(data, result: result, boundary: boundary, goal: goal) {
            VStack(alignment: .leading, spacing: 9) {
                summary
                legend
                ViewThatFits(in: .horizontal) {
                    HStack(alignment: .top, spacing: SBHSVWorkspaceLogic.paneSpacing) {
                        gamePane(scroll: true).frame(minWidth: SBHSVWorkspaceLogic.gameMinimumWidth, maxWidth: .infinity)
                        tablePane(rows).frame(width: SBHSVWorkspaceLogic.tableWidth)
                    }.frame(minWidth: SBHSVWorkspaceLogic.wideMinimumWidth)
                    VStack(alignment: .leading, spacing: 8) {
                        Picker("Ansicht", selection: $narrowPane) {
                            Text("Spiele").tag(0)
                            Text("Tabelle").tag(1)
                        }.pickerStyle(.segmented)
                        if narrowPane == 0 { gamePane(scroll: false) } else { tablePane(rows) }
                    }
                }
                Text("\(result.count) Kombinationen · \(result.equivalents) optimale Pakete · gezeigtes Paket = ein Beispiel")
                    .sbFont(14).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
        } else {
            Label("Tabelle und Berechnung passen noch nicht zusammen. Bitte aktualisieren.", systemImage: "exclamationmark.triangle")
                .sbFont(14).foregroundStyle(.orange)
        }
    }
    private var summary: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text("Bestfall: HSV \(proof.best.points) Pkt. · Punkterang \(proof.best.rankText)")
                .sbFont(18, weight: .semibold).foregroundStyle(Theme.accent).fixedSize(horizontal: false, vertical: true)
            Text("Δ\(boundary): Basis \(HSVFanMath.signed(proof.current.gap)) → im Beispiel \(HSVFanMath.signed(proof.best.gap))")
                .sbFont(14, weight: .semibold).fixedSize(horizontal: false, vertical: true)
        }
    }
    private var legend: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text("1 Heim · X Remis · 2 Auswärts | Werte: HSV-Punkte / Δ\(boundary)")
            Text("Grün günstig · Orange Nebenziel schlechter · Rot Hauptziel schlechter · Blau im Beispiel")
            Text("* Zwischenstand gemeldet; laufender Spielstatus unbestätigt.")
        }.sbFont(14).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
    }
    private func gamePane(scroll: Bool) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Spiele · Spieltag \(result.round) · \(games.count) Partien").sbFont(16, weight: .semibold)
            if scroll {
                ScrollView(.vertical, showsIndicators: true) { gameList.padding(.trailing, 4) }.frame(height: SBHSVWorkspaceLogic.gameViewportHeight)
            } else { gameList }
        }.frame(maxWidth: .infinity, alignment: .topLeading)
    }
    private var gameList: some View {
        VStack(alignment: .leading, spacing: 6) {
            ForEach(games) { game in
                VStack(alignment: .leading, spacing: 5) {
                    HStack(alignment: .top, spacing: 7) {
                        if data.involves(game) { Text("HSV").sbFont(14, weight: .bold).foregroundStyle(Theme.accent) }
                        Text(game.home + " – " + game.away).sbFont(15, weight: .semibold).fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: 0)
                        VStack(alignment: .trailing, spacing: 1) {
                            Text(SBHSVCompactPresentation.score(game)).sbFont(16, weight: .semibold).monospacedDigit()
                            Text(SBHSVCompactPresentation.status(game, now: Date())).sbFont(14).foregroundStyle(.secondary)
                        }.fixedSize(horizontal: true, vertical: false)
                        if proof.reasons.contains(where: { $0.id == game.id }) {
                            Button { detailID = detailID == game.id ? nil : game.id } label: {
                                Label("Rechendetails", systemImage: detailID == game.id ? "chevron.up.circle" : "info.circle").labelStyle(.iconOnly)
                            }.buttonStyle(.borderless).help("Vollständige Rechendetails dieser Partie")
                        }
                    }
                    if let reason = proof.reasons.first(where: { $0.id == game.id }) {
                        if reason.neutral {
                            Text("Für das Ziel gleichwertig · Beispiel: " + SBHSVCompactPresentation.code(reason.chosen))
                                .sbFont(14).foregroundStyle(.secondary)
                        } else {
                            ViewThatFits(in: .horizontal) {
                                HStack(spacing: 4) { outcomeCells(reason) }
                                VStack(alignment: .leading, spacing: 4) { outcomeCells(reason) }
                            }
                        }
                        if detailID == game.id { details(reason) }
                    }
                }
                .padding(8).frame(maxWidth: .infinity, alignment: .leading)
                .background(data.involves(game) ? Theme.accent.opacity(0.08) : Color.primary.opacity(0.035), in: RoundedRectangle(cornerRadius: 8))
                .overlay(RoundedRectangle(cornerRadius: 8).stroke(data.involves(game) ? Theme.accent.opacity(0.45) : Color.primary.opacity(0.10), lineWidth: 1))
            }
        }.frame(maxWidth: .infinity, alignment: .leading)
    }
    @ViewBuilder private func outcomeCells(_ reason: SBMatchdayReason) -> some View {
        ForEach(reason.alternatives) { item in outcomeCell(item, reason: reason) }
    }
    private func outcomeCell(_ item: SBOutcomeComparison, reason: SBMatchdayReason) -> some View {
        let tone = SBHSVWorkspaceLogic.tone(item.metric, best: proof.best, goal: goal, neutral: reason.neutral)
        let selected = item.outcome == reason.chosen
        let description = SBMatchdayLogic.outcome(reason.fixture, item.outcome)
            + ": HSV \(item.metric.points) Punkte, Abstand zu Platz \(boundary) \(HSVFanMath.signed(item.metric.gap)), Punkterang \(item.metric.rankText). "
            + (selected ? "Im Tabellenbeispiel. " : "") + "Nur diese Partie verändert; Rest des Pakets unverändert."
        return HStack(spacing: 4) {
            Text(SBHSVCompactPresentation.code(item.outcome)).fontWeight(.semibold)
            Image(systemName: tone.symbol).foregroundStyle(tone.color)
            Text("\(item.metric.points) / \(HSVFanMath.signed(item.metric.gap))").monospacedDigit()
        }.sbFont(14).fixedSize(horizontal: true, vertical: false)
        .padding(.vertical, 6).padding(.horizontal, 6).frame(maxWidth: .infinity)
        .background(tone.color.opacity(0.10), in: RoundedRectangle(cornerRadius: 6))
        .overlay(RoundedRectangle(cornerRadius: 6).stroke(selected ? Theme.accent : tone.color.opacity(0.20), lineWidth: selected ? 2 : 1))
        .help(description).accessibilityElement(children: .ignore).accessibilityLabel(description)
    }
    private func details(_ reason: SBMatchdayReason) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            ForEach(reason.alternatives) { item in
                Text("\(SBMatchdayLogic.outcome(reason.fixture, item.outcome)): HSV \(item.metric.points) Pkt. · Δ\(boundary) \(HSVFanMath.signed(item.metric.gap)) · Rang \(item.metric.rankText)")
            }
            Text("Nur diese Partie verändert; Rest des Pakets unverändert. Keine Ergebnisprognose.").foregroundStyle(.secondary)
        }.sbFont(14).fixedSize(horizontal: false, vertical: true).padding(.top, 3)
    }
    private func tablePane(_ rows: [SBHSVProjectedRow]) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(basis ? "Gemeldete Basis" : "Punktetabelle · Beispiel").sbFont(16, weight: .semibold)
            Picker("Tabellenbasis", selection: $basis) {
                Text("Basis").tag(true)
                Text("Beispiel").tag(false)
            }.pickerStyle(.segmented)
            tableCells(rank: basis ? "Pl." : "Rang", name: "Verein", a: basis ? "Sp." : "Bas.", b: basis ? "TD" : "Pkt.", c: basis ? "Pkt." : "Δ")
                .sbFont(14, weight: .semibold).foregroundStyle(.secondary)
            ScrollView(.vertical, showsIndicators: true) {
                VStack(spacing: 0) {
                    ForEach(basis ? rows.sorted { $0.sourceRank < $1.sourceRank } : rows) { row in tableRow(row) }
                }
            }.frame(height: SBHSVWorkspaceLogic.tableViewportHeight)
            Text(basis ? "Gemeldete Basis; kein bestätigter Live-Status." : "Punkte-Modell, keine Live-Tabelle.")
                .sbFont(14).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            Text("Orange Kante: Vergleichsplatz \(boundary)").sbFont(14).foregroundStyle(.orange)
                .help("Im Beispiel wird die ganze Punktgruppe markiert, deren Rangspanne den Vergleichsplatz enthält. Keine zukünftige Tordifferenz erfunden.")
        }.padding(9)
        .background(Color.primary.opacity(0.035), in: RoundedRectangle(cornerRadius: 9))
        .overlay(RoundedRectangle(cornerRadius: 9).stroke(Color.primary.opacity(0.12), lineWidth: 1))
    }
    private func tableRow(_ row: SBHSVProjectedRow) -> some View {
        let hsv = OpenLigaIdentity.same(row.name, data.league.hsvName)
        let comparison = basis ? row.sourceRank == boundary : row.includes(boundary)
        return tableCells(rank: basis ? String(row.sourceRank) : row.rankText, name: row.name,
            a: String(basis ? row.sourcePlayed : row.sourcePoints), b: basis ? HSVFanMath.signed(row.sourceGoalDifference) : String(row.points),
            c: basis ? String(row.sourcePoints) : HSVFanMath.signed(row.delta))
            .sbFont(14, weight: hsv ? .semibold : .regular).monospacedDigit()
            .padding(.vertical, 4).padding(.horizontal, 3)
            .background(hsv ? Theme.accent.opacity(0.15) : Color.clear)
            .overlay(alignment: .leading) { if comparison { Rectangle().fill(Color.orange).frame(width: 3) } }
            .overlay(alignment: .bottom) { Rectangle().fill(Color.primary.opacity(0.06)).frame(height: 0.5) }
    }
    private func tableCells(rank: String, name: String, a: String, b: String, c: String) -> some View {
        HStack(spacing: 5) {
            Text(rank).frame(width: 42, alignment: .leading)
            Text(name).lineLimit(1).truncationMode(.tail).frame(maxWidth: .infinity, alignment: .leading).help(name)
            Text(a).frame(width: 28, alignment: .trailing)
            Text(b).frame(width: 28, alignment: .trailing)
            Text(c).frame(width: 28, alignment: .trailing)
        }
    }
}

private extension SBHSVOutcomeTone {
    var color: Color {
        switch self { case .favorable: return .green; case .equivalent: return .secondary; case .secondaryLoss: return .orange; case .primaryLoss: return .red }
    }
    var symbol: String {
        switch self { case .favorable: return "checkmark.circle.fill"; case .equivalent: return "equal.circle"; case .secondaryLoss: return "minus.circle.fill"; case .primaryLoss: return "xmark.circle.fill" }
    }
}
