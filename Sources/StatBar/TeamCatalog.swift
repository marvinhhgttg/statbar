import Foundation

/// A followable team. Stored in UserDefaults as part of the followed-teams list.
///
/// Carries enough metadata to render a real logo whenever one can be resolved:
/// a stable `id`, a display `name`, a short `abbreviation` (ESPN team code for
/// sports with CDN coverage), the `sport`/league it belongs to, and an optional
/// `logoURLOverride` for teams whose artwork lives at a non-derivable URL
/// (e.g. ESPN's numeric soccer IDs). When no logo resolves, the UI falls back to
/// a monogram avatar derived from `name`.
struct Team: Codable, Hashable, Identifiable {
    let sport: Sport
    let name: String
    /// Short code used to resolve the logo (ESPN team abbreviation for NFL/NBA/
    /// NHL) and as a compact label. Always present — derived from `name` when not
    /// supplied explicitly.
    let abbreviation: String
    /// Explicit logo URL, used in preference to the derived ESPN URL when set.
    let logoURLOverride: String?

    /// Stable identifier used for persistence and de-duplication. Intentionally
    /// independent of the metadata fields so they can change without breaking
    /// stored follows.
    var id: String { "\(sport.rawValue):\(name)" }

    var label: String { "\(sport.emoji) \(name)" }

    init(sport: Sport, name: String, abbreviation: String? = nil, logoURLOverride: String? = nil) {
        self.sport = sport
        self.name = name
        self.abbreviation = abbreviation ?? Team.defaultAbbreviation(for: name)
        self.logoURLOverride = logoURLOverride
    }

    // Backward-compatible decode: teams stored before metadata existed only have
    // `sport` and `name`; fill the rest with sensible defaults.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let sport = try c.decode(Sport.self, forKey: .sport)
        let name = try c.decode(String.self, forKey: .name)
        self.sport = sport
        self.name = name
        self.abbreviation = try c.decodeIfPresent(String.self, forKey: .abbreviation)
            ?? Team.defaultAbbreviation(for: name)
        self.logoURLOverride = try c.decodeIfPresent(String.self, forKey: .logoURLOverride)
    }

    // Identity is the stable id only — metadata differences never split a team
    // (so a freshly catalogued team still matches one persisted without metadata).
    static func == (lhs: Team, rhs: Team) -> Bool { lhs.id == rhs.id }
    func hash(into hasher: inout Hasher) { hasher.combine(id) }

    /// Fallback abbreviation when none is supplied: the name's monogram.
    static func defaultAbbreviation(for name: String) -> String {
        logoMonogram(from: name)
    }
}

/// Built-in searchable list of well-known teams per sport.
/// Live team rosters come from the APIs at runtime; this catalog backs the
/// Settings search field so users can follow teams before any match is loaded.
enum TeamCatalog {
    static var all: [Team] {
        let data = UserDefaults.standard.data(forKey: OpenLigaIdentity.teamCacheKey)
        let live = data.flatMap { try? JSONDecoder().decode([Team].self, from: $0) } ?? []
        let initial = seed.map { Team(sport: .soccer, name: $0.0, abbreviation: $0.1) }
        var byName = Dictionary(initial.map { ($0.name, $0) }, uniquingKeysWith: { _, b in b })
        for team in live { byName[team.name] = team }
        return byName.values.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }
    static func search(_ query: String) -> [Team] {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return all }
        let canonical = OpenLigaIdentity.canonical(trimmed)
        return all.filter {
            $0.name.localizedCaseInsensitiveContains(trimmed)
            || $0.abbreviation.localizedCaseInsensitiveContains(trimmed)
            || OpenLigaIdentity.canonical($0.name).contains(canonical)
        }
    }
    private static let seed: [(String, String)] = [
        ("Hamburger SV", "HSV"), ("FC Bayern München", "Bayern"),
        ("Hamburger SV (Frauen)", "HSV-F"),
        ("Borussia Dortmund", "Dortmund"), ("1. FC Union Berlin", "Union"),
        ("Bayer 04 Leverkusen", "Leverkusen"), ("Borussia Mönchengladbach", "Gladbach"),
        ("Eintracht Frankfurt", "Frankfurt"), ("FC Augsburg", "Augsburg"),
        ("1. FC Köln", "Köln"), ("1. FSV Mainz 05", "Mainz"),
        ("RB Leipzig", "Leipzig"), ("SC Freiburg", "Freiburg"),
        ("SC Paderborn 07", "Paderborn"), ("SV 07 Elversberg", "Elversberg"),
        ("FC Schalke 04", "S04"), ("TSG Hoffenheim", "Hoffenheim"),
        ("VfB Stuttgart", "Stuttgart"), ("SV Werder Bremen", "Bremen"),
        ("1. FC Heidenheim 1846", "Heidenheim"), ("1. FC Magdeburg", "Magdeburg"),
        ("1. FC Nürnberg", "Nürnberg"), ("Arminia Bielefeld", "Bielefeld"),
        ("Dynamo Dresden", "Dresden"), ("Energie Cottbus", "Cottbus"),
        ("Hannover 96", "Hannover"), ("Hertha BSC", "Hertha"),
        ("Holstein Kiel", "Kiel"), ("1. FC Kaiserslautern", "Kaiserslautern"),
        ("Karlsruher SC", "Karlsruhe"), ("SV Darmstadt 98", "Darmstadt"),
        ("SpVgg Greuther Fürth", "Fürth"), ("FC St. Pauli", "St. Pauli"),
        ("Eintracht Braunschweig", "Braunschweig"), ("VfL Bochum", "Bochum"),
        ("VfL Osnabrück", "Osnabrück"), ("VfL Wolfsburg", "Wolfsburg"),
    ]
}
