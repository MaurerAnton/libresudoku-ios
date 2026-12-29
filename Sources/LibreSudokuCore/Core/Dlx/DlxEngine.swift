// SPDX-License-Identifier: GPL-3.0-only
import Foundation

public struct SeededRandom: RandomNumberGenerator, Sendable {
    private var state: UInt64

    public init(seed: UInt64) {
        self.state = seed == 0 ? 0x9e3779b97f4a7c15 : seed
    }

    public init(seed: Int) {
        self.state = UInt64(bitPattern: Int64(seed)) &+ 0x9e3779b97f4a7c15
    }

    public mutating func next() -> UInt64 {
        state &+= 0x9e3779b97f4a7c15
        var z = state
        z = (z ^ (z >> 30)) &* 0xbf58476d1ce4e5b9
        z = (z ^ (z >> 27)) &* 0x94d049bb133111eb
        return z ^ (z >> 31)
    }

    public mutating func nextInt(upperBound: Int) -> Int {
        guard upperBound > 0 else { return 0 }
        let bound = UInt64(upperBound)
        let threshold = (0 &- bound) % bound
        while true {
            let r = next()
            if r >= threshold {
                return Int(r % bound)
            }
        }
    }

    public mutating func nextInt(in range: ClosedRange<Int>) -> Int {
        let span = range.upperBound - range.lowerBound + 1
        return range.lowerBound + nextInt(upperBound: max(1, span))
    }
}

public extension Array {
    mutating func shuffle(with rng: inout SeededRandom) {
        guard count > 1 else { return }
        for i in stride(from: count - 1, through: 1, by: -1) {
            let j = rng.nextInt(upperBound: i + 1)
            if i != j {
                swapAt(i, j)
            }
        }
    }
}

public struct DlxSearchBudgetExceeded: Error, LocalizedError, Equatable, Sendable {
    public let nodes: Int64
    public init(_ nodes: Int64) {
        self.nodes = nodes
    }
    public var errorDescription: String? {
        "DLX search node budget exhausted at \(nodes)"
    }
}

public final class DlxEngine {
    public static let defaultNodeLimit: Int64 = 2_000_000
    private static let covered = -1
    private static let layoutLock = NSLock()
    private static var layoutCache: [SudokuGeometry: Layout] = [:]

    public final class Layout {
        public let columns: [Int]
        public let bits: [Int]
        public let nodes: [Int]
        private var _solveOrder: [Int]?

        public var solveOrder: [Int] {
            if let existing = _solveOrder {
                return existing
            }
            var rng = SeededRandom(seed: 0)
            let computed = DlxEngine.shuffledOrder(choices: columns.count / 4, random: &rng, checkpoint: nil)
            _solveOrder = computed
            return computed
        }

        public init(geometry: SudokuGeometry, checkpoint: @escaping () -> Void = {}) {
            let n = geometry.size
            let cells = geometry.cellCount
            let totalNodes = cells * n * 4
            var cols = [Int](repeating: 0, count: totalNodes)
            var nodeBits = [Int](repeating: 0, count: totalNodes)
            var nodeIds = [Int](repeating: 0, count: totalNodes)
            var position = [Int](repeating: 0, count: 4 * cells)

            for cell in 0..<cells {
                let row = cell / n
                let col = cell % n
                let box = row / geometry.boxHeight * (n / geometry.boxWidth) + col / geometry.boxWidth
                for value in 0..<n {
                    let rowId = cell * n + value
                    if rowId & 127 == 0 {
                        checkpoint()
                    }
                    let first = rowId * 4
                    cols[first] = cell
                    cols[first + 1] = cells + row * n + value
                    cols[first + 2] = 2 * cells + col * n + value
                    cols[first + 3] = 3 * cells + box * n + value

                    for node in first..<(first + 4) {
                        let column = cols[node]
                        let index = position[column]
                        position[column] += 1
                        nodeIds[column * n + index] = node
                        nodeBits[node] = 1 << index
                    }
                }
            }
            self.columns = cols
            self.bits = nodeBits
            self.nodes = nodeIds
        }
    }

    public let layout: Layout
    private let boardSize: Int
    private let cells: Int
    private let fullMask: Int
    private var remaining: [Int]
    private let order: [Int]
    private let columns: [Int]
    private let bits: [Int]
    private let nodes: [Int]

    private var currentSolution: [Int]
    private var solvedBoardBuffer: [Int]

    public var solvedBoard: [Int] { solvedBoardBuffer }
    public private(set) var solutionCount: Int = 0
    public private(set) var searchNodes: Int64 = 0

    private var checkpointAction: () -> Void = {}
    private var searchNodeLimit: Int64 = .max
    private var captureSolution: Bool = true
    private var busy: Bool = false

