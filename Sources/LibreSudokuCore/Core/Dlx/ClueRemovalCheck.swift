// SPDX-License-Identifier: GPL-3.0-only
import Foundation

public final class ClueExchanges {
    private let topology: Topology
    private let known: [Int]
    private let n: Int
    private let units: [[Int]]
    private let owner: [Int]
    private let cycles: [Int]

    public init(topology: Topology, known: [Int]) {
        self.topology = topology
        self.known = known
        self.n = topology.n
        self.units = topology.cellUnits
        var ownerArr = [Int](repeating: 0, count: topology.units.count * topology.n)
        for cell in known.indices {
            let digit = known[cell].trailingZeroBitCount
            for unit in units[cell] {
                ownerArr[unit * topology.n + digit] = cell
            }
        }
        self.owner = ownerArr
        var cyclesArr = [Int](repeating: 0, count: topology.cells * topology.n)
        self.cycles = cyclesArr
        // Build cycles in place
        var built = [Int](repeating: 0, count: topology.cells * topology.n)
        for a in 0..<topology.n {
            for b in (a + 1)..<topology.n {
                ClueExchanges.buildCycles(
                    a: a,
                    b: b,
                    topology: topology,
                    owner: ownerArr,
                    cycles: &built
                )
            }
        }
        cyclesArr = built
        self._cycles = cyclesArr
    }

    private var _cycles: [Int]

    private static func buildCycles(
        a: Int,
        b: Int,
        topology: Topology,
        owner: [Int],
        cycles: inout [Int]
    ) {
        let n = topology.n
        let units = topology.cellUnits
        var unseen = topology.fullMask
        while unseen != 0 {
            var pending = unseen & -unseen
            var cycle = 0
            while pending != 0 {
                let rowIdx = pending.trailingZeroBitCount
                let cell = owner[rowIdx * n + a]
                cycle |= (pending & -pending)
                for i in 1...2 {
                    let other = owner[units[cell][i] * n + b]
                    pending |= (1 << topology.row[other])
                }
                pending &= (~cycle)
            }
            unseen &= (~cycle)
            var rows = cycle
            while rows != 0 {
                let row = rows.trailingZeroBitCount
                cycles[owner[row * n + a] * n + b] = cycle
                cycles[owner[row * n + b] * n + a] = cycle
                rows &= (rows - 1)
            }
        }
    }

    public func possible(cell: Int, choices: Int, missing: [Int], missingRows: [Int]) -> Bool {
        let rows = missingRows[known[cell].trailingZeroBitCount] | (1 << topology.row[cell])
        var options = choices
        while options != 0 {
            let digit = options.trailingZeroBitCount
            let cycle = _cycles[cell * n + digit]
            if cycle & rows & missingRows[digit] == cycle {
                return true
            }
            if swapLines(cell: cell, digit: digit, axis: 0, missing: missing) ||
                swapLines(cell: cell, digit: digit, axis: 1, missing: missing) {
                return true
            }
            options &= (options - 1)
        }
        return false
    }

    private func swapLines(cell: Int, digit: Int, axis: Int, missing: [Int]) -> Bool {
        let first = units[cell][axis]
        let peer = owner[units[cell][1 - axis] * n + digit]
        if topology.box[cell] != topology.box[peer] { return false }
        let available = (missing[first] | known[cell]) & missing[units[peer][axis]]
        let offset = peer - cell
        var current = cell
        repeat {
            if (known[current] & available) == 0 { return false }
            let replacement = known[current + offset].trailingZeroBitCount
            current = owner[first * n + replacement]
        } while current != cell
        return true
    }
}

public final class AlternativeCoverSearch {
    private let topology: Topology
    private let n: Int
    private let columns: [Int]
    private let bits: [Int]
    private let entries: [Int]
    private let known: [Int]
    private let nodeLimit: Int64
    private let checkpoint: () -> Void

    private var masks: [Int]
    private let original: [Bool]
    private var displaced: [Int]
    private var removed: [Int]
    private var queue: [Int]
    private var displacedCount: Int = 0
    private var removedCount: Int = 0
    private var queued: Int = 0
    public private(set) var nodes: Int64 = 0

