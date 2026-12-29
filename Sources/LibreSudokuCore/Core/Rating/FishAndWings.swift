// SPDX-License-Identifier: GPL-3.0-only
import Foundation

public enum FishTechniques {
    public static func basic(_ s: LogicalState, k: Int) throws -> LogicalStep? {
        let n = s.n
        let scratch = s.scratch()
        var pos = scratch.masks
        var bases = scratch.pool
        var comboBuf = scratch.combinations[k]

        defer {
            scratch.masks = pos
            scratch.pool = bases
            scratch.combinations[k] = comboBuf
        }

        for orientation in 0...1 {
            for digit in 1...n {
                try s.control.check()
                var count = 0
                for base in 0..<n {
                    pos[base] = s.positionMask(unit: orientation * n + base, value: digit)
                    let pop = population(pos[base])
                    if pop >= 2 && pop <= k {
                        bases[count] = base
                        count += 1
                    }
                }
                var foundStep: LogicalStep?
                try combinations(count: count, k: k, control: s.control, buffer: &comboBuf) { combo in
                    var covers = 0
                    var baseMask = 0
                    for idx in 0..<k {
                        let b = bases[combo[idx]]
                        covers |= pos[b]
                        baseMask |= (1 << b)
                    }
                    if population(covers) != k { return false }
                    var changes = [Candidate]()
                    for b in 0..<n {
                        if (baseMask & (1 << b)) != 0 { continue }
                        var targets = pos[b] & covers
                        while targets != 0 {
                            let cell = s.topology.firstCell(unit: orientation * n + b, positions: targets)
                            changes.append(Candidate(cell, digit))
                            targets &= (targets - 1)
                        }
                    }
                    if changes.isEmpty { return false }
                    var support = [Int]()
                    for idx in 0..<k {
                        let base = bases[combo[idx]]
                        for c in 0..<n {
                            if (pos[base] & (1 << c)) != 0 {
                                support.append(orientation == 0 ? base * n + c : c * n + base)
                            }
                        }
                    }
                    var units = (0..<k).map { orientation * n + bases[combo[$0]] }
                    for c in 0..<n where (covers & (1 << c)) != 0 {
                        units.append((1 - orientation) * n + c)
                    }
                    let tech: Technique = k == 2 ? .xWing : (k == 3 ? .swordfish : .jellyfish)
                    foundStep = s.eliminate(
                        technique: tech,
                        changes: changes,
                        support: support,
                        symbols: [digit],
                        units: units
                    )
                    return true
                }
                if let step = foundStep { return step }
            }
        }
        return nil
    }

    public static func finnedXWing(_ s: LogicalState) throws -> LogicalStep? {
        let n = s.n
        let t = s.topology
        let scratch = s.scratch()
        var pos = scratch.masks
        defer { scratch.masks = pos }

        for orientation in 0...1 {
            let rows = orientation == 0
            let baseSpan = rows ? t.geometry.boxHeight : t.geometry.boxWidth
            let coverSpan = rows ? t.geometry.boxWidth : t.geometry.boxHeight

            func cell(_ b: Int, _ c: Int) -> Int {
                rows ? b * n + c : c * n + b
            }

            for digit in 1...n {
                for b in 0..<n {
                    pos[b] = s.positionMask(unit: orientation * n + b, value: digit)
                }
                for b1 in 0..<n {
                    for b2 in (b1 + 1)..<n {
                        let common = pos[b1] & pos[b2]
                        let count = population(common)
                        if count < 2 { continue }
                        let all = pos[b1] | pos[b2]
                        let bothHaveFins = population(pos[b1]) > 2 && population(pos[b2]) > 2
                        let allPop = population(all)
                        if allPop < 3 || allPop > coverSpan + 1 || (bothHaveFins && b1 / baseSpan != b2 / baseSpan) {
                            try s.control.tick(count * (count - 1) / 2)
                            continue
                        }

                        var first = common
                        while first != 0 {
                            let c1 = first.trailingZeroBitCount
                            first &= (first - 1)
                            var second = first
                            while second != 0 {
                                try s.control.tick()
                                let c2 = second.trailingZeroBitCount
                                second &= (second - 1)
                                let covers = (1 << c1) | (1 << c2)
                                let fins = all & (~covers)
                                let start = (fins.trailingZeroBitCount / coverSpan) * coverSpan
                                let boxMask = ((1 << coverSpan) - 1) << start
                                if (fins & (~boxMask)) != 0 || (covers & boxMask) == 0 { continue }

                                let base = (pos[b1] & fins) != 0 ? b1 : b2
                                let baseStart = (base / baseSpan) * baseSpan
                                var changes = [Candidate]()
                                for b in baseStart..<(baseStart + baseSpan) {
                                    if b == b1 || b == b2 { continue }
                                    var targets = pos[b] & covers & boxMask
                                    while targets != 0 {
                                        let c = targets.trailingZeroBitCount
                                        changes.append(Candidate(cell(b, c), digit))
                                        targets &= (targets - 1)
                                    }
                                }
                                if changes.isEmpty { continue }
                                var support = [Int]()
                                for b in [b1, b2] {
                                    for c in 0..<n {
                                        if (pos[b] & (1 << c)) != 0 {
                                            support.append(cell(b, c))
                                        }
                                    }
                                }
                                let box = t.box[changes.first!.cell]
                                return s.eliminate(
                                    technique: .finnedXWing,
                                    changes: changes,
                                    support: support,
                                    symbols: [digit],
                                    units: [
                                        orientation * n + b1,
                                        orientation * n + b2,
                                        (1 - orientation) * n + c1,
                                        (1 - orientation) * n + c2,
                                        2 * n + box,
                                    ]
                                )
                            }
                        }
                    }
                }
            }
        }
        return nil
    }
}

