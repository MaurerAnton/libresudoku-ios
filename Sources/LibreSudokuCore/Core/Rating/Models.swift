// SPDX-License-Identifier: GPL-3.0-only
import Foundation

public struct SudokuGeometry: Hashable, Codable, Sendable {
    public let size: Int
    public let boxHeight: Int
    public let boxWidth: Int

    public init(size: Int, boxHeight: Int, boxWidth: Int) {
        precondition(size >= 1 && size <= 25, "Supported side lengths are 1..25")
        precondition(boxHeight > 0 && boxWidth > 0 && boxHeight * boxWidth == size,
                     "A rectangular box must contain exactly size cells")
        self.size = size
        self.boxHeight = boxHeight
        self.boxWidth = boxWidth
    }

    public var cellCount: Int { size * size }
}

public enum LogicTier: String, Codable, CaseIterable, Hashable, Sendable {
    case nakedSingles = "NAKED_SINGLES"
    case singles = "SINGLES"
    case pairs = "PAIRS"
    case lockedCandidates = "LOCKED_CANDIDATES"
    case advanced = "ADVANCED"
    case chains = "CHAINS"
    case basic = "BASIC"
}

public enum Technique: String, Codable, CaseIterable, Hashable, Sendable {
    case single = "SINGLE"
    case hiddenSingleRow = "HIDDEN_SINGLE_ROW"
    case hiddenSingleColumn = "HIDDEN_SINGLE_COLUMN"
    case hiddenSingleSection = "HIDDEN_SINGLE_SECTION"
    case nakedPairRow = "NAKED_PAIR_ROW"
    case nakedPairColumn = "NAKED_PAIR_COLUMN"
    case nakedPairSection = "NAKED_PAIR_SECTION"
    case hiddenPairRow = "HIDDEN_PAIR_ROW"
    case hiddenPairColumn = "HIDDEN_PAIR_COLUMN"
    case hiddenPairSection = "HIDDEN_PAIR_SECTION"
    case pointingPairTripleRow = "POINTING_PAIR_TRIPLE_ROW"
    case pointingPairTripleColumn = "POINTING_PAIR_TRIPLE_COLUMN"
    case rowBox = "ROW_BOX"
    case columnBox = "COLUMN_BOX"
    case nakedTriple = "NAKED_TRIPLE"
    case hiddenTriple = "HIDDEN_TRIPLE"
    case nakedQuad = "NAKED_QUAD"
    case hiddenQuad = "HIDDEN_QUAD"
    case xWing = "X_WING"
    case swordfish = "SWORDFISH"
    case jellyfish = "JELLYFISH"
    case xyWing = "XY_WING"
    case xyzWing = "XYZ_WING"
    case wWing = "W_WING"
    case skyscraper = "SKYSCRAPER"
    case twoStringKite = "TWO_STRING_KITE"
    case finnedXWing = "FINNED_X_WING"
    case emptyRectangle = "EMPTY_RECTANGLE"
    case colorWrap = "COLOR_WRAP"
    case colorTrap = "COLOR_TRAP"
    case xChain = "X_CHAIN"
    case xyChain = "XY_CHAIN"
    case aic = "AIC"
    case alsXz = "ALS_XZ"
    case fullHouse = "FULL_HOUSE"

    public var tier: LogicTier {
        switch self {
        case .single, .fullHouse: return .nakedSingles
        case .hiddenSingleRow, .hiddenSingleColumn, .hiddenSingleSection: return .singles
        case .nakedPairRow, .nakedPairColumn, .nakedPairSection,
             .hiddenPairRow, .hiddenPairColumn, .hiddenPairSection,
             .pointingPairTripleRow, .pointingPairTripleColumn,
             .rowBox, .columnBox,
             .nakedTriple, .hiddenTriple:
            return .basic
        case .nakedQuad, .hiddenQuad,
             .xWing, .swordfish, .jellyfish,
             .xyWing, .xyzWing, .wWing,
             .skyscraper, .twoStringKite, .finnedXWing,
             .emptyRectangle, .colorWrap, .colorTrap:
            return .advanced
        case .xChain, .xyChain, .aic, .alsXz:
            return .chains
        }
    }
}

public enum LogicStatus: String, Hashable, Sendable {
    case solved = "SOLVED"
    case stalled = "STALLED"
    case contradiction = "CONTRADICTION"
}

public struct Candidate: Hashable, Sendable, CustomStringConvertible {
    public let cell: Int
    public let value: Int

    public init(_ cell: Int, _ value: Int) {
        self.cell = cell
        self.value = value
    }

    public var description: String { "(\(cell),\(value))" }
}

