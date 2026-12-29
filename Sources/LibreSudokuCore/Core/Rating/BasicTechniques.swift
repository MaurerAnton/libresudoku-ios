// SPDX-License-Identifier: GPL-3.0-only
import Foundation

public enum BasicTechniques {
    public static func singles(
        _ s: LogicalState,
        hidden: Bool,
        fullHouse: Bool = true,
        naked: Bool = true,
        focus: Int? = nil
    ) throws -> LogicalStep? {
        try findSingle(
            s,
            hidden: hidden,
            fullHouse: fullHouse,
            naked: naked,
            focus: focus
        ) { technique, cell, value, unit in
            s.place(
                technique: technique,
                cell: cell,
                value: value,
                units: unit < 0 ? [] : [unit]
            )
        }
    }

    public static func applySingle(
        _ s: LogicalState,
        hidden: Bool
    ) throws -> Technique? {
        try findSingle(s, hidden: hidden, fullHouse: true, naked: true, focus: nil) { technique, cell, value, _ in
            s.applySingle(cell, value)
            return technique
        }
    }

    private static func findSingle<T>(
        _ s: LogicalState,
        hidden: Bool,
        fullHouse: Bool = true,
        naked: Bool = true,
        focus: Int? = nil,
        found: (Technique, Int, Int, Int) throws -> T
    ) throws -> T? {
        s.indexCandidates()
        if fullHouse {
            for u in 0..<s.emptyPositions.count {
                let positions = s.emptyPositions[u]
                if population(positions) != 1 { continue }
                let cell = s.topology.firstCell(unit: u, positions: positions)
                if let focus = focus, cell != focus { continue }
                if population(s.masks[cell]) != 1 { continue }
                try s.control.tick(u + 1)
                return try found(.fullHouse, cell, firstValue(s.masks[cell]), u)
            }
            try s.control.tick(s.emptyPositions.count)
        }
        if naked {
            let cell: Int
            if focus == nil {
                cell = s.firstNakedSingle()
            } else if population(s.masks[focus!]) == 1 {
                cell = focus!
            } else {
                cell = -1
            }
            if cell >= 0 {
                return try found(.single, cell, firstValue(s.masks[cell]), -1)
            }
        }
        if !hidden { return nil }
        let n = s.n
        for (i, u) in s.topology.boxesFirst.enumerated() {
            if let focus = focus, !s.topology.cellUnits[focus].contains(u) { continue }
            let unique = focus == nil ? s.hiddenSingles[u] : (s.hiddenSingles[u] & s.masks[focus!])
            if unique == 0 { continue }
            try s.control.tick(i + 1)
            let v = firstValue(unique)
            let cell = s.topology.firstCell(unit: u, positions: s.positionMask(unit: u, value: v))
            let tech: Technique
            if u < n {
                tech = .hiddenSingleRow
            } else if u < 2 * n {
                tech = .hiddenSingleColumn
            } else {
                tech = .hiddenSingleSection
            }
            return try found(tech, cell, v, u)
        }
        try s.control.tick(s.topology.boxesFirst.count)
        return nil
    }

    public static func subset(_ s: LogicalState, k: Int, hidden: Bool) throws -> LogicalStep? {
        let n = s.n
        let minSize = hidden ? 1 : 2
        let scratch = s.scratch()
        var pool = scratch.pool
        var masks = scratch.masks
        var comboBuf = scratch.combinations[k]

        for u in 0..<s.topology.units.count {
            try s.control.check()
            let unit = s.topology.units[u]
            var count = 0
            for p in 0..<unit.count {
                let mask = hidden ? s.positionMask(unit: u, value: p + 1) : s.masks[unit[p]]
                let size = population(mask)
                if size < minSize || size > k { continue }
                pool[count] = 1 << p
                masks[count] = mask
                count += 1
            }

            var foundStep: LogicalStep?
            try combinations(count: count, k: k, control: s.control, buffer: &comboBuf) { combo in
                var union = 0
                var selected = 0
                for idx in 0..<k {
                    let i = combo[idx]
                    union |= masks[i]
                    selected |= pool[i]
                }
                if population(union) != k { return false }
                let cells = hidden ? union : selected
                let symbols = hidden ? selected : union
                let affected = hidden ? cells : (~cells)
                let removals = hidden ? (~symbols) : symbols
                var changes = [Candidate]()
                for p in 0..<unit.count {
                    if (affected & (1 << p)) == 0 { continue }
                    let c = unit[p]
                    var remove = s.masks[c] & removals
                    while remove != 0 {
                        changes.append(Candidate(c, firstValue(remove)))
                        remove &= (remove - 1)
                    }
                }
                if changes.isEmpty { return false }
                let chosenCells = (0..<unit.count).filter { (cells & (1 << $0)) != 0 }.map { unit[$0] }
                let tech: Technique
                switch k {
                case 2:
                    if hidden {
                        tech = u < n ? .hiddenPairRow : (u < 2 * n ? .hiddenPairColumn : .hiddenPairSection)
                    } else {
                        tech = u < n ? .nakedPairRow : (u < 2 * n ? .nakedPairColumn : .nakedPairSection)
                    }
                case 3:
                    tech = hidden ? .hiddenTriple : .nakedTriple
                default:
                    tech = hidden ? .hiddenQuad : .nakedQuad
                }
                foundStep = s.eliminate(
                    technique: tech,
                    changes: changes,
                    support: chosenCells,
                    symbols: values(symbols),
                    units: [u]
                )
                return true
            }
            scratch.pool = pool
            scratch.masks = masks
            scratch.combinations[k] = comboBuf
            if let step = foundStep { return step }
        }
        return nil
    }

    public static func locked(_ s: LogicalState) throws -> LogicalStep? {
        let t = s.topology
        let n = s.n
        for u in t.boxesFirst {
            try s.control.check()
            for digit in 1...n {
                let mask = s.positionMask(unit: u, value: digit)
                if population(mask) < 2 { continue }
                let first = t.firstCell(unit: u, positions: mask)
                for v in t.cellUnits[first] {
                    if v == u || (u < 2 * n && v < 2 * n) { continue }
                    if (mask & t.overlap[u][v]) != mask { continue }
                    let targets = s.positionMask(unit: v, value: digit) & (~t.overlap[v][u])
                    if targets == 0 { continue }
                    var changes = [Candidate]()
                    for p in 0..<t.units[v].count {
                        if (targets & (1 << p)) != 0 {
                            changes.append(Candidate(t.units[v][p], digit))
                        }
                    }
                    let cells = s.positionsList(unit: u, value: digit)
                    let tech: Technique
                    if u >= 2 * n && v < n {
                        tech = .pointingPairTripleRow
                    } else if u >= 2 * n {
                        tech = .pointingPairTripleColumn
                    } else if u < n {
                        tech = .rowBox
                    } else {
                        tech = .columnBox
                    }
                    return s.eliminate(
                        technique: tech,
                        changes: changes,
                        support: cells,
                        symbols: [digit],
                        units: [u, v]
                    )
                }
            }
        }
        return nil
    }
}
