// SPDX-License-Identifier: GPL-3.0-only
import Foundation

// MARK: - Logical Trace Export & Verification

public struct TraceSummary: Equatable, Sendable {
    public let title: String
    public let status: LogicStatus
    public let finalTier: LogicTier
    public let moveCount: Int
    public let effortScore: Int
    public let remainingCells: Int
    public let maxTechnique: Technique?
    public let textReport: String

    public init(
        title: String,
        status: LogicStatus,
        finalTier: LogicTier,
        moveCount: Int,
        effortScore: Int,
        remainingCells: Int,
        maxTechnique: Technique?,
        textReport: String
    ) {
        self.title = title
        self.status = status
        self.finalTier = finalTier
        self.moveCount = moveCount
        self.effortScore = effortScore
        self.remainingCells = remainingCells
        self.maxTechnique = maxTechnique
        self.textReport = textReport
    }
}

public final class LogicalTraceService {
    private let limits: EvaluationLimits

    public init(limits: EvaluationLimits = EvaluationLimits()) {
        self.limits = limits
    }

    public func traceSolution(
        puzzle: [Int],
        type: GameType,
        distinguishNakedSingles: Bool = false
    ) throws -> TraceSummary {
        let geometry = try ClassicGameTypes.geometryOf(type)
        let rater = LogicalRater(limits: limits)
        let rating = try rater.rateThrowing(
            board: puzzle,
            geometry: geometry,
            distinguishNakedSingles: distinguishNakedSingles,
            captureSteps: true
        )
        switch rating {
        case .rated(let report, _), .alreadySolved(let report):
            return buildSummary(
                title: "\(type.displayName) Logical Trace",
                report: report,
                ratingsReport: report
            )
        case .beyondSupported(let report):
            return buildSummary(
                title: "\(type.displayName) Stalled Trace",
                report: report,
                ratingsReport: report
            )
        case .contradiction(let report):
            return buildSummary(
                title: "\(type.displayName) Contradiction Trace",
                report: report,
                ratingsReport: report
            )
        case .invalidInput(let reason):
            throw IllegalArgumentException("Invalid board input: \(reason)")
        }
    }

    private func buildSummary(
        title: String,
        report: LogicReport,
        ratingsReport: LogicReport
    ) -> TraceSummary {
        var countsByTech: [(Technique, Int)] = []
        for tech in Technique.allCases {
            let c = report.uses(tech)
            if c > 0 {
                countsByTech.append((tech, c))
            }
        }
        countsByTech.sort { lhs, rhs in
            if lhs.1 != rhs.1 { return lhs.1 > rhs.1 }
            return RatingPolicy.weight(lhs.0) > RatingPolicy.weight(rhs.0)
        }
        let maxTech: Technique? = countsByTech.max { a, b in
            RatingPolicy.weight(a.0) < RatingPolicy.weight(b.0)
        }?.0

        var lines = [String]()
        lines.append("=== \(title) ===")
        lines.append("Tier: \(report.tier.rawValue) | Status: \(report.status.rawValue)")
        lines.append("Moves: \(report.moveCount) | Effort: \(report.effortScore) | Remaining: \(report.remainingCells)")
        if !countsByTech.isEmpty {
            let techLine = countsByTech.map { "\($0.0.rawValue)x\($0.1)" }.joined(separator: ", ")
            lines.append("Techniques: \(techLine)")
        }
        for (idx, step) in report.steps.enumerated() {
            let stepDesc = formatStep(step, index: idx + 1)
            lines.append(stepDesc)
        }
        let text = lines.joined(separator: "\n")
        return TraceSummary(
            title: title,
            status: ratingsReport.status,
            finalTier: ratingsReport.tier,
            moveCount: ratingsReport.moveCount,
            effortScore: ratingsReport.effortScore,
            remainingCells: ratingsReport.remainingCells,
            maxTechnique: maxTech,
            textReport: text
        )
    }

