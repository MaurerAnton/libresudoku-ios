// SPDX-License-Identifier: GPL-3.0-only
import Foundation

public struct TechniqueSummaryEntry: Equatable, Identifiable, Sendable {
    public let technique: Technique
    public let count: Int
    public let totalWeight: Int

    public var id: String { technique.rawValue }

    public init(technique: Technique, count: Int, totalWeight: Int) {
        self.technique = technique
        self.count = count
        self.totalWeight = totalWeight
    }
}

public struct RatingInsightReport: Equatable, Sendable {
    public let difficulty: GameDifficulty
    public let tier: LogicTier
    public let effortScore: Int
    public let moveCount: Int
    public let nonZeroTechniques: [TechniqueSummaryEntry]
    public let explanation: String

    public init(
        difficulty: GameDifficulty,
        tier: LogicTier,
        effortScore: Int,
        moveCount: Int,
        nonZeroTechniques: [TechniqueSummaryEntry],
        explanation: String
    ) {
        self.difficulty = difficulty
        self.tier = tier
        self.effortScore = effortScore
        self.moveCount = moveCount
        self.nonZeroTechniques = nonZeroTechniques
        self.explanation = explanation
    }
}

public enum RatingInsightBuilder {
    public static func buildInsights(
        metadata: RatingMetadata,
        difficulty: GameDifficulty
    ) -> RatingInsightReport {
        let entries = Technique.allCases.compactMap { tech -> TechniqueSummaryEntry? in
            let count = metadata.techniqueCounts[tech] ?? 0
            guard count > 0 else { return nil }
            return TechniqueSummaryEntry(
                technique: tech,
                count: count,
                totalWeight: count * RatingPolicy.weight(tech)
            )
        }.sorted { lhs, rhs in
            if lhs.totalWeight != rhs.totalWeight { return lhs.totalWeight > rhs.totalWeight }
            return lhs.count > rhs.count
        }
        let totalMoves = entries.reduce(0) { $0 + $1.count }
        let score = metadata.effortScore ?? entries.reduce(0) { $0 + $1.totalWeight }
        let topDesc = entries.prefix(3).map { "\($0.technique.rawValue) x\($0.count)" }.joined(separator: ", ")
        let explanation: String
        if totalMoves == 0 {
            explanation = "Already solved without deductions."
        } else if let policy = metadata.scorePolicy, policy.contains("technique-only") {
            explanation = "Rated \(difficulty.displayName) at tier \(metadata.tier.rawValue) using \(totalMoves) moves (\(topDesc))."
        } else {
            explanation = "Rated \(difficulty.displayName) with effort score \(score) over \(totalMoves) logical moves (\(topDesc))."
        }
        return RatingInsightReport(
            difficulty: difficulty,
            tier: metadata.tier,
            effortScore: score,
            moveCount: totalMoves,
            nonZeroTechniques: entries,
            explanation: explanation
        )
    }
}

public enum TechniqueDescriptionCatalog {
    public static func title(for technique: Technique) -> String {
        switch technique {
        case .single: return "Naked single"
        case .hiddenSingleRow: return "Hidden single (row)"
        case .hiddenSingleColumn: return "Hidden single (column)"
        case .hiddenSingleSection: return "Hidden single (box)"
        case .nakedPairRow, .nakedPairColumn, .nakedPairSection: return "Naked pair"
        case .hiddenPairRow, .hiddenPairColumn, .hiddenPairSection: return "Hidden pair"
        case .pointingPairTripleRow, .pointingPairTripleColumn: return "Pointing candidates"
        case .rowBox, .columnBox: return "Box-line reduction"
        case .nakedTriple: return "Naked triple"
        case .hiddenTriple: return "Hidden triple"
        case .nakedQuad: return "Naked quad"
        case .hiddenQuad: return "Hidden quad"
        case .xWing: return "X-Wing"
        case .swordfish: return "Swordfish"
        case .jellyfish: return "Jellyfish"
        case .xyWing: return "XY-Wing"
        case .xyzWing: return "XYZ-Wing"
        case .wWing: return "W-Wing"
        case .skyscraper: return "Skyscraper"
        case .twoStringKite: return "Two-string kite"
        case .finnedXWing: return "Finned X-Wing"
        case .emptyRectangle: return "Empty rectangle"
        case .colorWrap: return "Color contradiction"
        case .colorTrap: return "Color trap"
        case .xChain: return "X-Chain"
        case .xyChain: return "XY-Chain"
        case .aic: return "Alternating inference chain"
        case .alsXz: return "Almost locked sets (ALS-XZ)"
        case .fullHouse: return "Full House"
        }
    }

    public static func summary(for technique: Technique) -> String {
        switch technique {
        case .single:
            return "Only one candidate remains for a cell after eliminating peer values."
        case .hiddenSingleRow, .hiddenSingleColumn, .hiddenSingleSection:
            return "Only one cell in a row, column, or box can contain a particular digit."
        case .nakedPairRow, .nakedPairColumn, .nakedPairSection:
            return "Two cells in a unit share the same two candidates; remove those candidates from peers."
        case .hiddenPairRow, .hiddenPairColumn, .hiddenPairSection:
            return "Two digits appear only in the same two cells of a unit; remove other candidates from those cells."
        case .pointingPairTripleRow, .pointingPairTripleColumn:
            return "A digit inside a box is confined to one row or column; eliminate it from the rest of that line."
        case .rowBox, .columnBox:
            return "A digit along a row or column is confined to one box; eliminate it elsewhere in the box."
        case .nakedTriple:
            return "Three cells in a unit share three candidates; remove those digits from other cells in the unit."
        case .hiddenTriple:
            return "Three digits appear only in three cells of a unit; remove other candidates from those cells."
        case .nakedQuad:
            return "Four cells in a unit share four candidates; remove those digits from other cells in the unit."
        case .hiddenQuad:
            return "Four digits appear only in four cells of a unit; remove other candidates from those cells."
        case .xWing:
            return "Two rows (or columns) each have only two positions for a digit forming a rectangle."
        case .swordfish:
            return "Three rows (or columns) confine a digit to three intersecting lines."
        case .jellyfish:
            return "Four rows (or columns) confine a digit to four intersecting lines."
        case .xyWing:
            return "A bivalue pivot and two bivalue wings eliminate the shared wing digit from common peers."
        case .xyzWing:
            return "A trivalue pivot with two bivalue wings eliminates the common digit seen by all three cells."
        case .wWing:
            return "Two identical bivalue cells connected by a strong link eliminate the other digit from common peers."
        case .skyscraper:
            return "Two parallel conjugate pairs sharing an aligned base eliminate the digit from cells seeing both tops."
        case .twoStringKite:
            return "A row conjugate pair and column conjugate pair linked in a box eliminate the digit."
        case .finnedXWing:
            return "An almost-X-Wing with fins confined to one box eliminates candidates seen by the fins and core."
        case .emptyRectangle:
            return "Four cells inside a box plus a conjugate pair outside form an orthogonal empty rectangle."
        case .colorWrap:
            return "A conjugate chain creates two colored sets; two same-colored cells seeing each other prove that color false."
        case .colorTrap:
            return "A cell seeing both colors of a conjugate chain cannot contain the digit."
        case .xChain, .xyChain, .aic:
            return "An alternating inference chain of strong and weak links proves eliminations or placements."
        case .alsXz:
            return "Two disjoint almost locked sets share a restricted common candidate and eliminate the other common digit."
        case .fullHouse:
            return "A unit has only one empty cell left, which must hold the missing digit."
        }
    }
}
