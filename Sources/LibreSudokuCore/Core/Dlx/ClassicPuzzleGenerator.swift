// SPDX-License-Identifier: GPL-3.0-only
import Foundation

public final class GeneratedGrid {
    private let puzzleData: [Int]
    private let solutionData: [Int]
    public let uniquenessChecks: Int
    public let searchNodes: Int64
    public let provenBySingles: Bool

    public var puzzle: [Int] { puzzleData }
    public var solution: [Int] { solutionData }
    public var emptyCells: Int { puzzleData.filter { $0 == 0 }.count }

    public init(
        puzzle: [Int],
        solution: [Int],
        uniquenessChecks: Int,
        searchNodes: Int64,
        provenBySingles: Bool = false
    ) {
        self.puzzleData = puzzle
        self.solutionData = solution
        self.uniquenessChecks = uniquenessChecks
        self.searchNodes = searchNodes
        self.provenBySingles = provenBySingles
    }
}

public enum ClassicPuzzleGenerator {
    public static func generate(
        geometry: SudokuGeometry,
        targetEmptyCells: Int,
        random: SeededRandom = SeededRandom(seed: UInt64.random(in: 1...UInt64.max)),
        topK: Int = 4,
        maxSearchNodesPerCheck: Int64 = DlxEngine.defaultNodeLimit,
        checkpoint: @escaping () -> Void = {}
    ) throws -> GeneratedGrid {
        try generateInternal(
            geometry: geometry,
            targetEmptyCells: targetEmptyCells,
            random: random,
            topK: topK,
            maxSearchNodesPerCheck: maxSearchNodesPerCheck,
            checkpoint: checkpoint,
            alternativeCheck: true
        )
    }

    public static func generateInternal(
        geometry: SudokuGeometry,
        targetEmptyCells: Int,
        random: SeededRandom,
        topK: Int,
        maxSearchNodesPerCheck: Int64,
        checkpoint: @escaping () -> Void,
        alternativeCheck: Bool
    ) throws -> GeneratedGrid {
        guard targetEmptyCells >= 0 && topK > 0 && maxSearchNodesPerCheck > 0 else {
            throw IllegalArgumentException("Invalid generation parameters")
        }
        checkpoint()
        let topology = Topology.of(geometry)
        let cells = geometry.cellCount
        let target = min(targetEmptyCells, cells)
        let k = min(topK, cells)
        var rng = random
        let engine = DlxEngine(
            boardSize: geometry.size,
            gridSizeRow: geometry.boxHeight,
            gridSizeCol: geometry.boxWidth,
            random: rng,
            buildCheckpoint: checkpoint
        )
        guard try engine.solve(
            initialBoard: [Int](repeating: 0, count: cells),
            maxSolutions: 1,
            checkpoint: checkpoint,
            maxSearchNodes: maxSearchNodesPerCheck
        ) == 1 else {
            throw IllegalArgumentException("Empty board must have a solution")
        }
        let solution = engine.solvedBoard
        var board = solution
        var nodes = engine.searchNodes
        var checks = 0
        if target == 0 {
            return GeneratedGrid(puzzle: board, solution: solution, uniquenessChecks: checks, searchNodes: nodes)
        }

        let removal: ClueRemovalCheck? = alternativeCheck
            ? ClueRemovalCheck(
                topology: topology,
                solution: solution,
                layout: engine.layout,
                nodeLimit: maxSearchNodesPerCheck,
                checkpoint: checkpoint
            )
            : nil

        var canRemove = [Bool](repeating: true, count: cells)
        var filledPeers = [Int](repeating: 0, count: cells)
        for i in 0..<cells {
            filledPeers[i] = topology.peers[i].count
        }
        var indices = [Int](repeating: 0, count: k)
        var weights = [Int](repeating: 0, count: k)
        var order = Array(0..<cells)
        var holes = 0
        var preferSparse = false

        while holes < target {
            checkpoint()
            order.shuffle(with: &rng)

            var pool = 0
            for cell in order {
                if !canRemove[cell] { continue }
                let weight = preferSparse
                    ? (topology.peers[cell].count - filledPeers[cell])
                    : (filledPeers[cell] * 10 + rng.nextInt(upperBound: 10))
                if pool == k && weight <= weights[k - 1] { continue }
                if pool < k { pool += 1 }
                var at = pool - 1
                while at > 0 && weights[at - 1] < weight {
                    weights[at] = weights[at - 1]
                    indices[at] = indices[at - 1]
                    at -= 1
                }
                weights[at] = weight
                indices[at] = cell
            }

            if pool == 0 { break }
            if pool > 1 {
                for i in stride(from: pool - 1, through: 1, by: -1) {
                    let j = rng.nextInt(upperBound: i + 1)
                    if i != j {
                        indices.swapAt(i, j)
                    }
                }
            }

            var removedAny = false
            for i in 0..<pool {
                checkpoint()
                let cell = indices[i]
                canRemove[cell] = false
                let accept: Bool
                if let removal = removal {
                    accept = try removal.remove(cell)
                    nodes += removal.nodes
                } else {
                    board[cell] = 0
                    let count = try engine.solve(
                        initialBoard: board,
                        maxSolutions: 2,
                        checkpoint: checkpoint,
                        maxSearchNodes: maxSearchNodesPerCheck,
                        saveFirstSolution: false
                    )
                    nodes += engine.searchNodes
                    switch count {
                    case 1: accept = true
                    case 2: accept = false
                    default:
                        throw IllegalArgumentException("Lost the known solution; count=\(count)")
                    }
                }
                checks += 1
                board[cell] = accept ? 0 : solution[cell]

                if accept {
                    holes += 1
                    removedAny = true
                    preferSparse = false
                    for peer in topology.peers[cell] {
                        filledPeers[peer] -= 1
                    }
                    break
                }
            }
            if !removedAny { preferSparse = true }
        }
        checkpoint()
        return GeneratedGrid(
            puzzle: board,
            solution: solution,
            uniquenessChecks: checks,
            searchNodes: nodes,
            provenBySingles: removal?.singlesOnly == true
        )
    }
}