    private func formatStep(_ step: LogicalStep, index: Int) -> String {
        let n = step.boardSize
        func coord(_ cell: Int) -> String {
            "R\(cell / n + 1)C\(cell % n + 1)"
        }
        let placements = step.placements.map { "\(coord($0.cell))=\($0.value)" }.joined(separator: ", ")
        let elims = step.eliminations.map { "(\(coord($0.cell)),\($0.value))" }.joined(separator: ", ")
        var desc = "#\(index) [\(step.technique.rawValue)]"
        if !placements.isEmpty {
            desc += " Place: \(placements)."
        }
        if !elims.isEmpty {
            desc += " Eliminate: \(elims)."
        }
        if !step.symbols.isEmpty {
            desc += " Symbols: \(step.symbols.map(String.init).joined(separator: ","))."
        }
        return desc
    }

    public func verifyStepSoundness(
        puzzle: [Int],
        type: GameType
    ) throws -> Bool {
        let geometry = try ClassicGameTypes.geometryOf(type)
        let rater = LogicalRater(limits: limits)
        var allSound = true
        _ = try rater.rateObserved(
            board: puzzle,
            geometry: geometry,
            distinguishNakedSingles: false,
            captureSteps: true,
            checkpoint: {}
        ) { _, step, boardAfter, masksAfter in
            let n = geometry.size
            // Every placed digit must have zero candidate mask afterwards and match boardAfter
            for p in step.placements {
                let idx = p.cell
                if idx < 0 || idx >= boardAfter.count {
                    allSound = false
                    continue
                }
                if boardAfter[idx] != p.value || masksAfter[idx] != 0 {
                    allSound = false
                }
                if idx / n != p.cell / n || idx % n != p.cell % n {
                    allSound = false
                }
            }
            // Every eliminated candidate must be absent from masksAfter
            for e in step.eliminations {
                if e.cell >= 0 && e.cell < masksAfter.count {
                    if (masksAfter[e.cell] & bit(e.value)) != 0 {
                        allSound = false
                    }
                } else {
                    allSound = false
                }
            }
        }
        return allSound
    }
}

// MARK: - Smart Hint Walkthrough Validation

public struct HintVerificationResult: Equatable, Sendable {
    public let isSound: Bool
    public let hasGuide: Bool
    public let hasActionableMove: Bool
    public let guideTitle: String
    public let issues: [String]

    public init(
        isSound: Bool,
        hasGuide: Bool,
        hasActionableMove: Bool,
        guideTitle: String,
        issues: [String]
    ) {
        self.isSound = isSound
        self.hasGuide = hasGuide
        self.hasActionableMove = hasActionableMove
        self.guideTitle = guideTitle
        self.issues = issues
    }
}

public final class SmartHintVerifier {
    private let engine: SmartHintEngine

    public init(limits: EvaluationLimits = EvaluationLimits()) {
        self.engine = SmartHintEngine(limits: limits)
    }

    public func verify(
        type: GameType,
        board: [[Cell]],
        solution: [[Cell]],
        notes: [Note] = [],
        settings: HintSettings = HintSettings(),
        selected: Cell? = nil,
        cages: [Cage] = []
    ) -> HintVerificationResult {
        let hint = engine.find(
            type: type,
            board: board,
            solution: solution,
            notes: notes,
            settings: settings,
            selected: selected,
            cages: cages
        )
        return inspectHint(hint: hint, type: type, board: board, solution: solution, notes: notes)
    }

