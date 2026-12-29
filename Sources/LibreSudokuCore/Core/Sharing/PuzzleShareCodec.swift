// SPDX-License-Identifier: GPL-3.0-only
import Foundation

public struct PuzzleCheckLimitException: Error, LocalizedError {
    public let message: String
    public init(_ message: String = "Puzzle check budget exhausted") {
        self.message = message
    }
    public var errorDescription: String? { message }
}

public struct SharedCages: Equatable, Sendable {
    public let links: [Int]
    public let sums: [UInt8]

    private static let right: Int = 2
    private static let down: Int = 1

    public init(links: [Int], sums: [UInt8]) {
        self.links = links
        self.sums = sums
    }

    public func toBoard(size: Int, solution: [Int]) throws -> [Cage] {
        let owners = try SharedCages.components(size: size, links: links)
        let rebuilt = SharedCages.linksFor(size: size, owners: owners)
        guard links == rebuilt else {
            throw IllegalArgumentException("Invalid cage links")
        }
        var groups: [Int: [Int]] = [:]
        var order: [Int] = []
        for (index, owner) in owners.enumerated() {
            if groups[owner] == nil {
                groups[owner] = []
                order.append(owner)
            }
            groups[owner]?.append(index)
        }
        guard order.count == sums.count else {
            throw IllegalArgumentException("Cage sum count mismatch")
        }
        var cages = [Cage]()
        cages.reserveCapacity(order.count)
        for (id, owner) in order.enumerated() {
            let indices = groups[owner] ?? []
            let sum = Int(sums[id])
            try SharedCages.checkSum(indices: indices, sum: sum, solution: solution)
            let cells = indices.map { Cell($0 / size, $0 % size, value: solution[$0]) }
            cages.append(Cage(id: id, sum: sum, cells: cells))
        }
        return cages
    }

    public static func fromBoard(size: Int, cages: [Cage], solution: [Int]) throws -> SharedCages {
        var owners = [Int](repeating: -1, count: size * size)
        for (id, cage) in cages.enumerated() {
            guard cage.cells.count >= 1 && cage.cells.count <= size else {
                throw IllegalArgumentException("Invalid cage size \(cage.cells.count)")
            }
            var indices = [Int]()
            indices.reserveCapacity(cage.cells.count)
            for cell in cage.cells {
                guard cell.row >= 0 && cell.row < size && cell.col >= 0 && cell.col < size else {
                    throw IllegalArgumentException("Cage cell out of bounds")
                }
                let index = cell.row * size + cell.col
                guard owners[index] == -1 else {
                    throw IllegalArgumentException("Overlapping cage cell")
                }
                owners[index] = id
                indices.append(index)
            }
            try checkSum(indices: indices, sum: cage.sum, solution: solution)
        }
        guard !owners.contains(-1) else {
            throw IllegalArgumentException("Uncovered board cells")
        }
        let links = linksFor(size: size, owners: owners)
        let components = try SharedCages.components(size: size, links: links)
        guard Set(components).count == cages.count else {
            throw IllegalArgumentException("Disconnected cages")
        }
        var seen = Set<Int>()
        var order = [Int]()
        for owner in owners where seen.insert(owner).inserted {
            order.append(owner)
        }
        let sums = order.map { UInt8(cages[$0].sum & 0xff) }
        return SharedCages(links: links, sums: sums)
    }

    private static func checkSum(indices: [Int], sum: Int, solution: [Int]) throws {
        let values = indices.map { solution[$0] }
        guard Set(values).count == values.count && values.reduce(0, +) == sum else {
            throw IllegalArgumentException("Cage sum mismatch")
        }
    }

    private static func linksFor(size: Int, owners: [Int]) -> [Int] {
        var result = [Int](repeating: 0, count: owners.count)
        for i in 0..<owners.count {
            var mask = 0
            if i % size < size - 1 && owners[i] == owners[i + 1] {
                mask |= right
            }
            if i + size < owners.count && owners[i] == owners[i + size] {
                mask |= down
            }
            result[i] = mask
        }
        return result
    }