public enum RemovalOrder: String, Sendable {
    case topK
    case shuffled
    case choiceTwo
}

public struct RemovalPlan: Equatable, Sendable {
    public let range: ClosedRange<Int>
    public let order: RemovalOrder

    public init(range: ClosedRange<Int>, order: RemovalOrder = .topK) {
        self.range = range
        self.order = order
    }
}

public final class GenerationProfile {
    private let ranges: [GameDifficulty: ClosedRange<Int>]
    public let topK: Int
    private let attemptLimits: [GameDifficulty: Int]
    private let classicSearch: [GameDifficulty: RemovalPlan]

    public init(
        ranges: [GameDifficulty: ClosedRange<Int>],
        topK: Int = 4,
        attemptLimits: [GameDifficulty: Int] = [:],
        classicSearch: [GameDifficulty: RemovalPlan] = [:]
    ) {
        precondition(topK > 0)
        self.ranges = ranges
        self.topK = topK
        self.attemptLimits = attemptLimits
        self.classicSearch = classicSearch
    }

    public func range(difficulty: GameDifficulty) -> ClosedRange<Int> {
        plan(difficulty: difficulty, killerBase: false).range
    }

    public func plan(difficulty: GameDifficulty, killerBase: Bool) -> RemovalPlan {
        if !killerBase, let specific = classicSearch[difficulty] {
            return specific
        }
        guard let baseRange = ranges[difficulty] else {
            preconditionFailure("No generation profile for difficulty \(difficulty)")
        }
        return RemovalPlan(range: baseRange)
    }

    public func attemptLimit(difficulty: GameDifficulty) -> Int {
        attemptLimits[difficulty] ?? 250
    }
}