    public func inspectHint(
        hint: SmartHint,
        type: GameType,
        board: [[Cell]],
        solution: [[Cell]],
        notes: [Note]
    ) -> HintVerificationResult {
        var issues = [String]()
        let builder = HintGuideBuilder(type: type, grid: board, notes: notes)
        let guide = builder.build(hint)
        if guide == nil {
            if let unav = hint as? SmartHintUnavailable {
                return HintVerificationResult(
                    isSound: true,
                    hasGuide: false,
                    hasActionableMove: false,
                    guideTitle: unav.rawValue,
                    issues: []
                )
            }
            issues.append("Missing guide for actionable hint")
            return HintVerificationResult(
                isSound: false,
                hasGuide: false,
                hasActionableMove: false,
                guideTitle: "",
                issues: issues
            )
        }
        let g = guide!
        if g.look.text.isEmpty || g.reason.text.isEmpty || g.move.text.isEmpty {
            issues.append("Guide frame has empty text")
        }
        var actionable = false
        let n = type.size
        let answer = solution.flatMap { $0.map(\.value) }
        if let corr = hint as? SmartHintCorrection {
            actionable = true
            if corr.wrong.cell >= 0 && corr.wrong.cell < answer.count && corr.wrong.value == answer[corr.wrong.cell] {
                issues.append("Correction target matches solution")
            }
        } else if let ded = hint as? SmartHintDeduction {
            for p in ded.step.placements {
                if p.cell < 0 || p.cell >= answer.count || answer[p.cell] != p.value {
                    issues.append("Placement contradicts solution at cell \(p.cell)")
                }
            }
            for e in ded.step.eliminations {
                if e.cell >= 0 && e.cell < answer.count && answer[e.cell] == e.value {
                    issues.append("Elimination removes true solution digit at cell \(e.cell)")
                }
            }
            if let placement = ded.placement {
                actionable = true
                // Verify placement row/col bounds
                let r = placement.cell / n
                let c = placement.cell % n
                if r < 0 || r >= n || c < 0 || c >= n {
                    issues.append("Placement coordinates out of bounds")
                }
            } else if !ded.removals.isEmpty {
                actionable = true
                let updatedNotes = ded.updateNotes(notes)
                if updatedNotes.contains(where: { $0.row < 0 || $0.row >= n || $0.col < 0 || $0.col >= n }) {
                    issues.append("Updated notes contain out-of-bounds cell")
                }
            } else {
                issues.append("Deduction has no placement or elimination")
            }
        }
        return HintVerificationResult(
            isSound: issues.isEmpty,
            hasGuide: true,
            hasActionableMove: actionable,
            guideTitle: g.title,
            issues: issues
        )
    }

    public func solveEntirePuzzleWithHints(
        givens: [Int],
        type: GameType,
        settings: HintSettings = HintSettings(),
        cageSeed: UInt64? = nil
    ) throws -> (solved: Bool, stepsApplied: Int, techniquesUsed: Set<String>) {
        let parser = SudokuParser()
        let boardStr = parser.boardToString(board: givens)
        var board = try parser.parseBoard(board: boardStr, gameType: type)
        let solveRes = SudokuSolver.solve(board: givens, type: type)
        guard case .success(let solutionArray, let count) = solveRes, count == 1 else {
            return (false, 0, [])
        }
        let solution = try parser.parseBoard(board: parser.boardToString(board: solutionArray), gameType: type)
        var cages = [Cage]()
        if type.isKiller {
            cages = CageGenerator(
                board: solution,
                type: type,
                random: SeededRandom(seed: cageSeed ?? 12345)
            ).generate(minSize: 2, maxSize: 5)
        }
        var applied = 0
        var techniques = Set<String>()
        for _ in 0..<(type.size * type.size * 2) {
            let hint = engine.find(
                type: type,
                board: board,
                solution: solution,
                notes: [],
                settings: settings,
                selected: nil,
                cages: cages
            )
            if hint is SmartHintUnavailable { break }
            if let corr = hint as? SmartHintCorrection {
                board[corr.wrong.cell / type.size][corr.wrong.cell % type.size].value = 0
                applied += 1
                techniques.insert("CORRECTION")
            } else if let ded = hint as? SmartHintDeduction {
                if let p = ded.placement {
                    board[p.cell / type.size][p.cell % type.size].value = p.value
                    applied += 1
                    if let s = ded.step as? LogicalStep {
                        techniques.insert(s.technique.rawValue)
                    } else if ded.step is CageStep {
                        techniques.insert("CAGE")
                    } else if ded.step is ForcingChain {
                        techniques.insert("FORCING_CHAIN")
                    }
                } else if let step = ded.step as? LogicalStep {
                    // Reduce candidates/hint loop: apply placement if any, otherwise break to avoid loop
                    techniques.insert(step.technique.rawValue)
                    break
                } else {
                    break
                }
            }
        }
        let solved = GameReplayEngine.matchesSolution(board: board, solution: solution)
        return (solved, applied, techniques)
    }
}

