// SPDX-License-Identifier: GPL-3.0-only
import Foundation

public enum AlsTechniques {
    private struct Als {
        let cells: [Int]
        let symbols: Int
        let unit: Int
    }

    public static func xz(_ s: LogicalState) throws -> LogicalStep? {
        let t = s.topology
        var sets = [Als]()
        let scratch = s.scratch()
        var pool = scratch.pool
        var witnesses = scratch.cells
        defer {
            scratch.pool = pool
            scratch.cells = witnesses
        }

        for u in 0..<t.units.count {
            try s.control.check()
            for k in 1...s.control.limits.maxAlsSize {
                var count = 0
                for cell in t.units[u] {
                    let pop = population(s.masks[cell])
                    if pop >= 2 && pop <= k + 1 {
                        pool[count] = cell
                        count += 1
                    }
                }
                if k == 1 && u >= t.n {
                    try s.control.tick(count)
                    continue
                }
                var comboBuf = scratch.combinations[k]
                try combinations(count: count, k: k, control: s.control, buffer: &comboBuf) { indices in
                    var union = 0
                    for idx in 0..<k {
                        union |= s.masks[pool[indices[idx]]]
                    }
                    if population(union) != k + 1 { return false }
                    if u >= 2 * t.n {
                        let first = pool[indices[0]]
                        let allSameRow = (0..<k).allSatisfy { t.row[pool[indices[$0]]] == t.row[first] }
                        let allSameCol = (0..<k).allSatisfy { t.col[pool[indices[$0]]] == t.col[first] }
                        if allSameRow || allSameCol { return false }
                    }
                    let cells = (0..<k).map { pool[indices[$0]] }
                    sets.append(Als(cells: cells, symbols: union, unit: u))
                    return false
                }
                scratch.combinations[k] = comboBuf
            }
        }

        for i in 0..<sets.count {
            let a = sets[i]
            for j in (i + 1)..<sets.count {
                try s.control.tick()
                let b = sets[j]
                let common = a.symbols & b.symbols
                if population(common) < 2 { continue }
                if a.cells.contains(where: { b.cells.contains($0) }) { continue }
                var restricted = common
                while restricted != 0 {
                    let x = firstValue(restricted)
                    restricted &= (restricted - 1)
                    let restrictedToPeers = a.cells.allSatisfy { ac in
                        !s.has(ac, x) || b.cells.allSatisfy { bc in
                            !s.has(bc, x) || t.sees(ac, bc)
                        }
                    }
                    if !restrictedToPeers { continue }
                    var others = common & (~bit(x))
                    while others != 0 {
                        let z = firstValue(others)
                        others &= (others - 1)
                        var count = 0
                        for c in a.cells where s.has(c, z) {
                            witnesses[count] = c
                            count += 1
                        }
                        for c in b.cells where s.has(c, z) {
                            witnesses[count] = c
                            count += 1
                        }
                        let changes = s.commonEliminations(value: z, seenBy: witnesses, count: count)
                        if changes.isEmpty { continue }
                        return s.eliminate(
                            technique: .alsXz,
                            changes: changes,
                            support: a.cells + b.cells,
                            symbols: [x, z],
                            units: [a.unit, b.unit],
                            split: a.cells.count
                        )
                    }
                }
            }
        }
        return nil
    }
}