    public static func forSolving(
        boardSize: Int,
        gridSizeRow: Int,
        gridSizeCol: Int,
        buildCheckpoint: @escaping () -> Void = {}
    ) -> DlxEngine {
        DlxEngine(
            geometry: SudokuGeometry(size: boardSize, boxHeight: gridSizeRow, boxWidth: gridSizeCol),
            random: nil,
            buildCheckpoint: buildCheckpoint
        )
    }

    private static func shuffledOrder(
        choices: Int,
        random: inout SeededRandom,
        checkpoint: (() -> Void)?
    ) -> [Int] {
        var shuffled = Array(0..<choices)
        shuffled.shuffle(with: &random)
        var out = [Int](repeating: 0, count: choices)
        for i in 0..<choices {
            if i & 127 == 0 {
                checkpoint?()
            }
            out[shuffled[i]] = i
        }
        return out
    }

    public convenience init(
        boardSize: Int,
        gridSizeRow: Int,
        gridSizeCol: Int,
        random: SeededRandom? = nil,
        buildCheckpoint: @escaping () -> Void = {}
    ) {
        self.init(
            geometry: SudokuGeometry(size: boardSize, boxHeight: gridSizeRow, boxWidth: gridSizeCol),
            random: random,
            buildCheckpoint: buildCheckpoint
        )
    }

    private init(
        geometry: SudokuGeometry,
        random: SeededRandom?,
        buildCheckpoint: @escaping () -> Void
    ) {
        buildCheckpoint()
        let cached: Layout?
        let shuffled: [Int]?
        if let rng = random {
            var copy = rng
            DlxEngine.layoutLock.lock()
            cached = DlxEngine.layoutCache[geometry]
            DlxEngine.layoutLock.unlock()
            shuffled = DlxEngine.shuffledOrder(
                choices: geometry.cellCount * geometry.size,
                random: &copy,
                checkpoint: cached != nil ? buildCheckpoint : nil
            )
        } else {
            shuffled = nil
            DlxEngine.layoutLock.lock()
            cached = DlxEngine.layoutCache[geometry]
            DlxEngine.layoutLock.unlock()
        }

        let resolvedLayout: Layout
        if let existing = cached {
            resolvedLayout = existing
        } else {
            let created = Layout(geometry: geometry, checkpoint: buildCheckpoint)
            DlxEngine.layoutLock.lock()
            if let raced = DlxEngine.layoutCache[geometry] {
                resolvedLayout = raced
            } else {
                DlxEngine.layoutCache[geometry] = created
                resolvedLayout = created
            }
            DlxEngine.layoutLock.unlock()
        }

        self.boardSize = geometry.size
        self.cells = geometry.cellCount
        self.fullMask = (1 << geometry.size) - 1
        self.remaining = [Int](repeating: (1 << geometry.size) - 1, count: 4 * geometry.cellCount)
        self.layout = resolvedLayout
        self.order = shuffled ?? resolvedLayout.solveOrder
        self.columns = resolvedLayout.columns
        self.bits = resolvedLayout.bits
        self.nodes = resolvedLayout.nodes
        self.currentSolution = [Int](repeating: 0, count: geometry.cellCount)
        self.solvedBoardBuffer = [Int](repeating: 0, count: geometry.cellCount)
        buildCheckpoint()
    }

    public func solve(
        initialBoard: [Int],
        maxSolutions: Int = 2,
        checkpoint: @escaping () -> Void = {},
        maxSearchNodes: Int64 = DlxEngine.defaultNodeLimit,
        saveFirstSolution: Bool = true
    ) throws -> Int {
        try resetForRequest()
        return try execute(
            initialBoard: initialBoard,
            maxSolutions: maxSolutions,
            excludedRowId: -1,
            checkpoint: checkpoint,
            maxSearchNodes: maxSearchNodes,
            saveFirstSolution: saveFirstSolution
        )
    }

    public func hasAlternativeAfterRemoval(
        board: [Int],
        removedCell: Int,
        removedValue: Int,
        checkpoint: @escaping () -> Void = {},
        maxSearchNodes: Int64 = DlxEngine.defaultNodeLimit
    ) throws -> Bool {
        try resetForRequest()
        guard board.count == cells else {
            throw IllegalArgumentException("Board length mismatch")
        }
        guard removedCell >= 0 && removedCell < board.count && board[removedCell] == 0 else {
            throw IllegalArgumentException("Removed cell must be empty")
        }
        guard removedValue >= 1 && removedValue <= boardSize else {
            throw IllegalArgumentException("Removed value out of range")
        }
        let rowId = removedCell * boardSize + (removedValue - 1)
        return try execute(
            initialBoard: board,
            maxSolutions: 1,
            excludedRowId: rowId,
            checkpoint: checkpoint,
            maxSearchNodes: maxSearchNodes,
            saveFirstSolution: false
        ) != 0
    }

    private func resetForRequest() throws {
        precondition(!busy, "DLX is not concurrent or reentrant; own one instance per request")
        solutionCount = 0
        searchNodes = 0
        solvedBoardBuffer = [Int](repeating: 0, count: cells)
    }