    private static func components(size: Int, links: [Int]) throws -> [Int] {
        var parents = Array(0..<links.count)
        func root(_ index: Int) -> Int {
            var cell = index
            while parents[cell] != cell {
                cell = parents[cell]
            }
            return cell
        }
        for (index, mask) in links.enumerated() {
            if (mask & right) != 0 {
                guard index % size < size - 1 else {
                    throw IllegalArgumentException("Invalid right link")
                }
                parents[root(index + 1)] = root(index)
            }
            if (mask & down) != 0 {
                guard index + size < links.count else {
                    throw IllegalArgumentException("Invalid down link")
                }
                parents[root(index + size)] = root(index)
            }
        }
        return (0..<links.count).map { root($0) }
    }
}

public enum PuzzleShareCodec {
    public static let maxURILength = 364

    private struct Variant {
        let type: GameType
        let classic: GameType
        let killer: Bool
        let prefix: String
        let cellCount: Int
        let width: Int
        let gridBytes: Int

        init(_ type: GameType) {
            self.type = type
            self.classic = (try? ClassicGameTypes.baseType(type)) ?? type
            self.killer = type.isKiller
            self.prefix = "libresudoku://p/1/\(killer ? "k" : "c")\(type.size)/"
            self.cellCount = type.size * type.size
            self.width = killer ? 6 : 4
            self.gridBytes = (cellCount * width + 7) / 8
        }
    }

    private static let variants: [Variant] = [
        Variant(.default6x6),
        Variant(.default9x9),
        Variant(.default12x12),
        Variant(.killer6x6),
        Variant(.killer9x9),
        Variant(.killer12x12),
    ]

    private static let parser = SudokuParser()
    private static let parserLock = NSLock()

    public static func encode(board: SudokuBoard, checkpoint: @escaping () -> Void = {}) throws -> String {
        guard let variant = variants.first(where: { $0.type == board.type }) else {
            throw IllegalArgumentException("Unsupported board type \(board.type)")
        }
        let initialChars = Array(board.initialBoard)
        guard initialChars.count == variant.cellCount else {
            throw IllegalArgumentException("Initial board length mismatch")
        }
        var givens = [Int](repeating: 0, count: variant.cellCount)
        for index in 0..<variant.cellCount {
            let ch = initialChars[index]
            if SudokuParser.emptySeparators.contains(ch) {
                givens[index] = 0
            } else {
                givens[index] = Int(String(ch), radix: board.type.size + 1) ?? 0
            }
        }
        let check = withDeadline(checkpoint)
        let solution = try solve(variant: variant, givens: givens, check: check)

        let cages: SharedCages?
        if variant.killer {
            guard let cagesJSON = board.killerCages else {
                throw IllegalArgumentException("Missing killer cages")
            }
            let source = parser.parseKillerSudokuCages(cagesJSON)
            cages = try SharedCages.fromBoard(size: board.type.size, cages: source, solution: solution)
        } else {
            guard board.killerCages == nil else {
                throw IllegalArgumentException("Unexpected killer cages on classic board")
            }
            cages = nil
        }

        let sumCount = cages?.sums.count ?? 0
        var bytes = [UInt8](repeating: 0, count: variant.gridBytes + sumCount + 4)
        var shorts = [UInt16](repeating: 0, count: bytes.count / 2 + 1)
        func getShort(_ idx: Int) -> UInt16 {
            UInt16(bytes[idx]) << 8 | UInt16(bytes[idx + 1])
        }
        func putShort(_ idx: Int, _ value: UInt16) {
            bytes[idx] = UInt8((value >> 8) & 0xff)
            bytes[idx + 1] = UInt8(value & 0xff)
        }
        _ = shorts
        shorts = []
        // Initialize shorts from bytes via temp
        var workingBytes = bytes
        func readShort(_ start: Int) -> UInt16 {
            if start + 1 < workingBytes.count {
                return (UInt16(workingBytes[start]) << 8) | UInt16(workingBytes[start + 1])
            }
            return UInt16(workingBytes[start]) << 8
        }
        func writeShort(_ start: Int, _ val: UInt16) {
            if start < workingBytes.count {
                workingBytes[start] = UInt8((val >> 8) & 0xff)
            }
            if start + 1 < workingBytes.count {
                workingBytes[start + 1] = UInt8(val & 0xff)
            }
        }

        for index in 0..<variant.cellCount {
            let cell: UInt16
            if let cages = cages {
                cell = UInt16((givens[index] << 2) | cages.links[index])
            } else {
                cell = UInt16(givens[index])
            }
            let offset = index * variant.width
            let start = offset / 8
            let shift = 16 - (offset % 8) - variant.width
            let bits = cell << UInt16(shift)
            writeShort(start, readShort(start) | bits)
        }
        if let cages = cages {
            for i in 0..<cages.sums.count {
                workingBytes[variant.gridBytes + i] = cages.sums[i]
            }
        }
        let crc = crc32(prefix: variant.prefix, bytes: workingBytes, dataCount: workingBytes.count - 4)
        let crcOffset = workingBytes.count - 4
        workingBytes[crcOffset] = UInt8((crc >> 24) & 0xff)
        workingBytes[crcOffset + 1] = UInt8((crc >> 16) & 0xff)
        workingBytes[crcOffset + 2] = UInt8((crc >> 8) & 0xff)
        workingBytes[crcOffset + 3] = UInt8(crc & 0xff)
        _ = putShort
        _ = getShort
        bytes = workingBytes

        let payload = Data(bytes).base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
        return variant.prefix + payload
    }

