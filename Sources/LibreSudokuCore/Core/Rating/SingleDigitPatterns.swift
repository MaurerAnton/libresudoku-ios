// SPDX-License-Identifier: GPL-3.0-only
import Foundation

public enum SingleDigitPatterns {
    public static func shortChain(_ s: LogicalState, kite: Bool) throws -> LogicalStep? {
        let t = s.topology
        let n = s.n
        for digit in 1...n {
            try s.control.check()
            for u in 0..<(2 * n) {
                let first = s.positionMask(unit: u, value: digit)
                if population(first) != 2 { continue }
                let left = t.firstCell(unit: u, positions: first)
                let right = t.lastCell(unit: u, positions: first)
                for v in (u + 1)..<(2 * n) {
                    try s.control.tick()
                    let sameOrientation = u / n == v / n
                    if kite == sameOrientation { continue }
                    let second = s.positionMask(unit: v, value: digit)
                    if population(second) != 2 { continue }
                    let start = t.firstCell(unit: v, positions: second)
                    let end = t.lastCell(unit: v, positions: second)
                    if left == start || left == end || right == start || right == end { continue }
                    for i in 0...1 {
                        for j in 0...1 {
                            let a = i == 0 ? right : left
                            let p = i == 0 ? left : right
                            let q = j == 0 ? start : end
                            let b = j == 0 ? end : start
                            let connected: Bool
                            if kite {
                                connected = t.box[p] == t.box[q]
                            } else if u < n {
                                connected = t.col[p] == t.col[q]
                            } else {
                                connected = t.row[p] == t.row[q]
                            }
                            if !connected {
                                continue
                            }
                            if !kite {
                                if u < n && t.col[a] == t.col[b] { continue }
                                if u >= n && t.row[a] == t.row[b] { continue }
                            }
                            let changes = s.commonEliminations(value: digit, a: a, b: b, exceptA: p, exceptB: q)
                            if changes.isEmpty { continue }
                            return s.eliminate(
                                technique: kite ? .twoStringKite : .skyscraper,
                                changes: changes,
                                support: [a, p, q, b],
                                symbols: [digit],
                                units: [u, v],
                                links: [
                                    InferenceLink(from: Candidate(a, digit), to: Candidate(p, digit), kind: .strong, unit: u),
                                    InferenceLink(from: Candidate(p, digit), to: Candidate(q, digit), kind: .weak, unit: t.sharedUnit(p, q)),
                                    InferenceLink(from: Candidate(q, digit), to: Candidate(b, digit), kind: .strong, unit: v),
                                ]
                            )
                        }
                    }
                }
            }
        }
        return nil
    }

    public static func emptyRectangle(_ s: LogicalState) throws -> LogicalStep? {
        let t = s.topology
        let n = s.n
        let scratch = s.scratch()
        var rows = scratch.pool
        var cols = scratch.masks
        defer {
            scratch.pool = rows
            scratch.masks = cols
        }

        for box in 0..<n {
            let unit = 2 * n + box
            for digit in 1...n {
                try s.control.check()
                let positions = s.positionMask(unit: unit, value: digit)
                if population(positions) < 3 { continue }
                var rowCount = 0
                var colCount = 0
                var seenCols = 0
                var pending = positions
                while pending != 0 {
                    let cell = t.firstCell(unit: unit, positions: pending)
                    let row = t.row[cell]
                    let col = t.col[cell]
                    if rowCount == 0 || rows[rowCount - 1] != row {
                        rows[rowCount] = row
                        rowCount += 1
                    }
                    if (seenCols & (1 << col)) == 0 {
                        cols[colCount] = col
                        colCount += 1
                    }
                    seenCols |= (1 << col)
                    pending &= (pending - 1)
                }
                if rowCount < 2 || colCount < 2 {
                    try s.control.tick(rowCount * colCount)
                    continue
                }
                for i in 0..<rowCount {
                    let row = rows[i]
                    for j in 0..<colCount {
                        let col = cols[j]
                        try s.control.tick()
                        let arms = t.overlap[unit][row] | t.overlap[unit][n + col]
                        if (positions & arms) != positions { continue }
                        for orientation in 0...1 {
                            for line in 0..<n {
                                let u = orientation == 0 ? (n + line) : line
                                let pair = s.positionMask(unit: u, value: digit)
                                if population(pair) != 2 { continue }
                                let left = t.firstCell(unit: u, positions: pair)
                                let right = t.lastCell(unit: u, positions: pair)
                                if t.box[left] == box || t.box[right] == box { continue }
                                for o in 0...1 {
                                    let p = o == 0 ? left : right
                                    let q = o == 0 ? right : left
                                    if orientation == 0 && t.row[p] != row { continue }
                                    if orientation == 1 && t.col[p] != col { continue }
                                    let target = orientation == 0 ? (t.row[q] * n + col) : (row * n + t.col[q])
                                    if !s.has(target, digit) || t.box[target] == box || target == p || target == q {
                                        continue
                                    }
                                    let support = s.positionsList(unit: unit, value: digit) + [p, q]
                                    return s.eliminate(
                                        technique: .emptyRectangle,
                                        changes: [Candidate(target, digit)],
                                        support: support,
                                        symbols: [digit],
                                        units: [2 * n + box, row, n + col, u],
                                        links: [InferenceLink(from: Candidate(p, digit), to: Candidate(q, digit), kind: .strong, unit: u)]
                                    )
                                }
                            }
                        }
                    }
                }
            }
        }
        return nil
    }