public enum LinkKind: String, Codable, Hashable, Sendable {
    case strong = "STRONG"
    case weak = "WEAK"
}

public struct InferenceLink: Hashable, Sendable {
    public let from: Candidate
    public let to: Candidate
    public let kind: LinkKind
    public let unit: Int

    public init(from: Candidate, to: Candidate, kind: LinkKind, unit: Int) {
        self.from = from
        self.to = to
        self.kind = kind
        self.unit = unit
    }
}

public struct ColoredCandidate: Hashable, Sendable {
    public let candidate: Candidate
    public let color: Int

    public init(candidate: Candidate, color: Int) {
        self.candidate = candidate
        self.color = color
    }
}

public protocol LogicalMove: Sendable {
    var boardSize: Int { get }
    var placements: [Candidate] { get }
    var eliminations: [Candidate] { get }
}

public struct LogicalStep: LogicalMove, Equatable, Sendable {
    public let technique: Technique
    public let boardSize: Int
    public let placements: [Candidate]
    public let eliminations: [Candidate]
    public let supportCells: [Int]
    public let symbols: [Int]
    public let units: [Int]
    public let links: [InferenceLink]
    public let colors: [ColoredCandidate]
    public let explanationKey: String
    public let supportSplit: Int

    public init(
        technique: Technique,
        boardSize: Int,
        placements: [Candidate] = [],
        eliminations: [Candidate] = [],
        supportCells: [Int] = [],
        symbols: [Int] = [],
        units: [Int] = [],
        links: [InferenceLink] = [],
        colors: [ColoredCandidate] = [],
        explanationKey: String? = nil,
        supportSplit: Int = 0
    ) {
        self.technique = technique
        self.boardSize = boardSize
        self.placements = placements
        // Preserve order and deduplicate eliminations
        var seen = Set<Candidate>()
        var uniqueElims = [Candidate]()
        for e in eliminations where seen.insert(e).inserted {
            uniqueElims.append(e)
        }
        self.eliminations = uniqueElims
        self.supportCells = supportCells
        self.symbols = symbols
        self.units = units
        self.links = links
        self.colors = colors
        self.explanationKey = explanationKey ?? technique.rawValue
        self.supportSplit = supportSplit
    }

    public var position: Int {
        placements.first?.cell ?? supportCells.first ?? -1
    }

    public var value: Int {
        placements.first?.value ?? symbols.first ?? 0
    }

    public var row: Int {
        position < 0 ? -1 : position / boardSize
    }

    public var column: Int {
        position < 0 ? -1 : position % boardSize
    }

    public func signature() -> String {
        "\(technique.rawValue)|\(placements)|\(eliminations)|\(supportCells)|\(symbols)|\(units)|\(links)|\(colors)|\(supportSplit)"
    }
}

public struct CageStep: LogicalMove, Equatable, Sendable {
    public let boardSize: Int
    public let cells: [Int]
    public let total: Int
    public let remaining: Int
    public let candidates: Set<Candidate>
    public let viable: Set<Candidate>
    public let combinations: [[Int]]
    public let placements: [Candidate]
    public let eliminations: [Candidate]

    public init(
        boardSize: Int,
        cells: [Int],
        total: Int,
        remaining: Int,
        candidates: Set<Candidate>,
        viable: Set<Candidate>,
        combinations: [[Int]],
        placements: [Candidate],
        eliminations: [Candidate]
    ) {
        self.boardSize = boardSize
        self.cells = cells
        self.total = total
        self.remaining = remaining
        self.candidates = candidates
        self.viable = viable
        self.combinations = combinations
        self.placements = placements
        self.eliminations = eliminations
    }
}

public struct EvaluationBudgetExceeded: Error, LocalizedError, Equatable, Sendable {
    public let operations: Int64
    public init(_ operations: Int64) {
        self.operations = operations
    }
    public var errorDescription: String? {
        "Logical evaluation work budget exhausted at \(operations)"
    }
}

public struct EvaluationLimits: Equatable, Sendable {
    public let maxChainLinks: Int
    public let maxAlsSize: Int
    public let maxOperations: Int64

    public init(
        maxChainLinks: Int = 12,
        maxAlsSize: Int = 3,
        maxOperations: Int64 = 10_000_000
    ) {
        precondition(maxChainLinks >= 3 && maxChainLinks <= 64)
        precondition(maxAlsSize >= 1 && maxAlsSize <= 4)
        precondition(maxOperations > 0)
        self.maxChainLinks = maxChainLinks
        self.maxAlsSize = maxAlsSize
        self.maxOperations = maxOperations
    }
}

public final class EvaluationControl {
    public let limits: EvaluationLimits
    private let checkpoint: () -> Void
    public private(set) var operations: Int64 = 0
    public private(set) var checks: Int64 = 0

