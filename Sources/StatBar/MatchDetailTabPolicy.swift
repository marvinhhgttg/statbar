import Foundation

/// Initial preference is distinct from a deliberate tab choice during the open session.
enum MatchDetailTabPolicy {
    static func preferred(available: [String], current: String, table: String,
                          userSelected: Bool) -> String? {
        if userSelected && available.contains(current) { return current }
        if available.contains(table) { return table }
        return available.first
    }
}