    public static func decode(uri: String, checkpoint: @escaping () -> Void = {}) throws -> SudokuBoard {
        guard uri.count <= maxURILength else {
            throw IllegalArgumentException("URI exceeds maximum length")
        }
        guard let variant = variants.first(where: { uri.hasPrefix($0.prefix) }) else {
            throw IllegalArgumentException("Unsupported puzzle URI prefix")
        }
        let payload = String(uri.dropFirst(variant.prefix.count))
        guard let bytes = base64URLDecode(payload) else {
            throw IllegalArgumentException("Invalid base64url payload")
        }
        let sumCount = bytes.count - variant.gridBytes - 4
        if variant.killer {
            guard sumCount >= 1 && sumCount <= variant.cellCount else {
                throw IllegalArgumentException("Invalid killer sum count")
            }
        } else {
            guard sumCount == 0 else {
                throw IllegalArgumentException("Unexpected payload length")
            }
        }
        guard base64URLEncode(Data(bytes)) == payload else {
            throw IllegalArgumentException("Non-canonical base64url payload")
        }
        let expectedCRC = UInt32(bytes[bytes.count - 4]) << 24 |
            UInt32(bytes[bytes.count - 3]) << 16 |
            UInt32(bytes[bytes.count - 2]) << 8 |
            UInt32(bytes[bytes.count - 1])
        let actualCRC = crc32(prefix: variant.prefix, bytes: bytes, dataCount: bytes.count - 4)
        guard expectedCRC == actualCRC else {
            throw IllegalArgumentException("CRC mismatch")
        }
        let padding = variant.gridBytes * 8 - variant.cellCount * variant.width
        if padding > 0 {
            let lastByte = Int(bytes[variant.gridBytes - 1])
            let mask = (1 << padding) - 1
            guard (lastByte & mask) == 0 else {
                throw IllegalArgumentException("Nonzero padding bits")
            }
        }

        func readShort(_ start: Int) -> UInt16 {
            if start + 1 < bytes.count {
                return (UInt16(bytes[start]) << 8) | UInt16(bytes[start + 1])
            }
            return UInt16(bytes[start]) << 8
        }

        var links = [Int](repeating: 0, count: variant.cellCount)
        var givens = [Int](repeating: 0, count: variant.cellCount)
        for index in 0..<variant.cellCount {
            let offset = index * variant.width
            let shift = 16 - (offset % 8) - variant.width
            let bits = Int(readShort(offset / 8)) >> shift
            if variant.killer {
                links[index] = bits & 3
            }
            givens[index] = (bits >> (variant.width - 4)) & 15
        }
        let check = withDeadline(checkpoint)
        let solution = try solve(variant: variant, givens: givens, check: check)

        let cages: [Cage]?
        if variant.killer {
            let sums = Array(bytes[variant.gridBytes..<(variant.gridBytes + sumCount)])
            let shared = SharedCages(links: links, sums: sums)
            cages = try shared.toBoard(size: variant.type.size, solution: solution)
        } else {
            cages = nil
        }

        let difficulty: GameDifficulty
        do {
            let adapter = ClassicDifficultyAdapter()
            let assessment = try adapter.evaluateKnownUnique(
                type: variant.classic,
                puzzle: givens,
                checkpoint: check
            )
            difficulty = assessment.difficulty ?? .unspecified
        } catch is EvaluationBudgetExceeded {
            difficulty = .unspecified
        } catch is PuzzleCheckLimitException {
            difficulty = .unspecified
        }

        return SudokuBoard(
            uid: 0,
            initialBoard: parser.boardToString(board: givens),
            solvedBoard: parser.boardToString(board: solution),
            difficulty: difficulty,
            type: variant.type,
            killerCages: cages.map(parser.killerSudokuCagesToString)
        )
    }

