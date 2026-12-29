// SPDX-License-Identifier: GPL-3.0-only
import Foundation

public enum HintLevel: String, Codable, CaseIterable, Hashable, Sendable {
    case singles = "SINGLES"
    case basic = "BASIC"
    case advanced = "ADVANCED"
    case chains = "CHAINS"

    public var displayName: String {
        switch self {
        case .singles: return "Singles"
        case .basic: return "Basic techniques"
        case .advanced: return "Advanced techniques"
        case .chains: return "All techniques"
        }
    }

    public var detailText: String {
        switch self {
        case .singles: return "One missing number, one candidate or one possible position"
        case .basic: return "Add locked candidates, pairs, triples and cage combinations in Killer Sudoku"
        case .advanced: return "Also use quads, X-Wing, wings and coloring"
        case .chains: return "Include chains and almost locked sets"
        }
    }
}

public struct HintSettings: Codable, Equatable, Hashable, Sendable {
    public var fullHouse: Bool
    public var nakedSingle: Bool
    public var hiddenSingle: Bool
    public var checkWrongValue: Bool
    public var level: HintLevel

    public init(
        fullHouse: Bool = true,
        nakedSingle: Bool = true,
        hiddenSingle: Bool = true,
        checkWrongValue: Bool = true,
        level: HintLevel = .chains
    ) {
        self.fullHouse = fullHouse
        self.nakedSingle = nakedSingle
        self.hiddenSingle = hiddenSingle
        self.checkWrongValue = checkWrongValue
        self.level = level
    }

    public var allowForcingChains: Bool {
        level == .chains && fullHouse && nakedSingle && hiddenSingle
    }

    public var hasAnyTechnique: Bool {
        fullHouse || (level != .singles && level != .basic && level != .advanced && level != .chains)
            || (nakedSingle && true)
            || hiddenSingle
            || level != .singles
            || true
    }
}

public struct CageCombinations: Equatable, Sendable {
    public let target: Int
    public let cells: [Int]
    public let total: Int
    public let remaining: Int
    public let candidates: Set<Candidate>
    public let examples: [Int: [Int]]

    public init(
        target: Int,
        cells: [Int],
        total: Int,
        remaining: Int,
        candidates: Set<Candidate>,
        examples: [Int: [Int]]
    ) {
        self.target = target
        self.cells = cells
        self.total = total
        self.remaining = remaining
        self.candidates = candidates
        self.examples = examples
    }
}

public struct CageRegion: Equatable, Sendable {
    public let cells: [Int]
    public let total: Int

    public init(cells: [Int], total: Int) {
        self.cells = cells
        self.total = total
    }
}

public final class CageAnalysis {
    public let region: CageRegion
    public let remaining: Int
    public let choices: [Int: Int]
    public let examples: [Int: [Int: Int]]
    public let combinations: Set<Int>

    public init(
        region: CageRegion,
        remaining: Int,
        choices: [Int: Int],
        examples: [Int: [Int: Int]],
        combinations: Set<Int>
    ) {
        self.region = region
        self.remaining = remaining
        self.choices = choices
        self.examples = examples
        self.combinations = combinations
    }

    public func candidates() -> Set<Candidate> {
        var out = Set<Candidate>()
        for (cell, mask) in choices {
            for v in values(mask) {
                out.insert(Candidate(cell, v))
            }
        }
        return out
    }

    public func step(state: LogicalState, placement: Candidate?) -> CageStep? {
        let changes: [Candidate]
        if placement == nil {
            var out = [Candidate]()
            for (cell, _) in choices {
                let viableMask = examples[cell]?.keys.reduce(0) { $0 | bit($1) } ?? 0
                for v in values(state.masks[cell]) where (viableMask & bit(v)) == 0 {
                    out.append(Candidate(cell, v))
                }
            }
            if out.isEmpty { return nil }
            changes = out
        } else {
            let p = placement!
            changes = state.topology.peers[p.cell]
                .filter { state.has($0, p.value) }
                .map { Candidate($0, p.value) }
        }
        var viable = Set<Candidate>()
        for (cell, options) in examples {
            for digit in options.keys {
                viable.insert(Candidate(cell, digit))
            }
        }
        let combos = combinations.map { values($0) }
        return CageStep(
            boardSize: state.n,
            cells: region.cells,
            total: region.total,
            remaining: remaining,
            candidates: candidates(),
            viable: viable,
            combinations: combos,
            placements: placement.map { [$0] } ?? [],
            eliminations: changes
        )
    }
}

