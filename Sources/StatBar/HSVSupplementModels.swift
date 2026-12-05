import Foundation

struct HSVPriorSnapshot: Sendable {
    let input: HSVAnalysisInput
}
struct HSVComparison: Codable, Sendable {
    let previousAt: Date
    let oldPoints: Int
    let newPoints: Int
    let oldRank: Int
    let newRank: Int
    let oldGap16: Int
    let newGap16: Int
    let oldPlace16Points: Int
    let newPlace16Points: Int
    let oldPlace16Team: String
    let newPlace16Team: String
}
struct HSVFinishedSummary: Codable, Identifiable, Sendable {
    let fixture: HSVFixture
    let pointsText: String
    let delta16Effect: Int?
    let newSincePrevious: Bool?
    var id: Int { fixture.id }
}
struct HSVOutcomeBounds: Codable, Sendable {
    let count: Int
    let minHSV: Int
    let maxHSV: Int
    let min16: Int
    let max16: Int
    let min17: Int
    let max17: Int
    let min18: Int
    let max18: Int
    let bestRank: Int
    let worstRank: Int
}
struct HSVConditionalBounds: Codable, Identifiable, Sendable {
    let label: String
    let bounds: HSVOutcomeBounds
    var id: String { label }
}
struct HSVCombinationRow: Codable, Identifiable, Sendable {
    let fixture: HSVFixture
    let outcome: String
    var id: Int { fixture.id }
}
struct HSVSupplement: Codable, Sendable {
    let comparison: HSVComparison?
    let finished: [HSVFinishedSummary]
    let remainingCount: Int
    let todayCount: Int
    let rest: HSVOutcomeBounds?
    let today: HSVOutcomeBounds?
    let conditional: [HSVConditionalBounds]
    let optimumExample: [HSVCombinationRow]
    let optimumCount: Int
    let note: String
}
