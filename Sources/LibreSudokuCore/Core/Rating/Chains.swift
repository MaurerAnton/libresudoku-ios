// SPDX-License-Identifier: GPL-3.0-only
import Foundation

public enum ChainTechniques {
    private enum Mode {
        case x, xy, aic
    }

    public final class Buffers {
        public let literals: Int
        public let stamp: [Int]
        public let parent: [Int]
        public let parentUnit: [Int]
        public let depth: [Int]
        public let queue: [Int]
        public let weakPeers: [Int64]

        public init(n: Int) {
            let lits = 2 * n * n * n
            self.literals = lits
            self.stamp = [Int](repeating: 0, count: lits)
            self.parent = [Int](repeating: 0, count: lits)
            self.parentUnit = [Int](repeating: 0, count: lits)
            self.depth = [Int](repeating: 0, count: lits)
            self.queue = [Int](repeating: 0, count: lits)
            self.weakPeers = [Int64](repeating: 0, count: max(1, lits / 2))
        }
    }

    public static func find(_ s: LogicalState, technique: Technique) throws -> LogicalStep? {
        let mode: Mode
        switch technique {
        case .xChain: mode = .x
        case .xyChain: mode = .xy
        default: mode = .aic
        }
        let t = s.topology
        let n = s.n
        let buffers = s.chainBuffers()
        var weakPeers = buffers.weakPeers
        defer { buffers.weakPeers = weakPeers }
        for i in 0..<weakPeers.count { weakPeers[i] = 0 }

        var stamp = buffers.stamp
        var parent = buffers.parent
        var parentUnit = buffers.parentUnit
        var depth = buffers.depth
        var queue = buffers.queue
        defer {
            buffers.stamp = stamp
            buffers.parent = parent
            buffers.parentUnit = parentUnit
            buffers.depth = depth
            buffers.queue = queue
        }

        for i in 0..<stamp.count { stamp[i] = 0 }
        var iteration = 0

        func cand(_ id: Int) -> Candidate {
            Candidate(id / n, id % n + 1)
        }

        func path(end: Int) -> [InferenceLink] {
            var links = [InferenceLink]()
            var c = end
            while parent[c] != -1 {
                let p = parent[c]
                let from = cand(p / 2)
                let to = cand(c / 2)
                let strong = (p & 1) == 0
                links.append(
                    InferenceLink(
                        from: from,
                        to: to,
                        kind: strong ? .strong : .weak,
                        unit: (strong || from.cell == to.cell) ? parentUnit[c] : t.sharedUnit(from.cell, to.cell)
                    )
                )
                c = p
            }
            links.reverse()
            return links
        }

        for cell in 0..<s.board.count {
            if mode == .xy && population(s.masks[cell]) != 2 { continue }
            var digits = s.masks[cell]
            while digits != 0 {
                let digit = firstValue(digits)
                digits &= (digits - 1)
                let truthLimit = mode == .aic ? 1 : 0
                for truth in 0...truthLimit {
                    try s.control.check()
                    iteration += 1
                    let startId = cell * n + digit - 1
                    let root = startId * 2 + truth
                    var head = 0
                    var tail = 1
                    queue[0] = root
                    stamp[root] = iteration
                    parent[root] = -1
                    depth[root] = 0

                    func enqueue(_ from: Int, _ next: Int, _ unit: Int) throws {
                        try s.control.tick()
                        if stamp[next] == iteration { return }
                        stamp[next] = iteration
                        parent[next] = from
                        parentUnit[next] = unit
                        depth[next] = depth[from] + 1
                        queue[tail] = next
                        tail += 1
                    }

                    while head < tail {
                        let lit = queue[head]
                        head += 1
                        let id = lit / 2
                        let c = id / n
                        let v = id % n + 1
                        let isTrue = (lit & 1) != 0
                        let length = depth[lit]
                        if length >= 3 {
                            if mode == .aic && lit == (root ^ 1) {
                                let links = path(end: lit)
                                let rawSupport = links.flatMap { [$0.from.cell, $0.to.cell] }
                                let support = distinctPreservingOrder(rawSupport)
                                let syms = distinctPreservingOrder(links.flatMap { [$0.from.value, $0.to.value] })
                                if truth == 1 {
                                    return s.eliminate(
                                        technique: technique,
                                        changes: [Candidate(cell, digit)],
                                        support: support,
                                        symbols: syms,
                                        links: links
                                    )
                                }
                                let place = s.place(technique: technique, cell: cell, value: digit)
                                return LogicalStep(
                                    technique: technique,
                                    boardSize: n,
                                    placements: place.placements,
                                    eliminations: place.eliminations,
                                    supportCells: support,
                                    symbols: syms,
                                    links: links
                                )
                            }
                            if truth == 0 && isTrue && v == digit && c != cell {
                                let changes = s.commonEliminations(value: digit, a: cell, b: c)
                                if !changes.isEmpty {
                                    let links = path(end: lit)
                                    let support = distinctPreservingOrder(links.flatMap { [$0.from.cell, $0.to.cell] })
                                    let syms = distinctPreservingOrder(links.flatMap { [$0.from.value, $0.to.value] })
                                    return s.eliminate(
                                        technique: technique,
                                        changes: changes,
                                        support: support,
                                        symbols: syms,
                                        links: links
                                    )
                                }
                            }
                        }

                        if length >= s.control.limits.maxChainLinks { continue }
                        if !isTrue {
                            if mode != .x && population(s.masks[c]) == 2 {
                                let other = firstValue(s.masks[c] & (~bit(v)))
                                try enqueue(lit, (c * n + other - 1) * 2 + 1, -1)
                            }
                            if mode != .xy {
                                for u in t.cellUnits[c] {
                                    let pMask = s.positionMask(unit: u, value: v)
                                    if population(pMask) != 2 { continue }
                                    let first = t.firstCell(unit: u, positions: pMask)
                                    let other = first == c ? t.lastCell(unit: u, positions: pMask) : first
                                    try enqueue(lit, (other * n + v - 1) * 2 + 1, u)
                                }
                            }
                        } else {
                            if mode == .aic {
                                var others = s.masks[c] & (~bit(v))
                                while others != 0 {
                                    let other = firstValue(others)
                                    try enqueue(lit, (c * n + other - 1) * 2, -1)
                                    others &= (others - 1)
                                }
                            }
                            let peers = t.peers[c]
                            var neighbors = weakPeers[id]
                            if neighbors == 0 {
                                for (i, p) in peers.enumerated() {
                                    let mask = s.masks[p]
                                    if (mask & bit(v)) != 0 && (mode != .xy || population(mask) == 2) {
                                        neighbors |= (Int64(1) << Int64(i))
                                    }
                                }
                                weakPeers[id] = neighbors
                            }
                            while neighbors != 0 {
                                let tz = neighbors.trailingZeroBitCount
                                let p = peers[tz]
                                neighbors &= (neighbors - 1)
                                try enqueue(lit, (p * n + v - 1) * 2, -1)
                            }
                        }
                    }
                }
            }
        }
        return nil
    }

    private static func distinctPreservingOrder(_ items: [Int]) -> [Int] {
        var seen = Set<Int>()
        var out = [Int]()
        for item in items where seen.insert(item).inserted {
            out.append(item)
        }
        return out
    }
}