public struct CageConflict: Equatable, Sendable {
    public enum Reason: Equatable, Sendable {
        case duplicate(other: Int)
        case wrongTotal
        case outsideRange(bound: [Int])
        case lastBlocked(cell: Int, blocker: Int)
        case noAssignment(candidates: Set<Candidate>)
    }

    public let cells: [Int]
    public let total: Int
    public let reason: Reason

    public init(cells: [Int], total: Int, reason: Reason) {
        self.cells = cells
        self.total = total
        self.reason = reason
    }
}

public extension Array where Element == Cage {
    func verifiedCages(n: Int, answer: (Int) -> Int) -> [CageRegion] {
        var counts = [Int](repeating: 0, count: n * n)
        var groups = [CageRegion]()
        for cage in self {
            if cage.cells.isEmpty || cage.cells.count > n { continue }
            if cage.cells.contains(where: { $0.row < 0 || $0.row >= n || $0.col < 0 || $0.col >= n }) {
                continue
            }
            let cells = cage.cells.map { $0.row * n + $0.col }
            let solution = cells.map(answer)
            let unique = Set(solution)
            if unique.count != cells.count || solution.reduce(0, +) != cage.sum {
                continue
            }
            for cell in cells {
                counts[cell] += 1
            }
            groups.append(CageRegion(cells: cells, total: cage.sum))
        }
        return groups.filter { group in group.cells.allSatisfy { counts[$0] == 1 } }
    }
}

public extension CageRegion {
    func analyze(
        n: Int,
        control: EvaluationControl,
        value: (Int) -> Int,
        candidates: (Int) -> Int
    ) throws -> CageAnalysis {
        try control.check()
        let fixed = cells.map(value).filter { $0 != 0 }
        let used = fixed.reduce(0) { $0 | bit($1) }
        let remaining = total - fixed.reduce(0, +)
        let empty = cells.filter { value($0) == 0 }
        var choices = [Int: Int]()
        var examples = [Int: [Int: Int]]()
        for cell in empty {
            choices[cell] = candidates(cell) & (~used)
            examples[cell] = [:]
        }
        var combinationsSet = Set<Int>()
        let useCache = empty.count > 2
        var cache = useCache ? [Int](repeating: -1, count: 1 << n) : []

        func visit(index: Int, mask: Int, left: Int) throws -> Int {
            try control.tick()
            if index == empty.count {
                if left != 0 { return 0 }
                combinationsSet.insert(mask)
                return mask
            }
            if left <= 0 { return 0 }
            if useCache && cache[mask] >= 0 {
                return cache[mask]
            }
            let cell = empty[index]
            var options = (choices[cell] ?? 0) & (~mask)
            var example = 0
            while options != 0 {
                let digit = firstValue(options)
                options &= (options - 1)
                if digit > left { break }
                let completed = try visit(index: index + 1, mask: mask | bit(digit), left: left - digit)
                if completed != 0 {
                    if examples[cell]?[digit] == nil {
                        examples[cell]?[digit] = completed
                    }
                    example = completed
                }
            }
            if useCache {
                cache[mask] = example
            }
            return example
        }

        if Set(fixed).count == fixed.count {
            _ = try visit(index: 0, mask: 0, left: remaining)
        }
        return CageAnalysis(
            region: self,
            remaining: remaining,
            choices: choices,
            examples: examples,
            combinations: combinationsSet
        )
    }