    public init(limits: EvaluationLimits, checkpoint: @escaping () -> Void) {
        self.limits = limits
        self.checkpoint = checkpoint
    }

    public func check() {
        checks += 1
        checkpoint()
    }

    public func tick() throws {
        if operations >= limits.maxOperations {
            throw EvaluationBudgetExceeded(operations)
        }
        operations += 1
        if operations & 127 == 0 {
            checkpoint()
        }
    }

    public func tick(_ count: Int) throws {
        try charge(Int64(count))
    }

    private func charge(_ count: Int64) throws {
        let charge = min(limits.maxOperations - operations, count)
        let end = operations + charge
        while (operations >> 7) != (end >> 7) {
            operations = (operations | 127) + 1
            checkpoint()
        }
        operations = end
        if charge != count {
            throw EvaluationBudgetExceeded(operations)
        }
    }

    public func replay(prefixOperations: Int64, prefixChecks: Int64) throws -> Bool {
        if prefixOperations > limits.maxOperations - operations {
            return false
        }
        try charge(prefixOperations)
        var left = prefixChecks
        while left > 0 {
            check()
            left -= 1
        }
        return true
    }
}

public final class LogicReport {
    public let geometry: SudokuGeometry
    public let tier: LogicTier
    public let status: LogicStatus
    private let board: [Int]
    private let candidates: [Int]
    private let uses: [Int]
    public let steps: [LogicalStep]
    public let operations: Int64
    public let effortScore: Int
    public let techniqueFloor: LogicTier?

    public var remainingCells: Int { board.filter { $0 == 0 }.count }
    public var moveCount: Int { uses.reduce(0, +) }

    public init(
        geometry: SudokuGeometry,
        tier: LogicTier,
        status: LogicStatus,
        board: [Int],
        candidates: [Int],
        steps: [LogicalStep],
        counts: [Int],
        operations: Int64,
        effortScore: Int,
        techniqueFloor: LogicTier?
    ) {
        self.geometry = geometry
        self.tier = tier
        self.status = status
        self.board = board
        self.candidates = candidates
        self.steps = steps
        self.uses = counts
        self.operations = operations
        self.effortScore = effortScore
        self.techniqueFloor = techniqueFloor
    }

    public func solutionSnapshot() -> [Int] { board }
    public func candidateMasksSnapshot() -> [Int] { candidates }

    public func uses(_ technique: Technique) -> Int {
        let idx = Technique.allCases.firstIndex(of: technique) ?? 0
        return idx < uses.count ? uses[idx] : 0
    }

    public func counts() -> [Technique: Int] {
        var result: [Technique: Int] = [:]
        for (idx, tech) in Technique.allCases.enumerated() {
            result[tech] = idx < uses.count ? uses[idx] : 0
        }
        return result
    }
}

public enum LogicalRating: Equatable, Sendable {
    case rated(report: LogicReport, lowerTiersStalled: [LogicTier])
    case beyondSupported(report: LogicReport)
    case invalidInput(reason: String)
    case contradiction(report: LogicReport)
    case alreadySolved(report: LogicReport)

    public static func == (lhs: LogicalRating, rhs: LogicalRating) -> Bool {
        switch (lhs, rhs) {
        case (.rated(let r1, let s1), .rated(let r2, let s2)):
            return r1 === r2 && s1 == s2
        case (.beyondSupported(let r1), .beyondSupported(let r2)):
            return r1 === r2
        case (.invalidInput(let a), .invalidInput(let b)):
            return a == b
        case (.contradiction(let r1), .contradiction(let r2)):
            return r1 === r2
        case (.alreadySolved(let r1), .alreadySolved(let r2)):
            return r1 === r2
        default:
            return false
        }
    }
}

public final class Topology {
    private static let cacheLock = NSLock()
    private static var cache: [SudokuGeometry: Topology] = [:]

    public let geometry: SudokuGeometry
    public let n: Int
    public let cells: Int
    public let fullMask: Int
    public let row: [Int]
    public let col: [Int]
    public let box: [Int]
    public let boxPosition: [Int]
    public let units: [[Int]]
    public let boxesFirst: [Int]
    public let cellUnits: [[Int]]
    public let overlap: [[Int]]
    public let peers: [[Int]]