    public init(
        topology: Topology,
        layout: DlxEngine.Layout,
        known: [Int],
        nodeLimit: Int64,
        checkpoint: @escaping () -> Void
    ) {
        self.topology = topology
        self.n = topology.n
        self.columns = layout.columns
        self.bits = layout.bits
        self.entries = layout.nodes
        self.known = known
        self.nodeLimit = nodeLimit
        self.checkpoint = checkpoint
        self.masks = [Int](repeating: 0, count: 4 * topology.cells)
        var orig = [Bool](repeating: false, count: layout.columns.count)
        for cell in known.indices {
            orig[firstNode(cell: cell, choices: known[cell])] = true
        }
        self.original = orig
        self.displaced = [Int](repeating: 0, count: topology.cells)
        self.removed = [Int](repeating: 0, count: topology.cells * topology.n)
        self.queue = [Int](repeating: 0, count: 4 * topology.cells + 1)
    }

    private func firstNode(cell: Int, choices: Int) -> Int {
        (cell * n + choices.trailingZeroBitCount) * 4
    }

    public func exists(cell: Int, empty: [Int], count: Int, free: [Int]) throws -> Bool {
        nodes = 0
        try visit()
        for i in 0..<masks.count { masks[i] = 0 }
        for i in 0..<count {
            let position = empty[i]
            let units = topology.cellUnits[position]
            var options = free[units[0]] & free[units[1]] & free[units[2]]
            while options != 0 {
                addRow(firstNode(cell: position, choices: options))
                options &= (options - 1)
            }
        }
        let first = firstNode(cell: cell, choices: known[cell])
        queued = 0
        removedCount = 0
        displacedCount = 1
        displaced[0] = first
        for node in first..<(first + 4) {
            if !drop(node: node) { return false }
        }
        return try search()
    }

    private func visit() throws {
        if nodes >= nodeLimit {
            throw DlxSearchBudgetExceeded(nodes)
        }
        if nodes & 127 == 0 {
            checkpoint()
        }
        nodes += 1
    }

    private func addRow(_ first: Int) {
        for node in first..<(first + 4) {
            let column = columns[node]
            masks[column] |= bits[node]
        }
    }

    private func drop(node: Int) -> Bool {
        let column = columns[node]
        let mask = masks[column] ^ bits[node]
        masks[column] = mask
        if mask == 0 { return false }
        if (mask & (mask - 1)) == 0 {
            queue[queued] = entries[column * n + mask.trailingZeroBitCount] & ~3
            queued += 1
        }
        return true
    }

    private func cover(_ selected: Int) -> Bool {
        let column = columns[selected]
        var conflicts = masks[column] ^ bits[selected]
        masks[column] = 0
        while conflicts != 0 {
            let node = entries[column * n + conflicts.trailingZeroBitCount]
            let first = node & ~3
            removed[removedCount] = first
            removedCount += 1
            if original[first] {
                displaced[displacedCount] = first
                displacedCount += 1
            }
            conflicts &= (conflicts - 1)
            let d1 = drop(node: node ^ 1)
            let d2 = drop(node: node ^ 2)
            let d3 = drop(node: node ^ 3)
            if !(d1 && d2 && d3) {
                masks[column] = conflicts
                return false
            }
        }
        return true
    }

    private func search() throws -> Bool {
        while queued > 0 {
            queued -= 1
            let first = queue[queued]
            if masks[columns[first]] == 0 { continue }
            try visit()
            removed[removedCount] = first
            removedCount += 1
            for node in first..<(first + 4) {
                if !cover(node) { return false }
            }
        }

        var best = -1
        var fewest = n + 1
        scan: for i in stride(from: displacedCount - 1, through: 0, by: -1) {
            let first = displaced[i]
            for node in first..<(first + 4) {
                let column = columns[node]
                let count = masks[column].nonzeroBitCount
                if count >= 2 && count < fewest {
                    fewest = count
                    best = column
                    if count == 2 { break scan }
                }
            }
        }
        if best < 0 { return true }

        let start = removedCount
        let changed = displacedCount
        var options = masks[best]
        while options != 0 {
            queue[0] = entries[best * n + options.trailingZeroBitCount] & ~3
            queued = 1
            if try search() { return true }
            while removedCount > start {
                removedCount -= 1
                addRow(removed[removedCount])
            }
            displacedCount = changed
            options &= (options - 1)
        }
        return false
    }
}

public final class ClueRemovalCheck {
    private let topology: Topology
    private let layout: DlxEngine.Layout
    private let nodeLimit: Int64
    private let checkpoint: () -> Void
    private let known: [Int]
    private let units: [[Int]]
    private let holes: [Int]
    private var holeCount: Int = 0
    private let missing: [Int]
    private let missingRows: [Int]
    private var exchanges: ClueExchanges?
    private var cover: AlternativeCoverSearch?

    private let pending: [Int]
    private let free: [Int]
    private let alternatives: [Int]
    private var unsolved: Int = 0