    private func execute(
        initialBoard: [Int],
        maxSolutions: Int,
        excludedRowId: Int,
        checkpoint: @escaping () -> Void,
        maxSearchNodes: Int64,
        saveFirstSolution: Bool
    ) throws -> Int {
        guard maxSolutions >= 1 else { throw IllegalArgumentException("maxSolutions must be >= 1") }
        guard maxSearchNodes > 0 else { throw IllegalArgumentException("maxSearchNodes must be > 0") }
        guard initialBoard.count == cells else { throw IllegalArgumentException("Board length mismatch") }
        busy = true
        checkpointAction = checkpoint
        searchNodeLimit = maxSearchNodes
        captureSolution = saveFirstSolution
        var depth = 0
        do {
            checkpointAction()
            if excludedRowId >= 0 {
                let first = excludedRowId * 4
                for node in first..<(first + 4) {
                    let col = columns[node]
                    remaining[col] ^= bits[node]
                }
            }
            for cell in 0..<initialBoard.count {
                checkpointAction()
                let value = initialBoard[cell]
                if value == 0 { continue }
                guard value >= 1 && value <= boardSize else {
                    throw IllegalArgumentException("Value \(value) at cell \(cell) outside 1..\(boardSize)")
                }
                let rowId = cell * boardSize + (value - 1)
                let first = rowId * 4
                guard (remaining[cell] & bits[first]) != 0 else {
                    throw IllegalArgumentException("Conflicting clue \(value) at cell \(cell)")
                }
                _ = cover(cell)
                _ = cover(columns[first + 1])
                _ = cover(columns[first + 2])
                _ = cover(columns[first + 3])
                currentSolution[depth] = rowId
                depth += 1
            }
            _ = try search(depth: depth, maxSolutions: maxSolutions)
            checkpointAction()
            busy = false
            return solutionCount
        } catch {
            solutionCount = 0
            solvedBoardBuffer = [Int](repeating: 0, count: cells)
            remaining = [Int](repeating: fullMask, count: 4 * cells)
            checkpointAction = {}
            busy = false
            throw error
        }
    }

    private func search(depth: Int, maxSolutions: Int) throws -> Bool {
        if searchNodes >= searchNodeLimit {
            throw DlxSearchBudgetExceeded(searchNodes)
        }
        searchNodes += 1
        if searchNodes & 127 == 1 {
            checkpointAction()
        }
        if depth == cells {
            solutionCount += 1
            if solutionCount == 1 && captureSolution {
                saveSolution()
            }
            return solutionCount >= maxSolutions
        }

        var minSize = Int.bitWidth
        var col = -1
        for c in remaining.indices {
            let size = remaining[c].nonzeroBitCount
            if size < minSize {
                minSize = size
                col = c
                if size <= 1 { break }
            }
        }
        if minSize == 0 { return false }

        let mask = cover(col)
        var choices = mask
        while choices != 0 {
            let node = firstNode(base: col * boardSize, mask: choices)
            currentSolution[depth] = node >> 2
            let a = columns[node ^ 1]
            let b = columns[node ^ 2]
            let c = columns[node ^ 3]
            let ma = cover(a)
            let mb = cover(b)
            let mc = cover(c)
            if try search(depth: depth + 1, maxSolutions: maxSolutions) {
                return true
            }
            uncover(c, mask: mc)
            uncover(b, mask: mb)
            uncover(a, mask: ma)
            choices ^= bits[node]
        }
        uncover(col, mask: mask)
        return false
    }

    private func firstNode(base: Int, mask: Int) -> Int {
        var node = nodes[base + mask.trailingZeroBitCount]
        var rest = mask & (mask - 1)
        while rest != 0 {
            let next = nodes[base + rest.trailingZeroBitCount]
            if order[next >> 2] < order[node >> 2] {
                node = next
            }
            rest &= (rest - 1)
        }
        return node
    }

    private func cover(_ col: Int) -> Int {
        let mask = remaining[col]
        remaining[col] = DlxEngine.covered
        toggleOthers(col: col, mask: mask)
        return mask
    }

    private func uncover(_ col: Int, mask: Int) {
        toggleOthers(col: col, mask: mask)
        remaining[col] = mask
    }

    private func toggleOthers(col: Int, mask: Int) {
        let base = col * boardSize
        var rows = mask
        while rows != 0 {
            let node = nodes[base + rows.trailingZeroBitCount]
            let a = node ^ 1
            let b = node ^ 2
            let c = node ^ 3
            let ca = columns[a]
            let cb = columns[b]
            let cc = columns[c]
            remaining[ca] ^= bits[a]
            remaining[cb] ^= bits[b]
            remaining[cc] ^= bits[c]
            rows &= (rows - 1)
        }
    }

    private func saveSolution() {
        for rowId in currentSolution {
            solvedBoardBuffer[rowId / boardSize] = (rowId % boardSize) + 1
        }
    }
}
