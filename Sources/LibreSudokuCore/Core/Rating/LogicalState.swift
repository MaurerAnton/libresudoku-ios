// SPDX-License-Identifier: GPL-3.0-only
import Foundation

public enum Blockage: Equatable, Sendable {
    case noCandidates(cell: Int)
    case noPosition(unit: Int, value: Int)
}

public final class LogicalState {
    public let topology: Topology
    public let control: EvaluationControl
    public let n: Int
    public var board: [Int]
    public var masks: [Int]

    private var placed: [Int]
    private var positions: [Int]
    public var emptyPositions: [Int]
    public var hiddenSingles: [Int]
    public private(set) var remaining: Int = 0
    private var indexed: Bool = false
    private var nextNaked: Int = 0
    private var noCandidates: Bool = false
    private var failedUnit: Int
    private var buffers: ChainTechniques.Buffers?
    private var scratchStorage: Scratch?

    public final class Scratch {
        public var pool: [Int]
        public var masks: [Int]
        public var cells: [Int]
        public var combinations: [[Int]]

        public init(n: Int) {
            self.pool = [Int](repeating: 0, count: n)
            self.masks = [Int](repeating: 0, count: n)
            self.cells = [Int](repeating: 0, count: n * n)
            self.combinations = (0..<5).map { [Int](repeating: 0, count: $0) }
        }
    }

    public init(topology: Topology, control: EvaluationControl) {
        self.topology = topology
        self.control = control
        self.n = topology.n
        self.board = [Int](repeating: 0, count: topology.cells)
        self.masks = [Int](repeating: 0, count: topology.cells)
        self.placed = [Int](repeating: 0, count: 3 * topology.n)
        self.positions = [Int](repeating: 0, count: 3 * topology.n * topology.n)
        self.emptyPositions = [Int](repeating: 0, count: 3 * topology.n)
        self.hiddenSingles = [Int](repeating: 0, count: 3 * topology.n)
        self.failedUnit = 3 * topology.n
    }

    public func scratch() -> Scratch {
        if let existing = scratchStorage { return existing }
        let created = Scratch(n: n)
        scratchStorage = created
        return created
    }

    public func chainBuffers() -> ChainTechniques.Buffers {
        if let existing = buffers { return existing }
        let created = ChainTechniques.Buffers(n: n)
        buffers = created
        return created
    }

    public func initialize(_ input: [Int]) -> Bool {
        if input.count != board.count || input.contains(where: { $0 < 0 || $0 > n }) {
            return false
        }
        board = input
        indexed = false
        nextNaked = 0
        noCandidates = false
        failedUnit = 3 * n
        remaining = board.count
        for i in 0..<placed.count { placed[i] = 0 }
        for cell in 0..<board.count {
            let v = board[cell]
            if v == 0 { continue }
            remaining -= 1
            let digit = bit(v)
            for unit in topology.cellUnits[cell] {
                if (placed[unit] & digit) != 0 {
                    return false
                }
                placed[unit] |= digit
            }
        }
        for cell in 0..<board.count {
            let u = topology.cellUnits[cell]
            let used = placed[u[0]] | placed[u[1]] | placed[u[2]]
            masks[cell] = board[cell] == 0 ? (topology.fullMask & (~used)) : 0
        }
        return true
    }

    public func has(_ cell: Int, _ value: Int) -> Bool {
        (masks[cell] & bit(value)) != 0
    }

    public func indexCandidates() {
        if indexed { return }
        for i in 0..<positions.count { positions[i] = 0 }
        for u in 0..<topology.units.count {
            let unit = topology.units[u]
            var empty = 0
            var seen = 0
            var repeated = 0
            for p in 0..<unit.count {
                let cell = unit[p]
                if board[cell] != 0 { continue }
                empty |= (1 << p)
                var mask = masks[cell]
                if mask == 0 { noCandidates = true }
                repeated |= (seen & mask)
                seen |= mask
                while mask != 0 {
                    let i = u * n + mask.trailingZeroBitCount
                    positions[i] |= (1 << p)
                    mask &= (mask - 1)
                }
            }
            emptyPositions[u] = empty
            hiddenSingles[u] = seen & (~repeated)
            if (placed[u] | seen) != topology.fullMask {
                failedUnit = min(failedUnit, u)
            }
        }
        indexed = true
    }

    public func firstNakedSingle() -> Int {
        while nextNaked < masks.count && population(masks[nextNaked]) != 1 {
            nextNaked += 1
        }
        return nextNaked < masks.count ? nextNaked : -1
    }

    public func positionMask(unit: Int, value: Int) -> Int {
        if !indexed { indexCandidates() }
        return positions[unit * n + value - 1]
    }

    public func positionsList(unit: Int, value: Int) -> [Int] {
        var pos = positionMask(unit: unit, value: value)
        var out = [Int]()
        out.reserveCapacity(population(pos))
        while pos != 0 {
            let p = pos.trailingZeroBitCount
            pos &= (pos - 1)
            out.append(topology.units[unit][p])
        }
        return out
    }

    public func contradiction() throws -> Bool {
        if !indexed { indexCandidates() }
        if noCandidates { return true }
        try control.tick(min(3 * n, failedUnit + 1))
        return failedUnit < 3 * n
    }