    public static func coloring(_ s: LogicalState, wrapOnly: Bool? = nil) throws -> LogicalStep? {
        let t = s.topology
        var left = [Int](repeating: 0, count: t.units.count)
        var right = [Int](repeating: 0, count: t.units.count)
        var color = [Int](repeating: 0, count: t.cells)
        let scratch = s.scratch()
        var queue = scratch.cells
        defer { scratch.cells = queue }
        var visited = [Bool](repeating: false, count: t.cells)
        var parentUnit = [Int](repeating: 0, count: t.cells)
        var unitColors = [Int](repeating: 0, count: t.units.count)

        func links(_ digit: Int, _ size: Int) -> [InferenceLink] {
            var out = [InferenceLink]()
            if size <= 1 { return out }
            for i in 1..<size {
                let u = parentUnit[i]
                let cell = queue[i]
                let parent = left[u] == cell ? right[u] : left[u]
                out.append(InferenceLink(from: Candidate(parent, digit), to: Candidate(cell, digit), kind: .strong, unit: u))
            }
            return out
        }

        for digit in 1...s.n {
            try s.control.check()
            for i in 0..<left.count { left[i] = -1 }
            for u in 0..<t.units.count {
                let mask = s.positionMask(unit: u, value: digit)
                if population(mask) != 2 { continue }
                left[u] = t.firstCell(unit: u, positions: mask)
                right[u] = t.lastCell(unit: u, positions: mask)
            }
            for i in 0..<visited.count { visited[i] = false }
            for start in 0..<s.board.count {
                if visited[start] || !s.has(start, digit) || !t.cellUnits[start].contains(where: { left[$0] >= 0 }) {
                    continue
                }
                for i in 0..<color.count { color[i] = -1 }
                var head = 0
                var tail = 1
                queue[0] = start
                color[start] = 0
                visited[start] = true
                for i in 0..<unitColors.count { unitColors[i] = 0 }
                var bipartite = true
                while head < tail {
                    try s.control.tick()
                    let c = queue[head]
                    head += 1
                    for u in t.cellUnits[c] {
                        unitColors[u] |= (1 << color[c])
                        if left[u] < 0 { continue }
                        let other = c == left[u] ? right[u] : left[u]
                        if color[other] == -1 {
                            color[other] = color[c] ^ 1
                            visited[other] = true
                            parentUnit[tail] = u
                            queue[tail] = other
                            tail += 1
                        } else if color[other] == color[c] {
                            bipartite = false
                        }
                    }
                }
                if !bipartite { continue }

                if wrapOnly != false {
                    for i in 0..<tail {
                        for j in (i + 1)..<tail {
                            let a = queue[i]
                            let b = queue[j]
                            if color[a] == color[b] && t.sees(a, b) {
                                let members = Array(queue[0..<tail])
                                let changes = members.filter { color[$0] == color[a] }.map { Candidate($0, digit) }
                                let colored = members.map { ColoredCandidate(candidate: Candidate($0, digit), color: color[$0]) }
                                return s.eliminate(
                                    technique: .colorWrap,
                                    changes: changes,
                                    support: members,
                                    symbols: [digit],
                                    units: [t.sharedUnit(a, b)],
                                    links: links(digit, tail),
                                    colors: colored
                                )
                            }
                        }
                    }
                }

                if wrapOnly != true {
                    var changes = [Candidate]()
                    for c in 0..<s.board.count {
                        if color[c] == -1 && s.has(c, digit) {
                            let u = t.cellUnits[c]
                            if (unitColors[u[0]] | unitColors[u[1]] | unitColors[u[2]]) == 3 {
                                changes.append(Candidate(c, digit))
                            }
                        }
                    }
                    if changes.isEmpty { continue }
                    let members = Array(queue[0..<tail])
                    let colored = members.map { ColoredCandidate(candidate: Candidate($0, digit), color: color[$0]) }
                    return s.eliminate(
                        technique: .colorTrap,
                        changes: changes,
                        support: members,
                        symbols: [digit],
                        links: links(digit, tail),
                        colors: colored
                    )
                }
            }
        }
        return nil
    }
}