    public private(set) var nodes: Int64 = 0
    public private(set) var singlesOnly: Bool = true

    public init(
        topology: Topology,
        solution: [Int],
        layout: DlxEngine.Layout,
        nodeLimit: Int64,
        checkpoint: @escaping () -> Void
    ) {
        self.topology = topology
        self.layout = layout
        self.nodeLimit = nodeLimit
        self.checkpoint = checkpoint
        self.known = solution.map { bit($0) }
        self.units = topology.cellUnits
        self.holes = [Int](repeating: 0, count: solution.count)
        self.missing = [Int](repeating: 0, count: topology.units.count)
        self.missingRows = [Int](repeating: 0, count: topology.n)
        self.pending = [Int](repeating: 0, count: solution.count)
        self.free = [Int](repeating: 0, count: topology.units.count)
        self.alternatives = [Int](repeating: 0, count: topology.units.count)
    }

    public func reset() {
        holeCount = 0
        for i in 0..<missing.count { missing[i] = 0 }
        for i in 0..<missingRows.count { missingRows[i] = 0 }
        singlesOnly = true
        nodes = 0
    }

    public func remove(_ cell: Int) throws -> Bool {
        nodes = 0
        let options = intersection(cell: cell, masks: missing)
        if options != 0 {
            let swaps: ClueExchanges
            if let existing = exchanges {
                swaps = existing
            } else {
                let created = ClueExchanges(topology: topology, known: known)
                exchanges = created
                swaps = created
            }
            if swaps.possible(cell: cell, choices: options, missing: missing, missingRows: missingRows) {
                return false
            }
            if !isForced(removed: cell) {
                if try hasAlternative(removed: cell) {
                    return false
                }
                singlesOnly = false
            }
        }
        holes[holeCount] = cell
        holeCount += 1
        let digit = known[cell]
        for u in units[cell] {
            missing[u] |= digit
        }
        let index = digit.trailingZeroBitCount
        missingRows[index] |= (1 << topology.row[cell])
        return true
    }

    private func intersection(cell: Int, masks: [Int]) -> Int {
        let u = units[cell]
        return masks[u[0]] & masks[u[1]] & masks[u[2]]
    }

    public func isForced(removed: Int) -> Bool {
        for i in 0..<free.count { free[i] = missing[i] }
        let digit = known[removed]
        for u in units[removed] {
            free[u] |= digit
        }

        scan: for u in units[removed] {
            for cell in topology.units[u] {
                if (missing[u] & known[cell]) != 0 && (intersection(cell: cell, masks: free) & digit) != 0 {
                    continue scan
                }
            }
            return true
        }

        for i in 0..<holeCount { pending[i] = holes[i] }
        pending[holeCount] = removed
        var count = holeCount + 1
        while true {
            for i in 0..<alternatives.count { alternatives[i] = 0 }
            for i in 0..<count {
                let cell = pending[i]
                let other = intersection(cell: cell, masks: free) & (~known[cell])
                for u in units[cell] {
                    alternatives[u] |= other
                }
            }
            var remaining = 0
            for i in 0..<count {
                let cell = pending[i]
                let value = known[cell]
                if intersection(cell: cell, masks: free) == value ||
                    (intersection(cell: cell, masks: alternatives) & value) == 0 {
                    if cell == removed { return true }
                    for u in units[cell] {
                        free[u] ^= value
                    }
                } else {
                    pending[remaining] = cell
                    remaining += 1
                }
            }
            if remaining == count {
                unsolved = remaining
                return false
            }
            count = remaining
            checkpoint()
        }
    }

    private func hasAlternative(removed: Int) throws -> Bool {
        if topology.n <= 9 {
            return try search(count: unsolved, removed: removed)
        }
        let solver: AlternativeCoverSearch
        if let existing = cover {
            solver = existing
        } else {
            let created = AlternativeCoverSearch(
                topology: topology,
                layout: layout,
                known: known,
                nodeLimit: nodeLimit,
                checkpoint: checkpoint
            )
            cover = created
            solver = created
        }
        let found = try solver.exists(cell: removed, empty: pending, count: unsolved, free: free)
        nodes = solver.nodes
        return found
    }

