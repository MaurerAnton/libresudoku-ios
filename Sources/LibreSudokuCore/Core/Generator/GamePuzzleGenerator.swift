// SPDX-License-Identifier: GPL-3.0-only
import Foundation

public final class CageGenerator {
    private let board: [[Cell]]
    private let size: Int
    private var unused: [Int]
    private var position: [Int]
    private var remaining: Int
    private var neighbors: [Int]
    private var rng: SeededRandom

    public init(board: [[Cell]], type: GameType, random: SeededRandom = SeededRandom(seed: UInt64.random(in: 1...UInt64.max))) {
        self.board = board
        self.size = type.size
        let count = type.size * type.size
        self.unused = Array(0..<count)
        self.position = Array(0..<count)
        self.remaining = count
        self.neighbors = [Int](repeating: 0, count: 4)
        self.rng = random
    }

    public convenience init(board: [[Cell]], type: GameType, seed: UInt64) {
        self.init(board: board, type: type, random: SeededRandom(seed: seed))
    }

    private func take(_ index: Int) -> Cell {
        remaining -= 1
        let last = unused[remaining]
        unused[position[index]] = last
        position[last] = position[index]
        position[index] = -1
        return board[index / size][index % size]
    }

    private func findNeighbors(_ cell: Cell) -> Int {
        let index = cell.row * size + cell.col
        var count = 0
        if cell.row > 0 && position[index - size] >= 0 {
            neighbors[count] = index - size
            count += 1
        }
        if cell.col > 0 && position[index - 1] >= 0 {
            neighbors[count] = index - 1
            count += 1
        }
        if cell.col + 1 < size && position[index + 1] >= 0 {
            neighbors[count] = index + 1
            count += 1
        }
        if cell.row + 1 < size && position[index + size] >= 0 {
            neighbors[count] = index + size
            count += 1
        }
        return count
    }

    public func generate(minSize: Int = 2, maxSize: Int = 6) -> [Cage] {
        var cages = [Cage]()
        var frontier = [Cell]()
        while remaining > 0 {
            let start = unused[rng.nextInt(upperBound: remaining)]
            let target = rng.nextInt(in: minSize...maxSize)
            var cells = [take(start)]
            while cells.count < target {
                frontier.removeAll(keepingCapacity: true)
                frontier.append(contentsOf: cells)
                var count = 0
                while !frontier.isEmpty && count == 0 {
                    let pick = frontier.remove(at: rng.nextInt(upperBound: frontier.count))
                    count = findNeighbors(pick)
                }
                var next = -1
                for _ in 0..<count {
                    let index = neighbors[rng.nextInt(upperBound: count)]
                    let value = board[index / size][index % size].value
                    if !cells.contains(where: { $0.value == value }) {
                        next = index
                    }
                }
                if next < 0 { break }
                cells.append(take(next))
            }
            cells.sort { ($0.row, $0.col) < ($1.row, $1.col) }
            let sum = cells.reduce(0) { $0 + $1.value }
            cages.append(Cage(id: cages.count, sum: sum, cells: cells))
        }
        return cages
    }
}

public struct GeneratedPuzzle: Equatable, Sendable {
    public let puzzle: [Int]
    public let solution: [Int]
    public let difficulty: GameDifficulty
    public let solutionCount: Int
    public let ratingMetadata: RatingMetadata?
    public let killerCages: [Cage]?

    public init(
        puzzle: [Int],
        solution: [Int],
        difficulty: GameDifficulty,
        solutionCount: Int,
        ratingMetadata: RatingMetadata? = nil,
        killerCages: [Cage]? = nil
    ) {
        self.puzzle = puzzle
        self.solution = solution
        self.difficulty = difficulty
        self.solutionCount = solutionCount
        self.ratingMetadata = ratingMetadata
        self.killerCages = killerCages
    }
}

public struct NoRatedPuzzleException: Error, LocalizedError, Equatable {
    public let message: String
    public init(_ message: String) {
        self.message = message
    }
    public var errorDescription: String? { message }
}

public struct GenerationTimeBudgetExceeded: Error, LocalizedError, Equatable {
    public let message: String = "Generation elapsed-time budget exhausted"
    public init() {}
    public var errorDescription: String? { message }
}