    public init(_ geometry: SudokuGeometry) {
        self.geometry = geometry
        let n = geometry.size
        let cells = geometry.cellCount
        self.n = n
        self.cells = cells
        self.fullMask = (1 << n) - 1

        var rowArr = [Int](repeating: 0, count: cells)
        var colArr = [Int](repeating: 0, count: cells)
        var boxArr = [Int](repeating: 0, count: cells)
        var boxPosArr = [Int](repeating: 0, count: cells)
        let boxesPerBand = n / geometry.boxWidth
        for i in 0..<cells {
            let r = i / n
            let c = i % n
            rowArr[i] = r
            colArr[i] = c
            boxArr[i] = (r / geometry.boxHeight) * boxesPerBand + (c / geometry.boxWidth)
            boxPosArr[i] = (r % geometry.boxHeight) * geometry.boxWidth + (c % geometry.boxWidth)
        }
        self.row = rowArr
        self.col = colArr
        self.box = boxArr
        self.boxPosition = boxPosArr

        var unitArr = [[Int]]()
        unitArr.reserveCapacity(3 * n)
        for u in 0..<(3 * n) {
            if u < n {
                unitArr.append((0..<n).map { u * n + $0 })
            } else if u < 2 * n {
                let c = u - n
                unitArr.append((0..<n).map { $0 * n + c })
            } else {
                let b = u - 2 * n
                unitArr.append((0..<cells).filter { boxArr[$0] == b })
            }
        }
        self.units = unitArr
        self.boxesFirst = (0..<(3 * n)).map { ($0 + 2 * n) % (3 * n) }

        var cu = [[Int]]()
        cu.reserveCapacity(cells)
        for i in 0..<cells {
            cu.append([rowArr[i], n + colArr[i], 2 * n + boxArr[i]])
        }
        self.cellUnits = cu

        var overlapArr = [[Int]](repeating: [], count: 3 * n)
        for u in 0..<(3 * n) {
            var mask = [Int](repeating: 0, count: 3 * n)
            for p in 0..<unitArr[u].count {
                for v in cu[unitArr[u][p]] {
                    mask[v] |= (1 << p)
                }
            }
            overlapArr[u] = mask
        }
        self.overlap = overlapArr

        var peersArr = [[Int]]()
        peersArr.reserveCapacity(cells)
        for a in 0..<cells {
            var list = [Int]()
            for b in 0..<cells where b != a && (rowArr[a] == rowArr[b] || colArr[a] == colArr[b] || boxArr[a] == boxArr[b]) {
                list.append(b)
            }
            peersArr.append(list)
        }
        self.peers = peersArr
    }

    public static func of(_ geometry: SudokuGeometry) -> Topology {
        cacheLock.lock()
        if let existing = cache[geometry] {
            cacheLock.unlock()
            return existing
        }
        cacheLock.unlock()
        let created = Topology(geometry)
        cacheLock.lock()
        if let raced = cache[geometry] {
            cacheLock.unlock()
            return raced
        }
        cache[geometry] = created
        cacheLock.unlock()
        return created
    }

    public func sees(_ a: Int, _ b: Int) -> Bool {
        a != b && (row[a] == row[b] || col[a] == col[b] || box[a] == box[b])
    }

    public func firstCell(unit: Int, positions: Int) -> Int {
        units[unit][positions.trailingZeroBitCount]
    }

    public func lastCell(unit: Int, positions: Int) -> Int {
        units[unit][31 - positions.leadingZeroBitCount]
    }

    public func sharedUnit(_ a: Int, _ b: Int) -> Int {
        if row[a] == row[b] { return row[a] }
        if col[a] == col[b] { return n + col[a] }
        return 2 * n + box[a]
    }
}

@inline(__always)
public func bit(_ value: Int) -> Int {
    1 << (value - 1)
}

@inline(__always)
public func population(_ mask: Int) -> Int {
    mask.nonzeroBitCount
}

@inline(__always)
public func firstValue(_ mask: Int) -> Int {
    mask.trailingZeroBitCount + 1
}

public func values(_ mask: Int) -> [Int] {
    var out = [Int]()
    out.reserveCapacity(mask.nonzeroBitCount)
    var m = mask
    while m != 0 {
        out.append(firstValue(m))
        m &= (m - 1)
    }
    return out
}

@discardableResult
public func combinations(
    count: Int,
    k: Int,
    control: EvaluationControl,
    buffer: inout [Int],
    visit: (UnsafeBufferPointer<Int>) throws -> Bool
) throws -> Bool {
    if k > count || k <= 0 { return false }
    for i in 0..<k { buffer[i] = i }
    while true {
        try control.tick()
        let stopped = try buffer.withUnsafeBufferPointer { ptr in
            try visit(ptr)
        }
        if stopped { return true }
        var p = k - 1
        while p >= 0 && buffer[p] == count - k + p {
            p -= 1
        }
        if p < 0 { return false }
        buffer[p] += 1
        for j in (p + 1)..<k {
            buffer[j] = buffer[j - 1] + 1
        }
    }
}