// MARK: - Generation Benchmark & Profile Diagnostics

public struct GenerationBenchmarkSample: Equatable, Sendable {
    public let type: GameType
    public let requestedDifficulty: GameDifficulty
    public let producedDifficulty: GameDifficulty
    public let emptyCellCount: Int
    public let elapsedMilliseconds: Double
    public let effortScore: Int?
    public let ratingTier: LogicTier?
    public let cageCount: Int

    public init(
        type: GameType,
        requestedDifficulty: GameDifficulty,
        producedDifficulty: GameDifficulty,
        emptyCellCount: Int,
        elapsedMilliseconds: Double,
        effortScore: Int?,
        ratingTier: LogicTier?,
        cageCount: Int
    ) {
        self.type = type
        self.requestedDifficulty = requestedDifficulty
        self.producedDifficulty = producedDifficulty
        self.emptyCellCount = emptyCellCount
        self.elapsedMilliseconds = elapsedMilliseconds
        self.effortScore = effortScore
        self.ratingTier = ratingTier
        self.cageCount = cageCount
    }
}

public final class GenerationBenchmarkRunner {
    private let controller: ClassicPuzzleController
    private let generator: GamePuzzleGenerator

    public init(seed: UInt64 = 20250101) {
        let ctrl = ClassicPuzzleController(random: SeededRandom(seed: seed), maxGenerationMillis: 8_000)
        self.controller = ctrl
        self.generator = GamePuzzleGenerator(classicalController: ctrl)
    }

    public func runSample(
        type: GameType,
        difficulty: GameDifficulty
    ) throws -> GenerationBenchmarkSample {
        let start = DispatchTime.now().uptimeNanoseconds
        let puzzle = try generator.generateSync(type: type, targetDifficulty: difficulty)
        let end = DispatchTime.now().uptimeNanoseconds
        let ms = Double(end - start) / 1_000_000.0
        let empties = puzzle.puzzle.filter { $0 == 0 }.count
        return GenerationBenchmarkSample(
            type: type,
            requestedDifficulty: difficulty,
            producedDifficulty: puzzle.difficulty,
            emptyCellCount: empties,
            elapsedMilliseconds: ms,
            effortScore: puzzle.ratingMetadata?.effortScore,
            ratingTier: puzzle.ratingMetadata?.tier,
            cageCount: puzzle.killerCages?.count ?? 0
        )
    }

    public func runSuite(
        cases: [(GameType, GameDifficulty)]
    ) -> (samples: [GenerationBenchmarkSample], failures: Int) {
        var samples = [GenerationBenchmarkSample]()
        var failures = 0
        for (type, diff) in cases {
            if let sample = try? runSample(type: type, difficulty: diff) {
                samples.append(sample)
            } else {
                failures += 1
            }
        }
        return (samples, failures)
    }

    public func summarize(_ samples: [GenerationBenchmarkSample]) -> String {
        guard !samples.isEmpty else { return "No benchmark samples" }
        var lines = ["Generation Benchmark Summary (\(samples.count) samples)"]
        let grouped = Dictionary(grouping: samples) { "\($0.type.displayName) / \($0.requestedDifficulty.displayName)" }
        for key in grouped.keys.sorted() {
            let items = grouped[key] ?? []
            let avgMs = items.map(\.elapsedMilliseconds).reduce(0, +) / Double(items.count)
            let avgHoles = Double(items.map(\.emptyCellCount).reduce(0, +)) / Double(items.count)
            let avgScore = items.compactMap(\.effortScore)
            let scoreStr = avgScore.isEmpty ? "n/a" : String(Int(Double(avgScore.reduce(0, +)) / Double(avgScore.count)))
            lines.append(String(format: "- %@: n=%d, avg=%.1fms, holes=%.1f, effort=%@", key, items.count, avgMs, avgHoles, scoreStr))
        }
        return lines.joined(separator: "\n")
    }
}

// MARK: - Puzzle Symmetry & Transformation Utilities

