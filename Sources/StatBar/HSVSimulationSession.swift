import Foundation
import Combine

// StatBar simulator live basis v2
@MainActor
final class HSVSimSession: ObservableObject {
    let league: HSVSimLeague
    init(league: HSVSimLeague = .men) { self.league = league }
    @Published private(set) var plan: HSVSimPlan?
    @Published private(set) var context: HSVSimContext?
    @Published private(set) var assumptions: [Int: HSVSimOutcome] = [:]
    @Published private(set) var choices: [Int: HSVSimOutcome] = [:]
    @Published private(set) var locked: Set<Int> = []
    @Published private(set) var evaluation: HSVSimEvaluation?
    @Published private(set) var optimum: HSVSimOptimum?
    @Published private(set) var liveMode = true
    @Published private(set) var loading = false
    @Published private(set) var calculating = false
    @Published private(set) var checking = false
    @Published private(set) var updateAvailable = false
    @Published private(set) var status = "Bereit"
    @Published private(set) var error: String?
    @Published private(set) var probeNotice: String?
    @Published private(set) var carryInfo: String?
    private var manual: Set<Int> = []
    private var work: Task<Void, Never>?
    private var probe: Task<Void, Never>?
    private var generation = UUID(), probeGeneration = UUID()
    private var pending: HSVSimSnapshot?
    private var allowFallback = false
    private func stopWork() {
        generation = UUID(); work?.cancel(); work = nil; loading = false; calculating = false
    }
    private func stopProbe() {
        probeGeneration = UUID(); probe?.cancel(); probe = nil; checking = false
    }
    func cancel() {
        stopWork(); stopProbe()
        status = plan == nil ? "Bereit" : "Datierte Simulation beibehalten; Eingaben bleiben erhalten."
    }
    func load(allowResultBased: Bool? = nil, useLiveBasis: Bool? = nil, preserveInputs: Bool = true) {
        stopWork(); stopProbe()
        let token = generation, mode = useLiveBasis ?? liveMode, fallback = allowResultBased ?? allowFallback
        loading = true; error = nil; status = "Frische Saison-, Runden- und Tabellendaten laden …"
        work = Task { [weak self] in
            guard let self else { return }
            do {
                let snapshot = try await OpenLigaDBProvider.shared.hsvSimulationSnapshot(allowResultBased: fallback, useLiveBasis: mode, league: league)
                try Task.checkCancellation()
                guard generation == token else { return }
                work = nil
                try adopt(snapshot, preserve: preserveInputs)
                allowFallback = fallback
            } catch {
                guard generation == token else { return }
                loading = false; work = nil; self.error = error.localizedDescription
                status = plan == nil ? "Keine neue Basis verfügbar." : "Neue Basis nicht übernommen; bisherige datierte Simulation bleibt erhalten."
            }
        }
    }
    private func adopt(_ snapshot: HSVSimSnapshot, preserve: Bool) throws {
        guard snapshot.league == league else { throw HSVAnalysisError.problem("Datenbasis gehört zu einer anderen Liga.") }
        // Validate and plan before discarding any existing input.
        let next = try HSVSimPlan.make(snapshot, now: snapshot.assembledAt)
        let input = HSVSimInputRebase.apply(plan: next, oldAssumptions: assumptions, manual: manual,
            oldChoices: choices, locked: locked, preserve: preserve)
        stopWork(); stopProbe()
        plan = next; liveMode = snapshot.liveBasis
        assumptions = input.assumptions; manual = input.manual; choices = input.choices; locked = input.locked
        context = nil; evaluation = nil; optimum = nil; pending = nil; updateAvailable = false; probeNotice = nil; error = nil
        carryInfo = input.dropped > 0 ? "\(input.dropped) nicht mehr offene/relevante Eingaben entfernt; verbleibende Fixierungen übernommen." : nil
        prepare(reoptimize: true)
    }
    func setAssumption(_ id: Int, value: HSVSimOutcome?, deliberate: Bool = true) {
        guard !loading, let plan, plan.prerequisites.contains(where: { $0.id == id }) else { return }
        stopWork(); assumptions[id] = value
        if deliberate && value != nil { manual.insert(id) } else { manual.remove(id) }
        context = nil; evaluation = nil; optimum = nil; error = nil
        prepare(reoptimize: false)
    }
    func restoreReported(_ id: Int) {
        guard let value = plan?.snapshot.liveDefaults[id] else { return }
        setAssumption(id, value: value, deliberate: false)
    }
    private func prepare(reoptimize: Bool) {
        guard let plan else { return }
        guard Set(assumptions.keys) == Set(plan.prerequisites.map(\.id)) else {
            status = "Für offene Spiele ohne übernehmbare Live-Annahme noch einen Ausgang wählen. Kein 0:0 erfunden."
            return
        }
        do {
            context = try HSVSimEngine.compile(plan, assumptions: assumptions)
            let complete = Set(choices.keys) == Set(plan.target.map(\.id))
            if complete { refreshEvaluation() }
            optimize(apply: reoptimize || !complete)
        } catch { self.error = error.localizedDescription; status = "Simulation nicht freigegeben." }
    }
    func choose(_ id: Int, outcome: HSVSimOutcome) {
        guard !loading, let context, context.games.contains(where: { $0.id == id }), choices.count == league.gamesPerRound else { return }
        choices[id] = outcome; locked.insert(id); refreshEvaluation(); optimize(apply: false)
    }
    func setLock(_ id: Int, enabled: Bool) {
        guard !loading, choices[id] != nil else { return }
        if enabled { locked.insert(id) } else { locked.remove(id) }
        optimize(apply: false)
    }
    func resetOptimal() { guard !loading, context != nil else { return }; locked = []; optimize(apply: true) }
    private func refreshEvaluation() {
        guard let context, choices.count == league.gamesPerRound else { evaluation = nil; return }
        do { evaluation = try HSVSimEngine.evaluate(context, choices: choices) }
        catch { evaluation = nil; self.error = error.localizedDescription }
    }
    func optimize(apply: Bool) {
        guard !loading, let context else { return }
        stopWork(); let token = generation, fixed = choices.filter { locked.contains($0.key) }
        optimum = nil; calculating = true; error = nil; status = "Gemeinsames Optimum unter deinen Vorgaben berechnen …"
        work = Task { [weak self] in
            guard let self else { return }
            do {
                let calculation = Task.detached(priority: .utility) { try HSVSimEngine.optimize(context, locks: fixed) }
                let result = try await withTaskCancellationHandler(operation: { try await calculation.value }, onCancel: { calculation.cancel() })
                try Task.checkCancellation()
                guard generation == token else { return }
                optimum = result; if apply { choices = result.choices }
                refreshEvaluation(); calculating = false; work = nil
                status = "Simulation berechnet. Fixierungen bleiben verbindlich; Spielausgänge sind Annahmen."
            } catch {
                guard generation == token else { return }
                calculating = false; work = nil; self.error = error.localizedDescription
                status = "Optimierung nicht abgeschlossen; Auswahl bleibt erhalten."
            }
        }
    }
    func checkForUpdates() {
        guard !loading, !calculating, !checking, let current = plan?.snapshot else { return }
        checking = true; let token = probeGeneration, fallback = allowFallback
        probe = Task { [weak self] in
            guard let self else { return }
            do {
                let latest = try await OpenLigaDBProvider.shared.hsvSimulationSnapshot(allowResultBased: fallback, useLiveBasis: current.liveBasis, league: league)
                try Task.checkCancellation()
                guard probeGeneration == token else { return }
                checking = false; probe = nil
                guard plan?.snapshot.signature == current.signature else { return }
                let different = latest.signature != current.signature
                pending = different ? latest : nil; updateAvailable = different; probeNotice = nil
            } catch {
                guard probeGeneration == token else { return }
                checking = false; probe = nil; probeNotice = "Neue Daten derzeit nicht bestätigt; eingefrorene Basis bleibt unverändert."
            }
        }
    }
    func useLatest() {
        guard !loading else { return }
        if let pending, Date().timeIntervalSince(pending.assembledAt) <= 60 {
            do { try adopt(pending, preserve: true) } catch { self.error = error.localizedDescription }
        } else { load() }
    }
}