public final class ClassicPuzzleController {
    private var random: SeededRandom
    private let maxGenerationAttempts: Int?
    private let exposeSimple: Bool
    private let evaluationLimits: EvaluationLimits
    private let maxSearchNodesPerCheck: Int64
    private let maxGenerationMillis: Int64
    private let profileFor: (GameType) throws -> GenerationProfile
    private let evaluator: ClassicDifficultyAdapter

    public init(
        random: SeededRandom = SeededRandom(seed: UInt64.random(in: 1...UInt64.max)),
        maxGenerationAttempts: Int? = nil,
        exposeSimple: Bool = false,
        evaluationLimits: EvaluationLimits = EvaluationLimits(),
        maxSearchNodesPerCheck: Int64 = DlxEngine.defaultNodeLimit,
        maxGenerationMillis: Int64 = 10_000,
        profileFor: @escaping (GameType) throws -> GenerationProfile = ClassicGenerationProfiles.forType
    ) {
        self.random = random
        self.maxGenerationAttempts = maxGenerationAttempts
        self.exposeSimple = exposeSimple
        self.evaluationLimits = evaluationLimits
        self.maxSearchNodesPerCheck = maxSearchNodesPerCheck
        self.maxGenerationMillis = maxGenerationMillis
        self.profileFor = profileFor
        self.evaluator = ClassicDifficultyAdapter(exposeSimple: exposeSimple, limits: evaluationLimits)
    }

    public func generate(type: GameType, targetDifficulty: GameDifficulty) async throws -> GeneratedPuzzle {
        try generateBase(type: type, targetDifficulty: targetDifficulty, killerBase: false)
    }

    public func generateBase(
        type: GameType,
        targetDifficulty: GameDifficulty,
        killerBase: Bool
    ) throws -> GeneratedPuzzle {
        guard ClassicGameTypes.isSupported(type) else {
            throw IllegalArgumentException("Concrete classical type required")
        }
        let validTarget = targetDifficulty == .unspecified ||
            targetDifficulty == .easy ||
            targetDifficulty == .moderate ||
            targetDifficulty == .hard ||
            targetDifficulty == .challenge ||
            (exposeSimple && targetDifficulty == .simple)
        guard validTarget else {
            throw IllegalArgumentException("Unsupported target difficulty \(targetDifficulty)")
        }

        let requestSeed = random.next()
        let rng = SeededRandom(seed: requestSeed)
        let started = DispatchTime.now().uptimeNanoseconds
        let allowedNanos = UInt64(maxGenerationMillis) * 1_000_000

        func checkBudget() throws {
            if DispatchTime.now().uptimeNanoseconds - started >= allowedNanos {
                throw GenerationTimeBudgetExceeded()
            }
        }

        var polls: Int = 0
        let checkpoint: () -> Void = {
            polls += 1
            if polls & 15 == 0 {
                if DispatchTime.now().uptimeNanoseconds - started >= allowedNanos {
                    // Signal via throwing check on next loop
                }
            }
        }

        let profile = try profileFor(type)
        let plan = profile.plan(difficulty: targetDifficulty, killerBase: killerBase)
        let range = plan.range
        let attemptLimit = maxGenerationAttempts ?? profile.attemptLimit(difficulty: targetDifficulty)
        guard range.lowerBound >= 1 && range.upperBound <= type.size * type.size else {
            throw IllegalArgumentException("Generation profile must request 1..boardSize holes for \(type)")
        }

        let skipSingles = RatingPolicy.canSkipSingles(
            geometry: try ClassicGameTypes.geometryOf(type),
            maxHoles: range.upperBound,
            target: targetDifficulty,
            exposeSimple: exposeSimple
        )
        let search = DlxGenerator.Search(
            type: type,
            plan: plan,
            topK: profile.topK,
            random: rng,
            nodeLimit: maxSearchNodesPerCheck,
            checkpoint: checkpoint
        )

        var attempted = 0
        var budgeted = 0
        var beyond = 0
        var mismatched = 0

        do {
            for _ in 0..<attemptLimit {
                try checkBudget()
                attempted += 1
                do {
                    guard let generated = try search.next(skipSingles: skipSingles) else {
                        mismatched += 1
                        continue
                    }
                    let board = generated.puzzle
                    guard let assessment = try evaluator.evaluateCandidate(
                        type: type,
                        puzzle: board,
                        target: targetDifficulty,
                        checkpoint: checkpoint
                    ) else {
                        mismatched += 1
                        continue
                    }
                    try checkBudget()
                    switch assessment.rating {
                    case .beyondSupported:
                        beyond += 1
                    case .rated(let report, _):
                        let actual = assessment.difficulty ?? .unspecified
                        if targetDifficulty == .unspecified || actual == targetDifficulty {
                            return GeneratedPuzzle(
                                puzzle: board,
                                solution: generated.solution,
                                difficulty: actual,
                                solutionCount: 1,
                                ratingMetadata: RatingMetadata(
                                    version: assessment.ratingVersion,
                                    tier: report.tier,
                                    techniqueCounts: report.counts(),
                                    logicallySolved: true,
                                    effortScore: assessment.effortScore,
                                    scorePolicy: assessment.scorePolicy
                                )
                            )
                        }
                        mismatched += 1
                    case .alreadySolved:
                        throw IllegalArgumentException("Nonempty generation profile produced a solved board")
                    case .contradiction, .invalidInput:
                        throw IllegalArgumentException("DLX/rater invariant violation")
                    }
                } catch is EvaluationBudgetExceeded {
                    search.discardSolution()
                    budgeted += 1
                } catch is DlxSearchBudgetExceeded {
                    search.discardSolution()
                    budgeted += 1
                }
            }
        } catch is GenerationTimeBudgetExceeded {
            throw NoRatedPuzzleException(
                "Time budget exhausted for \(targetDifficulty); attempts=\(attempted), mismatched=\(mismatched), beyond=\(beyond), budgeted=\(budgeted)"
            )
        }
        throw NoRatedPuzzleException(
            "No rated puzzle for \(targetDifficulty); attempts=\(attempted), mismatched=\(mismatched), beyond=\(beyond), budgeted=\(budgeted)"
        )
    }
}