public struct BoardTransformationResult: Equatable, Sendable {
    public let givens: [Int]
    public let solution: [Int]
    public let cages: [Cage]?

    public init(givens: [Int], solution: [Int], cages: [Cage]? = nil) {
        self.givens = givens
        self.solution = solution
        self.cages = cages
    }
}

public enum BoardTransformer {
    public static func rotate90Clockwise(_ board: [Int], type: GameType) -> [Int]? {
        let n = type.size
        guard board.count == n * n else { return nil }
        var out = [Int](repeating: 0, count: n * n)
        for r in 0..<n {
            for c in 0..<n {
                let nr = c
                let nc = n - 1 - r
                out[nr * n + nc] = board[r * n + c]
            }
        }
        return out
    }

    public static func rotate180(_ board: [Int], type: GameType) -> [Int]? {
        rotate90Clockwise(rotate90Clockwise(board, type: type) ?? [], type: type)
    }

    public static func rotate270Clockwise(_ board: [Int], type: GameType) -> [Int]? {
        rotate90Clockwise(rotate90Clockwise(rotate90Clockwise(board, type: type) ?? [], type: type) ?? [], type: type)
    }

    public static func transpose(_ board: [Int], type: GameType) -> [Int]? {
        let n = type.size
        guard board.count == n * n else { return nil }
        var out = [Int](repeating: 0, count: n * n)
        for r in 0..<n {
            for c in 0..<n {
                out[c * n + r] = board[r * n + c]
            }
        }
        return out
    }

    public static func reflectHorizontal(_ board: [Int], type: GameType) -> [Int]? {
        let n = type.size
        guard board.count == n * n else { return nil }
        var out = [Int](repeating: 0, count: n * n)
        for r in 0..<n {
            for c in 0..<n {
                out[r * n + (n - 1 - c)] = board[r * n + c]
            }
        }
        return out
    }

    public static func reflectVertical(_ board: [Int], type: GameType) -> [Int]? {
        let n = type.size
        guard board.count == n * n else { return nil }
        var out = [Int](repeating: 0, count: n * n)
        for r in 0..<n {
            for c in 0..<n {
                out[(n - 1 - r) * n + c] = board[r * n + c]
            }
        }
        return out
    }

    public static func relabelDigits(_ board: [Int], type: GameType, mapping: [Int: Int]) -> [Int]? {
        let n = type.size
        guard board.count == n * n else { return nil }
        var out = [Int](repeating: 0, count: n * n)
        for i in 0..<board.count {
            let v = board[i]
            if v == 0 {
                out[i] = 0
            } else {
                guard let mapped = mapping[v], mapped >= 1 && mapped <= n else { return nil }
                out[i] = mapped
            }
        }
        return out
    }

    public static func transformBoard(
        givens: [Int],
        solution: [Int],
        type: GameType,
        cages: [Cage]? = nil,
        operation: (Int, Int) -> (Int, Int)
    ) -> BoardTransformationResult? {
        let n = type.size
        guard givens.count == n * n, solution.count == n * n else { return nil }
        var newGivens = [Int](repeating: 0, count: n * n)
        var newSolution = [Int](repeating: 0, count: n * n)
        for r in 0..<n {
            for c in 0..<n {
                let (nr, nc) = operation(r, c)
                guard nr >= 0, nr < n, nc >= 0, nc < n else { return nil }
                let oldIdx = r * n + c
                let newIdx = nr * n + nc
                newGivens[newIdx] = givens[oldIdx]
                newSolution[newIdx] = solution[oldIdx]
            }
        }
        let newCages: [Cage]? = cages.map { list in
            list.map { cage in
                let moved = cage.cells.map { cell -> Cell in
                    let (nr, nc) = operation(cell.row, cell.col)
                    return Cell(nr, nc, value: cell.value)
                }.sorted { ($0.row, $0.col) < ($1.row, $1.col) }
                return Cage(id: cage.id, sum: cage.sum, cells: moved)
            }
        }
        return BoardTransformationResult(givens: newGivens, solution: newSolution, cages: newCages)
    }
}
