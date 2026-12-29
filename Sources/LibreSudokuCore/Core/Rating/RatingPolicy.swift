// SPDX-License-Identifier: GPL-3.0-only
import Foundation

public enum RatingPolicy {
    public static let version = "libresudoku-effort-v1"
    public static let sixBySixLabelVersion = "libresudoku-6x6-labels-v1"
    public static let easyMaxScore = 800
    public static let moderateMaxScore = 1000
    public static let hardMaxScore = 1600

    public static func activeTiers(distinguishNakedSingles: Bool = false) -> [LogicTier] {
        if distinguishNakedSingles {
            return [.nakedSingles, .singles, .basic, .advanced, .chains]
        } else {
            return [.singles, .basic, .advanced, .chains]
        }
    }

    public static func usesScoreThresholds(_ geometry: SudokuGeometry) -> Bool {
        geometry.size == 9 && geometry.boxHeight == 3 && geometry.boxWidth == 3
    }

    public static func rank(_ difficulty: GameDifficulty) -> Int {
        switch difficulty {
        case .simple: return 0
        case .easy: return 1
        case .moderate: return 2
        case .hard: return 3
        case .challenge: return 4
        case .unspecified, .custom:
            preconditionFailure("\(difficulty) has no difficulty rank")
        }
    }

    public static func canSkipSingles(
        geometry: SudokuGeometry,
        maxHoles: Int,
        target: GameDifficulty,
        exposeSimple: Bool
    ) -> Bool {
        if target == .unspecified || target == .custom { return false }
        let rows = (maxHoles + geometry.size - 1) / geometry.size
        let upperScore = rows * weight(.fullHouse) + (maxHoles - rows) * weight(.hiddenSingleRow)
        let upperLevel = difficulty(
            geometry: geometry,
            techniqueFloor: .singles,
            effortScore: upperScore,
            exposeSimple: exposeSimple
        )
        return rank(target) > rank(upperLevel)
    }

    public static func labelPolicyVersion(_ geometry: SudokuGeometry) -> String? {
        if geometry.size == 6 && geometry.boxHeight == 2 && geometry.boxWidth == 3 {
            return sixBySixLabelVersion
        }
        return nil
    }

    public static func identifier(_ geometry: SudokuGeometry) -> String {
        let scorePolicy = version + (usesScoreThresholds(geometry) ? ":9x9" : ":technique-only")
        if let label = labelPolicyVersion(geometry) {
            return "\(scorePolicy):\(label)"
        }
        return scorePolicy
    }

    public static func weight(_ technique: Technique) -> Int {
        switch technique {
        case .fullHouse, .single: return 4
        case .hiddenSingleRow, .hiddenSingleColumn, .hiddenSingleSection: return 14
        case .pointingPairTripleRow, .pointingPairTripleColumn, .rowBox, .columnBox: return 50
        case .nakedPairRow, .nakedPairColumn, .nakedPairSection: return 60
        case .hiddenPairRow, .hiddenPairColumn, .hiddenPairSection: return 70
        case .nakedTriple: return 80
        case .hiddenTriple: return 100
        case .nakedQuad: return 120
        case .hiddenQuad: return 150
        case .xWing: return 140
        case .swordfish: return 150
        case .jellyfish: return 160
        case .xyWing: return 160
        case .xyzWing: return 180
        case .wWing: return 150
        case .skyscraper: return 130
        case .twoStringKite: return 150
        case .finnedXWing: return 130
        case .emptyRectangle: return 120
        case .colorWrap, .colorTrap: return 150
        case .xChain, .xyChain: return 260
        case .aic: return 280
        case .alsXz: return 300
        }
    }

    public static func strength(_ tier: LogicTier) -> Int {
        switch tier {
        case .nakedSingles: return 0
        case .singles: return 1
        case .pairs, .lockedCandidates, .basic: return 2
        case .advanced: return 3
        case .chains: return 4
        }
    }

    public static func stronger(_ current: LogicTier?, next: LogicTier) -> LogicTier {
        if let current = current, strength(current) >= strength(next) {
            return current
        }
        return next
    }

    public static func difficulty(
        geometry: SudokuGeometry,
        techniqueFloor: LogicTier,
        effortScore: Int,
        exposeSimple: Bool = false
    ) -> GameDifficulty {
        precondition(effortScore >= 0, "effortScore must be nonnegative")
        let floor: GameDifficulty
        switch techniqueFloor {
        case .nakedSingles:
            floor = exposeSimple ? .simple : .easy
        case .singles:
            if !exposeSimple && labelPolicyVersion(geometry) != nil {
                floor = .moderate
            } else {
                floor = .easy
            }
        case .pairs, .lockedCandidates, .basic:
            floor = .moderate
        case .advanced:
            floor = .hard
        case .chains:
            floor = .challenge
        }
        if !usesScoreThresholds(geometry) { return floor }
        let scoreLevel: GameDifficulty
        if effortScore <= easyMaxScore {
            scoreLevel = .easy
        } else if effortScore <= moderateMaxScore {
            scoreLevel = .moderate
        } else if effortScore <= hardMaxScore {
            scoreLevel = .hard
        } else {
            scoreLevel = .challenge
        }
        if floor == .simple && scoreLevel == .easy { return floor }
        return rank(scoreLevel) > rank(floor) ? scoreLevel : floor
    }
}