    func conflict(state: LogicalState, entry: Candidate) -> CageConflict? {
        func makeConflict(_ reason: CageConflict.Reason) -> CageConflict {
            CageConflict(cells: cells, total: total, reason: reason)
        }
        if let dup = cells.first(where: { $0 != entry.cell && state.board[$0] == entry.value }) {
            return makeConflict(.duplicate(other: dup))
        }
        let filled = cells.map { state.board[$0] }.filter { $0 != 0 }
        let count = cells.count - filled.count
        let remaining = total - filled.reduce(0, +)
        if count == 0 {
            return remaining == 0 ? nil : makeConflict(.wrongTotal)
        }
        let unused = (1...state.n).filter { !filled.contains($0) }
        let minimum = Array(unused.prefix(count))
        let maximum = Array(unused.suffix(count))
        if remaining < minimum.reduce(0, +) {
            return makeConflict(.outsideRange(bound: minimum))
        }
        if remaining > maximum.reduce(0, +) {
            return makeConflict(.outsideRange(bound: maximum))
        }
        if count == 1 {
            guard let last = cells.first(where: { state.board[$0] == 0 }) else { return nil }
            let blocker = cells.first(where: { state.board[$0] == remaining })
                ?? state.topology.peers[last].first(where: { state.board[$0] == remaining })
            guard let foundBlocker = blocker else { return nil }
            return makeConflict(.lastBlocked(cell: last, blocker: foundBlocker))
        }
        // Check no-assignment without throwing by using EvaluationControl
        var result: CageAnalysis?
        // Direct non-throwing check using internal helper
        result = try? analyze(
            n: state.n,
            control: state.control,
            value: { state.board[$0] },
            candidates: { state.masks[$0] }
        )
        guard let analysis = result else { return nil }
        if !analysis.combinations.isEmpty { return nil }
        return makeConflict(.noAssignment(candidates: analysis.candidates()))
    }
}

public extension GameType {
    var hintIsKiller: Bool { isKiller }
}

public func inspectCage(
    type: GameType,
    board: [[Cell]],
    solution: [[Cell]],
    cages: [Cage],
    selected: Cell,
    hint: SmartHint,
    checkpoint: @escaping () -> Void = {}
) -> CageCombinations? {
    if !type.isKiller { return nil }
    if hint is SmartHintCorrection { return nil }
    if let unavailable = hint as? SmartHintUnavailable {
        if unavailable == .invalid || unavailable == .checkEntries || unavailable == .complete {
            return nil
        }
    }
    let n = type.size
    if selected.row < 0 || selected.row >= n || selected.col < 0 || selected.col >= n {
        return nil
    }
    let target = selected.row * n + selected.col
    func boardValue(_ cell: Int) -> Int { board[cell / n][cell % n].value }
    if boardValue(target) != 0 { return nil }
    let answerValues = solution.flatMap { $0.map(\.value) }
    let verified = cages.verifiedCages(n: n) { answerValues[$0] }
    guard let cage = verified.first(where: { $0.cells.contains(target) }) else {
        return nil
    }
    let topology = Topology.of(SudokuGeometry(size: n, boxHeight: type.sectionHeight, boxWidth: type.sectionWidth))
    let proof = hint as? SmartHintDeduction
    let control = EvaluationControl(limits: EvaluationLimits(), checkpoint: checkpoint)
    guard let result = try? cage.analyze(
        n: n,
        control: control,
        value: boardValue,
        candidates: { cell in
            if let proof = proof {
                return proof.candidates[cell].reduce(0) { $0 | bit($1) }
            }
            var legal = topology.fullMask
            for peer in topology.peers[cell] {
                let v = boardValue(peer)
                if v != 0 { legal &= (~bit(v)) }
            }
            return legal
        }
    ) else {
        return nil
    }
    guard let options = result.examples[target] else { return nil }
    if answerValues[target] == 0 || options[answerValues[target]] == nil {
        return nil
    }
    var sortedExamples = [Int: [Int]]()
    for (v, mask) in options {
        sortedExamples[v] = values(mask & (~bit(v)))
    }
    return CageCombinations(
        target: target,
        cells: cage.cells,
        total: cage.total,
        remaining: result.remaining,
        candidates: result.candidates(),
        examples: sortedExamples
    )
}