    private func search(count: Int, removed: Int) throws -> Bool {
        if nodes >= nodeLimit {
            throw DlxSearchBudgetExceeded(nodes)
        }
        if nodes & 127 == 0 {
            checkpoint()
        }
        nodes += 1
        if count == 0 { return true }

        var best = 0
        var fewest = topology.n + 1
        var options = 0
        for i in 0..<count {
            let cell = pending[i]
            var mask = intersection(cell: cell, masks: free)
            if cell == removed {
                mask &= (~known[cell])
            }
            if mask == 0 { return false }
            let size = mask.nonzeroBitCount
            if size < fewest {
                best = i
                fewest = size
                options = mask
                if size == 1 { break }
            }
        }

        let cell = pending[best]
        pending[best] = pending[count - 1]
        pending[count - 1] = cell
        let original = known[cell]
        while options != 0 {
            let digit = (options & original) != 0 ? original : (options & -options)
            options ^= digit
            for u in units[cell] {
                free[u] ^= digit
            }
            if try search(count: count - 1, removed: removed) {
                return true
            }
            for u in units[cell] {
                free[u] ^= digit
            }
        }
        return false
    }
}

public final class ShuffledClueRemoval {
    private let topology: Topology
    private let target: Int
    private let random: SeededRandom
    private var rng: SeededRandom
    private let engine: DlxEngine
    private let solution: [Int]
    private let initialNodes: Int64
    private let removal: ClueRemovalCheck
    private var indices: [Int]
    private var board: [Int]
    private var givens: [Int]?
    private var passes: Int = 0

    public var hasNext: Bool { passes < 6 }

    public init(
        geometry: SudokuGeometry,
        target: Int,
        order: RemovalOrder,
        random: SeededRandom,
        nodeLimit: Int64,
        checkpoint: @escaping () -> Void
    ) throws {
        precondition(order != .topK, "ShuffledClueRemoval requires SHUFFLED or CHOICE_TWO")
        self.topology = Topology.of(geometry)
        self.target = target
        self.random = random
        self.rng = random
        let eng = DlxEngine(
            boardSize: geometry.size,
            gridSizeRow: geometry.boxHeight,
            gridSizeCol: geometry.boxWidth,
            random: random,
            buildCheckpoint: checkpoint
        )
        self.engine = eng
        let cells = topology.cells
        guard try eng.solve(
            initialBoard: [Int](repeating: 0, count: cells),
            maxSolutions: 1,
            checkpoint: checkpoint,
            maxSearchNodes: nodeLimit
        ) == 1 else {
            throw IllegalArgumentException("Unable to generate base solution")
        }
        self.solution = eng.solvedBoard
        self.initialNodes = eng.searchNodes
        self.removal = ClueRemovalCheck(
            topology: topology,
            solution: self.solution,
            layout: eng.layout,
            nodeLimit: nodeLimit,
            checkpoint: checkpoint
        )
        self.indices = Array(0..<cells)
        self.board = [Int](repeating: 0, count: cells)
        self.givens = order == .choiceTwo ? [Int](repeating: topology.n, count: topology.units.count) : nil
    }

    public func next(skipSingles: Bool, checkpoint: @escaping () -> Void = {}) throws -> GeneratedGrid? {
        precondition(hasNext)
        passes += 1
        checkpoint()
        removal.reset()
        board = solution
        indices.shuffle(with: &rng)
        if givens != nil {
            for i in 0..<(givens?.count ?? 0) { givens?[i] = topology.n }
        }
        var holes = 0
        var checks = 0
        var nodes = initialNodes

        for i in 0..<indices.count {
            checkpoint()
            if givens != nil {
                chooseFromTwo(start: i, counts: &givens!)
            }
            let cell = indices[i]
            let accepted = try removal.remove(cell)
            nodes += removal.nodes
            checks += 1
            if !accepted { continue }
            board[cell] = 0

            if givens != nil {
                for unit in topology.cellUnits[cell] {
                    givens?[unit] -= 1
                }
            }
            holes += 1
            if holes == target { break }
        }
        checkpoint()
        if removal.singlesOnly && skipSingles { return nil }
        return GeneratedGrid(
            puzzle: board,
            solution: solution,
            uniquenessChecks: checks,
            searchNodes: nodes,
            provenBySingles: removal.singlesOnly
        )
    }

    private func chooseFromTwo(start: Int, counts: inout [Int]) {
        var best = start
        var bestWeight = Int.min
        let upper = min(start + 2, indices.count)
        for i in start..<upper {
            let other = rng.nextInt(in: i...(indices.count - 1))
            swapAt(i, other)
            let units = topology.cellUnits[indices[i]]
            let weight = counts[units[0]] + counts[units[1]] - counts[units[2]]
            if weight > bestWeight {
                best = i
                bestWeight = weight
            }
        }
        swapAt(start, best)
    }

    private func swapAt(_ i: Int, _ j: Int) {
        if i != j {
            indices.swapAt(i, j)
        }
    }
}