public enum WingTechniques {
    public static func xyOrXyz(_ s: LogicalState, xyz: Bool) throws -> LogicalStep? {
        let t = s.topology
        let scratch = s.scratch()
        var wings = scratch.cells
        defer { scratch.cells = wings }

        let pivotPop = xyz ? 3 : 2
        for pivot in 0..<s.board.count {
            try s.control.check()
            if population(s.masks[pivot]) != pivotPop { continue }
            var count = 0
            for c in t.peers[pivot] where population(s.masks[c]) == 2 {
                wings[count] = c
                count += 1
            }
            for i in 0..<count {
                for j in (i + 1)..<count {
                    try s.control.tick()
                    let a = wings[i]
                    let b = wings[j]
                    let pm = s.masks[pivot]
                    let am = s.masks[a]
                    let bm = s.masks[b]
                    let common = am & bm
                    if population(common) != 1 || population(am | bm | pm) != 3 { continue }
                    if xyz {
                        if (am | bm) != pm { continue }
                    } else {
                        if (pm & common) != 0 || population(pm & am) != 1 || population(pm & bm) != 1 { continue }
                    }
                    let digit = firstValue(common)
                    let changes: [Candidate]
                    if xyz {
                        changes = s.commonEliminations(value: digit, seenBy: [pivot, a, b])
                    } else {
                        changes = s.commonEliminations(value: digit, a: a, b: b, exceptA: pivot, exceptB: -1)
                    }
                    if changes.isEmpty { continue }
                    return s.eliminate(
                        technique: xyz ? .xyzWing : .xyWing,
                        changes: changes,
                        support: [pivot, a, b],
                        symbols: values(pm | common)
                    )
                }
            }
        }
        return nil
    }

    public static func wWing(_ s: LogicalState) throws -> LogicalStep? {
        let t = s.topology
        let scratch = s.scratch()
        var bivalue = scratch.cells
        defer { scratch.cells = bivalue }

        var count = 0
        for c in 0..<s.board.count where population(s.masks[c]) == 2 {
            bivalue[count] = c
            count += 1
        }
        for i in 0..<count {
            for j in (i + 1)..<count {
                try s.control.check()
                let a = bivalue[i]
                let b = bivalue[j]
                if s.masks[a] != s.masks[b] || t.sees(a, b) { continue }
                var digits = s.masks[a]
                while digits != 0 {
                    let x = firstValue(digits)
                    digits &= (digits - 1)
                    let z = firstValue(s.masks[a] & (~bit(x)))
                    for u in 0..<t.units.count {
                        try s.control.tick()
                        let pair = s.positionMask(unit: u, value: x)
                        if population(pair) != 2 { continue }
                        let left = t.firstCell(unit: u, positions: pair)
                        let right = t.lastCell(unit: u, positions: pair)
                        if left == a || right == a || left == b || right == b { continue }
                        for o in 0...1 {
                            let p = o == 0 ? left : right
                            let q = o == 0 ? right : left
                            if !t.sees(a, p) || !t.sees(b, q) { continue }
                            let changes = s.commonEliminations(value: z, a: a, b: b, exceptA: p, exceptB: q)
                            if changes.isEmpty { continue }
                            return s.eliminate(
                                technique: .wWing,
                                changes: changes,
                                support: [a, p, q, b],
                                symbols: [x, z],
                                units: [u],
                                links: [InferenceLink(from: Candidate(p, x), to: Candidate(q, x), kind: .strong, unit: u)]
                            )
                        }
                    }
                }
            }
        }
        return nil
    }
}