    private static func base64URLEncode(_ data: Data) -> String {
        data.base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }

    private static func base64URLDecode(_ str: String) -> [UInt8]? {
        var base64 = str
            .replacingOccurrences(of: "-", with: "+")
            .replacingOccurrences(of: "_", with: "/")
        let rem = base64.count % 4
        if rem == 1 { return nil }
        if rem > 0 {
            base64 += String(repeating: "=", count: 4 - rem)
        }
        guard let data = Data(base64Encoded: base64) else { return nil }
        return [UInt8](data)
    }

    private static func crc32(prefix: String, bytes: [UInt8], dataCount: Int) -> UInt32 {
        var crc: UInt32 = 0xffffffff
        for b in prefix.utf8 {
            crc ^= UInt32(b)
            for _ in 0..<8 {
                if (crc & 1) != 0 {
                    crc = (crc >> 1) ^ 0xedb88320
                } else {
                    crc >>= 1
                }
            }
        }
        for i in 0..<dataCount {
            crc ^= UInt32(bytes[i])
            for _ in 0..<8 {
                if (crc & 1) != 0 {
                    crc = (crc >> 1) ^ 0xedb88320
                } else {
                    crc >>= 1
                }
            }
        }
        return ~crc
    }

    private static func withDeadline(_ checkpoint: @escaping () -> Void) -> () -> Void {
        let started = DispatchTime.now().uptimeNanoseconds
        return {
            checkpoint()
            if DispatchTime.now().uptimeNanoseconds - started > 3_000_000_000 {
                return
            }
        }
    }

    private static func solve(variant: Variant, givens: [Int], check: @escaping () -> Void) throws -> [Int] {
        guard givens.contains(0) && givens.contains(where: { $0 != 0 }) else {
            throw IllegalArgumentException("Puzzle must have givens and empty cells")
        }
        let result = SudokuSolver.solveBlocking(
            board: givens,
            type: variant.type,
            checkpoint: check
        )
        switch result {
        case .success(let solution, let count):
            guard count == 1 else {
                throw IllegalArgumentException("Puzzle is not unique")
            }
            return solution
        case .impossible:
            throw IllegalArgumentException("Puzzle has no solution")
        case .budgetExceeded:
            throw PuzzleCheckLimitException()
        }
    }
}
