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
    private var games: [HSVFixture] { SBHSVWorkspaceLogic.games(data, round: result.round) }
    var body: some View {
        if center.spoiler {
            Label("Spoilerschutz aktiv", systemImage: "eye.slash").sbFont(16)
        } else if let rows = try? SBHSVWorkspaceLogic.rows(data, result: result, boundary: boundary, goal: goal) {
            VStack(alignment: .leading, spacing: 14) {
                summary
                legend
                ViewThatFits(in: .horizontal) {
                    HStack(alignment: .top, spacing: 16) {
                        gamePane(scroll: true).frame(minWidth: 480, maxWidth: .infinity)
                        tablePane(rows).frame(width: 460)
                    }.frame(minWidth: SBHSVWorkspaceLogic.wideMinimumWidth)
                    VStack(alignment: .leading, spacing: 16) {
                        gamePane(scroll: false)
                        tablePane(rows)
                    }
                }
                Text("\(result.count) Kombinationen geprüft · \(result.equivalents) gleichwertige optimale Pakete. Angezeigt wird ein konkretes Beispiel, keine Prognose.")
                    .sbFont(14).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
        } else {
            Label("Tabelle und Berechnung passen noch nicht zusammen. Bitte aktualisieren.", systemImage: "exclamationmark.triangle")
                .sbFont(14).foregroundStyle(.orange)
        }
    }
    private var summary: some View {
        VStack(alignment: .leading, spacing: 7) {
            Text("HSV \(proof.best.points) Punkte · Punkterang \(proof.best.rankText)")
                .sbFont(22, weight: .semibold).foregroundStyle(Theme.accent).fixedSize(horizontal: false, vertical: true)
            Text("Abstand zu Platz \(boundary): jetzt \(HSVFanMath.signed(proof.current.gap)) → im Paket \(HSVFanMath.signed(proof.best.gap))")
                .sbFont(16, weight: .semibold).fixedSize(horizontal: false, vertical: true)
            Text(goal == .safety
                ? "Zuerst größtmöglicher Abstand zum Vergleichsplatz, danach Punkterang und HSV-Punkte."
                : "Zuerst bestmöglicher Punkterang, danach Abstand zum Vergleichsplatz und HSV-Punkte.")
                .sbFont(14).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        }
    }
    private var legend: some View {
        VStack(alignment: .leading, spacing: 5) {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 165), alignment: .leading)], alignment: .leading, spacing: 6) {
                legendItem("Optimal / gleich gut", "checkmark.circle.fill", .green)
                legendItem("Nebenkriterium schlechter", "minus.circle.fill", .orange)
                legendItem("Hauptziel schlechter", "xmark.circle.fill", .red)
                legendItem("Alle Ausgänge gleichwertig", "equal.circle", .secondary)
            }
            Text("Vergleiche je Partie: Nur dieses Ergebnis wird geändert; der Rest des Pakets bleibt gleich. Blauer Rahmen = Ergebnis im Tabellenbeispiel.")
                .sbFont(14).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        }
    }
    private func legendItem(_ text: String, _ symbol: String, _ color: Color) -> some View {
        Label(text, systemImage: symbol).sbFont(14).foregroundStyle(color)
    }
    private func gamePane(scroll: Bool) -> some View {
        VStack(alignment: .leading, spacing: 9) {
            Text("Spiele · Spieltag \(result.round) · \(games.count) Partien").sbFont(17, weight: .semibold)
            if scroll {
                ScrollView(.vertical, showsIndicators: true) { gameList.padding(.trailing, 6) }
                    .frame(height: max(540, CGFloat(data.league.teamCount) * 29 + 160))
            } else { gameList }
        }.frame(maxWidth: .infinity, alignment: .topLeading)
    }
    private var gameList: some View {
        VStack(alignment: .leading, spacing: 10) {
            ForEach(games) { game in
                VStack(alignment: .leading, spacing: 8) {
                    HStack(alignment: .top, spacing: 8) {
                        if data.involves(game) { Text("HSV").sbFont(14, weight: .bold).foregroundStyle(Theme.accent) }
                        Text(game.home + " – " + game.away).sbFont(16, weight: .semibold).fixedSize(horizontal: false, vertical: true)
                    }
                    if let reason = proof.reasons.first(where: { $0.id == game.id }) {
                        if reason.neutral {
                            Label("Im Punkte-Modell für das HSV-Ziel gleichwertig", systemImage: "equal.circle")
                                .sbFont(14).foregroundStyle(.secondary)
                            Text("Tabellenbeispiel: " + SBMatchdayLogic.outcome(game, reason.chosen)).sbFont(14)
                            metricText(proof.best)
                        } else {
                            HStack(alignment: .top, spacing: 6) {
                                ForEach(reason.alternatives) { item in outcomeCell(item, reason: reason) }
                            }
                        }
                    } else {
                        Text(SBMatchdayLogic.state(game, data: data, now: Date())).sbFont(14).foregroundStyle(.secondary)
                    }
                }
                .padding(11).frame(maxWidth: .infinity, alignment: .leading)
                .background(data.involves(game) ? Theme.accent.opacity(0.08) : Color.primary.opacity(0.035), in: RoundedRectangle(cornerRadius: 10))
                .overlay(RoundedRectangle(cornerRadius: 10).stroke(data.involves(game) ? Theme.accent.opacity(0.45) : Color.primary.opacity(0.10), lineWidth: 1))
            }
        }.frame(maxWidth: .infinity, alignment: .leading)
    }
    private func outcomeCell(_ item: SBOutcomeComparison, reason: SBMatchdayReason) -> some View {
        let tone = SBHSVWorkspaceLogic.tone(item.metric, best: proof.best, goal: goal, neutral: reason.neutral)
        let selected = item.outcome == reason.chosen
        return VStack(alignment: .leading, spacing: 5) {
            Text(item.outcome.label).sbFont(14, weight: .semibold).fixedSize(horizontal: false, vertical: true)
            Label(selected ? "Im Paket" : (tone == .favorable ? "Gleich gut" : "Schlechter"), systemImage: tone.symbol)
                .sbFont(14).foregroundStyle(tone.color).fixedSize(horizontal: false, vertical: true)
            metricText(item.metric)
        }
        .padding(8).frame(maxWidth: .infinity, alignment: .topLeading)
        .background(tone.color.opacity(0.10), in: RoundedRectangle(cornerRadius: 8))
        .overlay(RoundedRectangle(cornerRadius: 8).stroke(selected ? Theme.accent : tone.color.opacity(0.20), lineWidth: selected ? 2 : 1))
        .help(SBMatchdayLogic.outcome(reason.fixture, item.outcome) + ". Nur diese Partie verändert, Rest des Pakets unverändert.")
    }
    private func metricText(_ value: HSVFanMetric) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text("HSV \(value.points) Pkt. · Δ\(boundary) \(HSVFanMath.signed(value.gap))")
            Text("Punkterang \(value.rankText)")
        }.sbFont(14).monospacedDigit().fixedSize(horizontal: false, vertical: true)
    }
    private func tablePane(_ rows: [SBHSVProjectedRow]) -> some View {
        VStack(alignment: .leading, spacing: 9) {
            Text(basis ? "Tabelle · gemeldete Basis" : "Punktetabelle · dieses Paket").sbFont(17, weight: .semibold)
            Picker("Tabellenbasis", selection: $basis) {
                Text("Gemeldete Basis").tag(true)
                Text("Ergebnispaket").tag(false)
            }.pickerStyle(.segmented)
            Text("Datenstand: " + data.at.formatted(date: .abbreviated, time: .standard))
                .sbFont(14).foregroundStyle(.secondary)
            tableCells(rank: basis ? "Platz" : "Rang", name: "Verein", a: basis ? "Sp." : "Basis", b: basis ? "TD" : "Paket", c: basis ? "Pkt." : "Δ")
                .sbFont(14, weight: .semibold).foregroundStyle(.secondary)
            VStack(spacing: 0) {
                ForEach(basis ? rows.sorted { $0.sourceRank < $1.sourceRank } : rows) { row in
                    tableRow(row)
                }
            }
            Text(basis
                ? "Gemeldete Basiswerte; laufender Spielstatus bleibt unbestätigt."
                : "Nur diese Runde wird variiert. Punkteprojektion, keine Live-Tabelle. Rangspannen bei Punktgleichheit; innerhalb einer Spanne Reihenfolge nach Basisplatz. Keine zukünftige Tordifferenz oder exakten Resultate erfunden.")
                .sbFont(14).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            Label("Orange Kante: Vergleichsplatz \(boundary) bzw. dessen Punktgruppe", systemImage: "line.3.horizontal")
                .sbFont(14).foregroundStyle(.orange).fixedSize(horizontal: false, vertical: true)
        }.padding(12)
        .background(Color.primary.opacity(0.035), in: RoundedRectangle(cornerRadius: 11))
        .overlay(RoundedRectangle(cornerRadius: 11).stroke(Color.primary.opacity(0.12), lineWidth: 1))
    }
    private func tableRow(_ row: SBHSVProjectedRow) -> some View {
        let hsv = OpenLigaIdentity.same(row.name, data.league.hsvName)
        let comparison = basis ? row.sourceRank == boundary : row.includes(boundary)
        return tableCells(rank: basis ? String(row.sourceRank) : row.rankText, name: row.name,
            a: String(basis ? row.sourcePlayed : row.sourcePoints), b: basis ? HSVFanMath.signed(row.sourceGoalDifference) : String(row.points),
            c: basis ? String(row.sourcePoints) : HSVFanMath.signed(row.delta))
            .sbFont(14, weight: hsv ? .semibold : .regular).monospacedDigit()
            .padding(.vertical, 5).padding(.horizontal, 4)
            .background(hsv ? Theme.accent.opacity(0.15) : Color.clear)
            .overlay(alignment: .leading) { if comparison { Rectangle().fill(Color.orange).frame(width: 3) } }
            .overlay(alignment: .bottom) { Rectangle().fill(Color.primary.opacity(0.06)).frame(height: 0.5) }
    }
    private func tableCells(rank: String, name: String, a: String, b: String, c: String) -> some View {
        HStack(spacing: 6) {
            Text(rank).frame(width: 47, alignment: .leading)
            Text(name).frame(maxWidth: .infinity, alignment: .leading).fixedSize(horizontal: false, vertical: true)
            Text(a).frame(width: 34, alignment: .trailing)
            Text(b).frame(width: 36, alignment: .trailing)
            Text(c).frame(width: 30, alignment: .trailing)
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