    private func clearPosition(unit: Int, position: Int, value: Int) {
        let index = unit * n + value - 1
        let left = positions[index] & (~(1 << position))
        positions[index] = left
        if left == 0 {
            hiddenSingles[unit] &= (~bit(value))
            if (placed[unit] & bit(value)) == 0 {
                failedUnit = min(failedUnit, unit)
            }
        } else if population(left) == 1 {
            hiddenSingles[unit] |= bit(value)
        }
    }

    private func removeCandidate(_ cell: Int, _ value: Int) {
        let left = masks[cell] & (~bit(value))
        masks[cell] = left
        if left == 0 && board[cell] == 0 {
            noCandidates = true
        }
        if cell < nextNaked && population(left) == 1 {
            nextNaked = cell
        }
        let u = topology.cellUnits[cell]
        clearPosition(unit: u[0], position: topology.col[cell], value: value)
        clearPosition(unit: u[1], position: topology.row[cell], value: value)
        clearPosition(unit: u[2], position: topology.boxPosition[cell], value: value)
    }

    private func setValue(_ cell: Int, _ value: Int) {
        board[cell] = value
        remaining -= 1
        let u = topology.cellUnits[cell]
        for unit in u {
            placed[unit] |= bit(value)
        }
        emptyPositions[u[0]] &= (~(1 << topology.col[cell]))
        emptyPositions[u[1]] &= (~(1 << topology.row[cell]))
        emptyPositions[u[2]] &= (~(1 << topology.boxPosition[cell]))
        while masks[cell] != 0 {
            removeCandidate(cell, firstValue(masks[cell]))
        }
    }

    public func applySingle(_ cell: Int, _ value: Int) {
        precondition(board[cell] == 0 && has(cell, value))
        if !indexed { indexCandidates() }
        setValue(cell, value)
        for peer in topology.peers[cell] {
            if has(peer, value) {
                removeCandidate(peer, value)
            }
        }
    }

    public func place(
        technique: Technique,
        cell: Int,
        value: Int,
        units: [Int] = []
    ) -> LogicalStep {
        precondition(has(cell, value))
        let elims = topology.peers[cell].filter { has($0, value) }.map { Candidate($0, value) }
        return LogicalStep(
            technique: technique,
            boardSize: n,
            placements: [Candidate(cell, value)],
            eliminations: elims,
            supportCells: [cell],
            symbols: [value],
            units: units
        )
    }

    public func eliminate(
        technique: Technique,
        changes: [Candidate],
        support: [Int],
        symbols: [Int],
        units: [Int] = [],
        links: [InferenceLink] = [],
        colors: [ColoredCandidate] = [],
        split: Int = 0
    ) -> LogicalStep? {
        if changes.isEmpty { return nil }
        for c in changes {
            precondition(has(c.cell, c.value))
        }
        return LogicalStep(
            technique: technique,
            boardSize: n,
            placements: [],
            eliminations: changes,
            supportCells: support,
            symbols: symbols,
            units: units,
            links: links,
            colors: colors,
            supportSplit: split
        )
    }

    public func apply(_ step: LogicalMove) {
        precondition(!step.placements.isEmpty || !step.eliminations.isEmpty)
        if !indexed { indexCandidates() }
        for p in step.placements {
            setValue(p.cell, p.value)
        }
        for e in step.eliminations {
            removeCandidate(e.cell, e.value)
        }
    }

    public func commonEliminations(value: Int, seenBy: [Int], count: Int) -> [Candidate] {
        if count == 0 { return [] }
        var out = [Candidate]()
        let firstPeers = topology.peers[seenBy[0]]
        target: for c in firstPeers {
            if !has(c, value) { continue }
            for i in 1..<count {
                if !topology.sees(c, seenBy[i]) { continue target }
            }
            out.append(Candidate(c, value))
        }
        return out
    }

    public func commonEliminations(
        value: Int,
        a: Int,
        b: Int,
        exceptA: Int = -1,
        exceptB: Int = -1
    ) -> [Candidate] {
        var out = [Candidate]()
        for c in topology.peers[a] {
            if has(c, value) && c != exceptA && c != exceptB && topology.sees(c, b) {
                out.append(Candidate(c, value))
            }
        }
        return out
    }

    public func commonEliminations(value: Int, seenBy: [Int]) -> [Candidate] {
        commonEliminations(value: value, seenBy: seenBy, count: seenBy.count)
    }
}

public extension LogicalState {
    func blockageAfter(cell: Int) -> Blockage? {
        for peer in topology.peers[cell] {
            if board[peer] == 0 && masks[peer] == 0 {
                return .noCandidates(cell: peer)
            }
        }
        func hasPlace(_ unit: Int, _ value: Int) -> Bool {
            for c in topology.units[unit] {
                if board[c] == value || has(c, value) {
                    return true
                }
            }
            return false
        }
        for unit in topology.cellUnits[cell] {
            for value in 1...n {
                if !hasPlace(unit, value) {
                    return .noPosition(unit: unit, value: value)
                }
            }
        }
        let entered = board[cell]
        for unit in 0..<topology.units.count {
            if !hasPlace(unit, entered) {
                return .noPosition(unit: unit, value: entered)
            }
        }
        return nil
    }
}
