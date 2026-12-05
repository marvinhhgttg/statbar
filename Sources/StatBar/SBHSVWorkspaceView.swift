import SwiftUI

@MainActor
struct SBHSVOutcomeWorkspace: View {
    let data: HSVFanData
    let result: HSVFanJoint
    let proof: SBMatchdayProof
    let boundary: Int
    let goal: HSVFanGoal
    @ObservedObject private var center = HSVFanCenter.shared
    @AppStorage("StatBar.HSVLiveWish.TableMode.v1") private var tableMode = 0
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
        VStack(alignment: .leading, spacing: 5) {
            Text("Live-Basis* ↔ aktueller Wunsch").sbFont(18, weight: .semibold)
            Text("Live*: HSV \(proof.current.points) Pkt. · Punkterang \(proof.current.rankText) · Δ\(boundary) \(HSVFanMath.signed(proof.current.gap))")
                .sbFont(16, weight: .semibold).fixedSize(horizontal: false, vertical: true)
            Text("Wunsch: HSV \(proof.best.points) Pkt. · Punkterang \(proof.best.rankText) · Δ\(boundary) \(HSVFanMath.signed(proof.best.gap))")
                .sbFont(16, weight: .semibold).foregroundStyle(Theme.accent).fixedSize(horizontal: false, vertical: true)
            Text("Wunsch minus Live-Basis: HSV \(HSVFanMath.signed(proof.best.points - proof.current.points)) Pkt. · Zielabstand \(HSVFanMath.signed(proof.best.gap - proof.current.gap))")
                .sbFont(14).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        }
    }
    private var legend: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text("1 Heim · X Remis · 2 Auswärts | Farbige Werte: Live-Basis, HSV-Punkte / Δ\(boundary)")
            Text("Live-Einzelbewertung wie im Spieltagscheck: Grün günstig · Grau gleichwertig · Orange Nebenziel · Rot Hauptziel. Blau: Wunsch · Unterstrichen: gemeldet.")
            Text(SBHSVUnifiedLiveLogic.policy(goal: goal, boundary: boundary, teamCount: data.table.count))
            Text("Gemeinsamer Stand: " + min(data.tableAt, data.gamesAt).formatted(date: .omitted, time: .standard))
            Text("* Gemeldete Zwischenstände; laufender Status unbestätigt. Wunsch = aktuelles, neu berechnetes Bestfallpaket.")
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
                    singleBadge(game)
                    if let reason = proof.reasons.first(where: { $0.id == game.id }) {
                        liveWishBadge(reason)
                        ViewThatFits(in: .horizontal) {
                            HStack(spacing: 4) { outcomeCells(reason) }
                            VStack(alignment: .leading, spacing: 4) { outcomeCells(reason) }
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
    private func liveEvaluation(_ game: HSVFixture) -> SBHSVUnifiedLiveEvaluation? {
        guard center.settings.enabled, !center.spoiler,
              center.settings.selection.leagues.contains(data.league),
              UserPreferencesManager.shared.enabledLeagues.contains(data.league.rawValue),
              center.fresh(data.league), goal == center.settings.goal(data.league), boundary == center.rank(data),
              let shared = center.data[data.league], shared.at == data.at, shared.tableAt == data.tableAt,
              shared.gamesAt == data.gamesAt, shared.table == data.table, shared.defaults == data.defaults else { return nil }
        return try? SBHSVUnifiedLiveLogic.evaluate(shared, game: game, now: Date(), boundary: boundary, goal: goal)
    }
    @ViewBuilder private func singleBadge(_ game: HSVFixture) -> some View {
        if let evaluation = liveEvaluation(game) {
            if let outcome = evaluation.selected, let metric = evaluation.current {
                Text("Live-Basis: \(evaluation.badge) · \(metric.points) / \(HSVFanMath.signed(metric.gap)) · R \(metric.rankText)")
                    .sbFont(14, weight: .semibold).foregroundStyle(evaluation.selectedTone?.color ?? .secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .help(evaluation.reason(outcome) + " · Alle anderen gemeldeten Stände unverändert. Endstand-Alternativen sind keine historische Tabelle.")
                if !evaluation.neutral && evaluation.metrics.allSatisfy({ Array(HSVFanMath.priority($0, goal: goal).prefix(4)) == Array(HSVFanMath.priority(evaluation.best, goal: goal).prefix(4)) }) {
                    Text(evaluation.reason(outcome)).sbFont(12).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                }
            } else {
                Text("Live-Basis: " + evaluation.badge).sbFont(14).foregroundStyle(.secondary)
            }
        } else { Text("Live-Einzelbewertung pausiert").sbFont(14).foregroundStyle(.secondary) }
    }
    private func liveWishBadge(_ reason: SBMatchdayReason) -> some View {
        let reported = data.live ? data.defaults[reason.id] : nil
        let code = reported.map { SBHSVCompactPresentation.code($0) } ?? "offen"
        let match = reported.map { $0 == reason.chosen ? "entspricht Wunsch" : "abweichender Ausgang" } ?? "noch kein zugeordneter Zwischenstand"
        return Text("Wunschvergleich: Live* \(code) · Wunsch \(SBHSVCompactPresentation.code(reason.chosen)) · " + match)
            .sbFont(14).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            .help("Separater Abgleich mit dem aktuellen Wunschpaket. Keine zweite farbige HSV-Einzelbewertung.")
    }
    @ViewBuilder private func outcomeCells(_ reason: SBMatchdayReason) -> some View {
        if let evaluation = liveEvaluation(reason.fixture) {
            ForEach(HSVSimOutcome.allCases, id: \.rawValue) { outcome in
                outcomeCell(outcome, reason: reason, evaluation: evaluation)
            }
        } else { Text("Keine freigegebene Live-Einzelbewertung").sbFont(14).foregroundStyle(.secondary) }
    }
    private func outcomeCell(_ outcome: HSVSimOutcome, reason: SBMatchdayReason, evaluation: SBHSVUnifiedLiveEvaluation) -> some View {
        let metric = evaluation.metric(outcome)
        let tone = evaluation.tone(outcome)
        let selected = outcome == reason.chosen
        let isLive = evaluation.selected == outcome
        let description = "Live-Basis: " + SBMatchdayLogic.outcome(reason.fixture, outcome)
            + " · " + SBHSVUnifiedLiveLogic.caption(tone) + ": HSV \(metric.points), Δ\(boundary) \(HSVFanMath.signed(metric.gap)), Punkterang \(metric.rankText). " + HSVFanMath.lowerText(metric, boundary: boundary) + ". "
            + "Alle anderen gemeldeten Stände bleiben unverändert. " + (selected ? "Blauer Rahmen: Wunschpaket. " : "")
            + (isLive ? "Unterstrichen: gemeldeter Ausgang." : "")
        return HStack(spacing: 4) {
            Text(SBHSVCompactPresentation.code(outcome)).fontWeight(.semibold)
            Image(systemName: tone.symbol).foregroundStyle(tone.color)
            Text("\(metric.points) / \(HSVFanMath.signed(metric.gap))").monospacedDigit()
        }.sbFont(14).fixedSize(horizontal: true, vertical: false)
        .padding(.vertical, 6).padding(.horizontal, 6).frame(maxWidth: .infinity)
        .background(tone.color.opacity(0.10), in: RoundedRectangle(cornerRadius: 6))
        .overlay(RoundedRectangle(cornerRadius: 6).stroke(selected ? Theme.accent : tone.color.opacity(0.20), lineWidth: selected ? 2 : 1))
        .overlay(alignment: .bottom) { if isLive { Rectangle().fill(Color.primary).frame(height: 2).padding(.horizontal, 4) } }
        .help(description).accessibilityElement(children: .ignore).accessibilityLabel(description)
    }
    private func details(_ reason: SBMatchdayReason) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text("Zusatzrechnung innerhalb des Wunschpakets – nicht die farbige Live-Einzelbewertung").fontWeight(.semibold)
            ForEach(reason.alternatives) { item in
                Text("\(SBMatchdayLogic.outcome(reason.fixture, item.outcome)): HSV \(item.metric.points) Pkt. · Δ\(boundary) \(HSVFanMath.signed(item.metric.gap)) · Rang \(item.metric.rankText) · " + HSVFanMath.lowerText(item.metric, boundary: boundary))
            }
            Text("Nur diese Partie verändert; Rest des Pakets unverändert. Keine Ergebnisprognose.").foregroundStyle(.secondary)
        }.sbFont(14).fixedSize(horizontal: false, vertical: true).padding(.top, 3)
    }
    private func tablePane(_ rows: [SBHSVProjectedRow]) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(tableMode == 0 ? "Live* ↔ Wunschtabelle" : (tableMode == 1 ? "Gemeldete Live-Basis*" : "Aktuelle Wunschtabelle"))
                .sbFont(16, weight: .semibold)
            Picker("Tabellenvergleich", selection: $tableMode) {
                Text("L ↔ W").tag(0)
                Text("Live*").tag(1)
                Text("Wunsch").tag(2)
            }.pickerStyle(.segmented)
            tableCells(rank: tableMode == 0 ? "L→W" : (tableMode == 1 ? "Pl." : "Rang"), name: "Verein",
                a: tableMode == 0 ? "L-P" : (tableMode == 1 ? "Sp." : "Bas."),
                b: tableMode == 1 ? "TD" : "W-P", c: tableMode == 1 ? "Pkt." : "Δ")
                .sbFont(14, weight: .semibold).foregroundStyle(.secondary)
            ScrollView(.vertical, showsIndicators: true) {
                VStack(spacing: 0) {
                    ForEach(tableMode == 2 ? rows : rows.sorted { $0.sourceRank < $1.sourceRank }) { row in tableRow(row) }
                }
            }.frame(height: SBHSVWorkspaceLogic.tableViewportHeight)
            Text(tableMode == 0 ? "L-P: Live-Basis · W-P: Wunsch · Δ: W-P minus L-P. Rang: Live→Wunschspanne."
                 : (tableMode == 1 ? "Gemeldete Basis mit vorläufigen Beiträgen; laufender Status unbestätigt." : "Aktuelles Bestfallpaket, keine Ergebnisprognose."))
                .sbFont(14).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            Text("Wunsch wird nach erfolgreichen Abrufen neu berechnet.")
                .sbFont(14).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            Text("Orange Kante: Vergleichsplatz \(boundary)").sbFont(14).foregroundStyle(.orange)
                .help("Live-Basis: aktueller Vergleichsplatz. Wunsch und Vergleich: Punktgruppe, deren Rangspanne den Vergleichsplatz enthält. Keine zukünftige Tordifferenz erfunden.")
        }.padding(9)
        .background(Color.primary.opacity(0.035), in: RoundedRectangle(cornerRadius: 9))
        .overlay(RoundedRectangle(cornerRadius: 9).stroke(Color.primary.opacity(0.12), lineWidth: 1))
    }
    private func tableRow(_ row: SBHSVProjectedRow) -> some View {
        let hsv = OpenLigaIdentity.same(row.name, data.league.hsvName)
        let comparison = tableMode == 1 ? row.sourceRank == boundary : row.includes(boundary)
        let rank = tableMode == 0 ? SBHSVLiveWishLogic.rankTransition(row) : (tableMode == 1 ? String(row.sourceRank) : row.rankText)
        return tableCells(rank: rank, name: row.name,
            a: String(tableMode == 1 ? row.sourcePlayed : row.sourcePoints),
            b: tableMode == 1 ? HSVFanMath.signed(row.sourceGoalDifference) : String(row.points),
            c: tableMode == 1 ? String(row.sourcePoints) : HSVFanMath.signed(row.delta))
            .sbFont(14, weight: hsv ? .semibold : .regular).monospacedDigit()
            .padding(.vertical, 4).padding(.horizontal, 3)
            .background(hsv ? Theme.accent.opacity(0.15) : Color.clear)
            .overlay(alignment: .leading) { if comparison { Rectangle().fill(Color.orange).frame(width: 3) } }
            .overlay(alignment: .bottom) { Rectangle().fill(Color.primary.opacity(0.06)).frame(height: 0.5) }
            .help("\(row.name): Live-Basis Platz \(row.sourceRank), \(row.sourcePoints) Punkte; Wunsch Punkterang \(row.rankText), \(row.points) Punkte; Differenz \(HSVFanMath.signed(row.delta)).")
    }
    private func tableCells(rank: String, name: String, a: String, b: String, c: String) -> some View {
        HStack(spacing: 5) {
            Text(rank).frame(width: 70, alignment: .leading)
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