public enum ClassicGenerationProfiles {
    public static func forType(_ type: GameType) throws -> GenerationProfile {
        let ranges: [ClosedRange<Int>]
        switch type {
        case .default6x6:
            ranges = [8...14, 12...16, 23...26, 36...36, 36...36, 18...18]
        case .default9x9:
            ranges = [20...34, 34...43, 48...56, 46...56, 52...62, 45...45]
        case .default12x12:
            ranges = [40...60, 55...75, 72...94, 88...108, 100...120, 85...85]
        default:
            throw IllegalArgumentException("An explicit classical generation profile is required for \(type)")
        }
        let difficulties: [GameDifficulty] = [
            .simple, .easy, .moderate, .hard, .challenge, .unspecified
        ]
        var map: [GameDifficulty: ClosedRange<Int>] = [:]
        for (d, r) in zip(difficulties, ranges) {
            map[d] = r
        }
        let topK = type == .default6x6 ? 36 : 4
        let limits: [GameDifficulty: Int] = type == .default6x6 ? [.challenge: 1000] : [:]
        let classicSearch: [GameDifficulty: RemovalPlan]
        switch type {
        case .default6x6:
            classicSearch = [.challenge: RemovalPlan(range: 36...36, order: .choiceTwo)]
        case .default9x9:
            classicSearch = [
                .moderate: RemovalPlan(range: 56...56, order: .shuffled),
                .hard: RemovalPlan(range: 53...57, order: .shuffled),
                .challenge: RemovalPlan(range: 57...57, order: .shuffled),
            ]
        default:
            classicSearch = [:]
        }
        return GenerationProfile(
            ranges: map,
            topK: topK,
            attemptLimits: limits,
            classicSearch: classicSearch
        )
    }
}

public enum DlxGenerator {
    public final class Search {
        private let type: GameType
        private let plan: RemovalPlan
        private let topK: Int
        private var rng: SeededRandom
        private let nodeLimit: Int64
        private let checkpoint: () -> Void
        private var passes: ShuffledClueRemoval?

        public init(
            type: GameType,
            plan: RemovalPlan,
            topK: Int,
            random: SeededRandom,
            nodeLimit: Int64,
            checkpoint: @escaping () -> Void
        ) {
            self.type = type
            self.plan = plan
            self.topK = topK
            self.rng = random
            self.nodeLimit = nodeLimit
            self.checkpoint = checkpoint
        }

        private func target() -> Int {
            let range = plan.range
            if range.lowerBound == range.upperBound { return range.lowerBound }
            return rng.nextInt(in: range)
        }

        public func next(skipSingles: Bool) throws -> GeneratedGrid? {
            if plan.order == .topK {
                let puzzle = try DlxGenerator.generateWithSolution(
                    type: type,
                    targetEmptyCells: target(),
                    random: rng,
                    topK: topK,
                    maxSearchNodesPerCheck: nodeLimit,
                    checkpoint: checkpoint
                )
                return (skipSingles && puzzle.provenBySingles) ? nil : puzzle
            }
            let current: ShuffledClueRemoval
            if let existing = passes {
                current = existing
            } else {
                current = try ShuffledClueRemoval(
                    geometry: ClassicGameTypes.geometryOf(type),
                    target: target(),
                    order: plan.order,
                    random: rng,
                    nodeLimit: nodeLimit,
                    checkpoint: checkpoint
                )
            }
            let candidate = try current.next(skipSingles: skipSingles, checkpoint: checkpoint)
            passes = current.hasNext ? current : nil
            return candidate
        }

        public func discardSolution() {
            passes = nil
        }
    }

    public static func generate(
        type: GameType,
        targetEmptyCells: Int,
        random: SeededRandom = SeededRandom(seed: UInt64.random(in: 1...UInt64.max)),
        topK: Int = 4
    ) throws -> [Int] {
        try generateWithSolution(
            type: type,
            targetEmptyCells: targetEmptyCells,
            random: random,
            topK: topK
        ).puzzle
    }

    public static func generateWithSolution(
        type: GameType,
        targetEmptyCells: Int,
        random: SeededRandom = SeededRandom(seed: UInt64.random(in: 1...UInt64.max)),
        topK: Int = 4,
        maxSearchNodesPerCheck: Int64 = DlxEngine.defaultNodeLimit,
        checkpoint: @escaping () -> Void = {}
    ) throws -> GeneratedGrid {
        try ClassicPuzzleGenerator.generate(
            geometry: ClassicGameTypes.geometryOf(type),
            targetEmptyCells: targetEmptyCells,
            random: random,
            topK: topK,
            maxSearchNodesPerCheck: maxSearchNodesPerCheck,
            checkpoint: checkpoint
        )
    }
}