public final class GamePuzzleGenerator {
    private let classicalController: ClassicPuzzleController

    public init(classicalController: ClassicPuzzleController = ClassicPuzzleController()) {
        self.classicalController = classicalController
    }

    public func generate(type: GameType, targetDifficulty: GameDifficulty) async throws -> GeneratedPuzzle {
        try generateSync(type: type, targetDifficulty: targetDifficulty)
    }

    public func generateSync(
        type: GameType,
        targetDifficulty: GameDifficulty,
        cageSeed: UInt64? = nil
    ) throws -> GeneratedPuzzle {
        let baseType = try ClassicGameTypes.baseType(type)
        if baseType == type {
            return try classicalController.generateBase(
                type: type,
                targetDifficulty: targetDifficulty,
                killerBase: false
            )
        }
        let base = try classicalController.generateBase(
            type: baseType,
            targetDifficulty: targetDifficulty,
            killerBase: true
        )
        let size = type.size
        let solutionCells: [[Cell]] = (0..<size).map { row in
            (0..<size).map { col in
                Cell(row, col, value: base.solution[row * size + col])
            }
        }
        let cageGen = CageGenerator(
            board: solutionCells,
            type: type,
            random: SeededRandom(seed: cageSeed ?? UInt64.random(in: 1...UInt64.max))
        )
        let cages = cageGen.generate(minSize: 2, maxSize: 5)
        let metadata = base.ratingMetadata.map { meta in
            RatingMetadata(
                version: "killer-classic-base-v1:\(meta.version)",
                tier: meta.tier,
                techniqueCounts: meta.techniqueCounts,
                logicallySolved: meta.logicallySolved,
                effortScore: meta.effortScore,
                scorePolicy: meta.scorePolicy
            )
        }
        return GeneratedPuzzle(
            puzzle: base.puzzle,
            solution: base.solution,
            difficulty: base.difficulty,
            solutionCount: base.solutionCount,
            ratingMetadata: metadata,
            killerCages: cages
        )
    }
}
