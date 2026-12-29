// SPDX-License-Identifier: GPL-3.0-only
import Foundation

public struct PuzzleValidationReport: Equatable, Sendable {
    public let isValid: Bool
    public let hasUniqueSolution: Bool
    public let solution: [Int]?
    public let difficulty: GameDifficulty?
    public let ratingMetadata: RatingMetadata?
    public let errors: [String]

    public init(
        isValid: Bool,
        hasUniqueSolution: Bool,
        solution: [Int]?,
        difficulty: GameDifficulty?,
        ratingMetadata: RatingMetadata?,
        errors: [String]
    ) {
        self.isValid = isValid
        self.hasUniqueSolution = hasUniqueSolution
        self.solution = solution
        self.difficulty = difficulty
        self.ratingMetadata = ratingMetadata
        self.errors = errors
    }
}

public enum SudokuValidator {
    public static func validateGivens(puzzle: [Int], geometry: SudokuGeometry) -> [String] {
        var errors = [String]()
        if puzzle.count != geometry.cellCount {
            errors.append("Expected \(geometry.cellCount) cells, got \(puzzle.count)")
            return errors
        }
        if puzzle.contains(where: { $0 < 0 || $0 > geometry.size }) {
            errors.append("Cell values must be within 0..\(geometry.size)")
            return errors
        }
        let topology = Topology.of(geometry)
        for u in 0..<topology.units.count {
            var seen = Set<Int>()
            for cell in topology.units[u] {
                let v = puzzle[cell]
                if v != 0 && !seen.insert(v).inserted {
                    errors.append("Duplicate digit \(v) in unit \(u)")
                }
            }
        }
        return errors
    }

    public static func validateKillerCages(
        cages: [Cage],
        geometry: SudokuGeometry,
        solution: [Int]
    ) -> [String] {
        var errors = [String]()
        let n = geometry.size
        var covered = Set<Int>()
        for cage in cages {
            if cage.cells.isEmpty || cage.cells.count > n {
                errors.append("Cage \(cage.id) has invalid cell count \(cage.cells.count)")
                continue
            }
            var sum = 0
            var seenDigits = Set<Int>()
            for cell in cage.cells {
                if cell.row < 0 || cell.row >= n || cell.col < 0 || cell.col >= n {
                    errors.append("Cage \(cage.id) cell out of bounds")
                    continue
                }
                let idx = cell.row * n + cell.col
                if !covered.insert(idx).inserted {
                    errors.append("Cell (\(cell.row),\(cell.col)) belongs to multiple cages")
                }
                let val = solution[idx]
                if val < 1 || val > n || !seenDigits.insert(val).inserted {
                    errors.append("Cage \(cage.id) repeats or invalid digit \(val) in solution")
                }
                sum += val
            }
            if sum != cage.sum {
                errors.append("Cage \(cage.id) sum \(cage.sum) does not match solution sum \(sum)")
            }
        }
        if covered.count != geometry.cellCount {
            errors.append("Cages cover \(covered.count) of \(geometry.cellCount) cells")
        }
        return errors
    }

    public static func fullValidation(
        givens: [Int],
        type: GameType,
        cages: [Cage]? = nil,
        exposeSimple: Bool = false
    ) -> PuzzleValidationReport {
        var errors = [String]()
        guard let base = try? ClassicGameTypes.baseType(type),
              let geometry = try? ClassicGameTypes.geometryOf(base) else {
            return PuzzleValidationReport(
                isValid: false,
                hasUniqueSolution: false,
                solution: nil,
                difficulty: nil,
                ratingMetadata: nil,
                errors: ["Unsupported game type \(type)"]
            )
        }
        errors.append(contentsOf: validateGivens(puzzle: givens, geometry: geometry))
        if !errors.isEmpty {
            return PuzzleValidationReport(
                isValid: false,
                hasUniqueSolution: false,
                solution: nil,
                difficulty: nil,
                ratingMetadata: nil,
                errors: errors
            )
        }
        let solve = SudokuSolver.solve(board: givens, type: type)
        guard case .success(let solution, let count) = solve, count == 1 else {
            errors.append("Puzzle does not have a unique solution")
            return PuzzleValidationReport(
                isValid: false,
                hasUniqueSolution: false,
                solution: nil,
                difficulty: nil,
                ratingMetadata: nil,
                errors: errors
            )
        }
        if type.isKiller {
            if let cages = cages, !cages.isEmpty {
                errors.append(contentsOf: validateKillerCages(cages: cages, geometry: geometry, solution: solution))
            } else {
                errors.append("Killer puzzle requires cages")
            }
        }
        let adapter = ClassicDifficultyAdapter(exposeSimple: exposeSimple)
        let assessment = try? adapter.evaluateKnownUnique(type: base, puzzle: givens)
        let metadata: RatingMetadata?
        if case .rated(let report, _) = assessment?.rating {
            metadata = RatingMetadata(
                version: assessment?.ratingVersion ?? adapter.ratingVersion,
                tier: report.tier,
                techniqueCounts: report.counts(),
                logicallySolved: true,
                effortScore: assessment?.effortScore,
                scorePolicy: assessment?.scorePolicy
            )
        } else {
            metadata = nil
        }
        return PuzzleValidationReport(
            isValid: errors.isEmpty,
            hasUniqueSolution: true,
            solution: solution,
            difficulty: assessment?.difficulty,
            ratingMetadata: metadata,
            errors: errors
        )
    }
}
