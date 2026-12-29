// SPDX-License-Identifier: GPL-3.0-only
import Foundation

public final class HintGuideBuilder {
    public let type: GameType
    private let grid: [[Cell]]
    private let notes: [Note]
    private let notesVisible: Bool
    private let n: Int
    public let topology: Topology

    public init(
        type: GameType,
        grid: [[Cell]],
        notes: [Note] = [],
        notesVisible: Bool = true
    ) {
        self.type = type
        self.grid = grid
        self.notes = notes
        self.notesVisible = notesVisible
        self.n = type.size
        self.topology = Topology.of(
            SudokuGeometry(size: n, boxHeight: type.sectionHeight, boxWidth: type.sectionWidth)
        )
    }

    public func value(_ cell: Int) -> Int {
        grid[cell / n][cell % n].value
    }

    public func cellName(_ index: Int) -> String {
        "R\(index / n + 1)C\(index % n + 1)"
    }

    public func cellsList(_ indices: [Int]) -> String {
        indices.map(cellName).joined(separator: ", ")
    }

    public func digit(_ v: Int) -> String {
        String(v, radix: 16).uppercased()
    }

    public func digitsList(_ values: [Int]) -> String {
        values.map(digit).joined(separator: ", ")
    }

    public func unitName(_ index: Int) -> String {
        switch index / n {
        case 0: return "in row \(index % n + 1)"
        case 1: return "in column \(index % n + 1)"
        default: return "in box \(index % n + 1)"
        }
    }

    public func place(_ c: Candidate, board: BoardHint) -> HintFrame {
        HintFrame(
            text: "Place \(digit(c.value)) in \(cellName(c.cell)).",
            board: board.copy(placement: c, focus: [])
        )
    }

    public func build(_ hint: SmartHint) -> HintGuide? {
        if let corr = hint as? SmartHintCorrection {
            return correction(corr)
        }
        if let ded = hint as? SmartHintDeduction {
            return deduction(ded)
        }
        return nil
    }

    private func correction(_ hint: SmartHintCorrection) -> HintGuide {
        if let cageConflict = hint.cage {
            return cageCorrection(hint.wrong, cageConflict)
        }
        let target = hint.wrong.cell
        let wrongVal = hint.wrong.value
        let peer = hint.conflicts.first
        let region: Int
        if let blocked = hint.blockage {
            switch blocked {
            case .noCandidates(let blockedCell):
                region = topology.sharedUnit(target, blockedCell)
            case .noPosition(let unit, _):
                region = unit
            }
        } else if let p = peer {
            region = topology.sharedUnit(target, p)
        } else {
            region = topology.row[target]
        }
        let look = BoardHint(region: Set(topology.units[region]))

        if let ref = hint.refutation {
            let pages = forcingPages(ref.chain, candidates: ref.candidates, entered: true)
            let lastFrame = pages.last ?? lookFrame
            return HintGuide(
                title: "Forcing chain",
                look: HintFrame(
                    text: "Check your entries \(unitName(region)). One of them blocks the solution.",
                    board: look
                ),
                reason: HintFrame(text: lastFrame.text, board: lastFrame.board, title: nil),
                move: HintFrame(
                    text: "Erase \(digit(wrongVal)) from \(cellName(target)) and leave the cell empty.",
                    board: BoardHint(mistake: target)
                ),
                action: "Erase",
                details: HintDetails(action: "Follow the chain", pages: pages)
            )
        }

        let reason: HintFrame
        switch hint.blockage {
        case .noCandidates(let blockedCell):
            let peers = topology.peers[blockedCell]
            let occupied = Array(Set(peers.filter { value($0) != 0 }.map { value($0) }))
                .flatMap { v in peers.filter { value($0) == v }.prefix(1) }
            reason = HintFrame(
                text: "Keeping \(digit(wrongVal)) in \(cellName(target)) leaves no candidates for \(cellName(blockedCell)). The highlighted cells rule out every number.",
                board: BoardHint(
                    region: Set(peers),
                    support: Set(occupied).subtracting([target]),
                    mistake: target,
                    focus: [blockedCell]
                )
            )
        case .noPosition(let unit, let missingVal):
            let empty = look.region.filter { value($0) == 0 }
            let occupied = empty.compactMap { c in
                topology.peers[c].first { value($0) == missingVal }
            }
            reason = HintFrame(
                text: "Keeping \(digit(wrongVal)) in \(cellName(target)) leaves no place for \(digit(missingVal)) \(unitName(region)). The cells marked with a cross would repeat \(digit(missingVal)).",
                board: look.copy(
                    support: Set(occupied).subtracting([target]),
                    mistake: target,
                    blocked: Set(empty)
                )
            )
        case .none:
            let explanation: String
            if let p = peer {
                explanation = "The \(digit(wrongVal)) in \(cellName(target)) conflicts with the same number in \(cellName(p))."
            } else {
                explanation = "The \(digit(wrongVal)) in \(cellName(target)) does not match the saved solution. It does not repeat any number in its row, column or box."
            }
            reason = HintFrame(
                text: explanation,
                board: look.copy(support: Set(hint.conflicts), mistake: target)
            )
        }

        let question: String
        if case .noPosition(let unit, let missingVal) = hint.blockage {
            question = "Check whether \(digit(missingVal)) still has a place \(unitName(unit))."
        } else {
            question = "Check your entries \(unitName(region)). One of them blocks the solution."
        }
        return HintGuide(
            title: "Wrong value",
            look: HintFrame(text: question, board: look),
            reason: reason,
            move: HintFrame(
                text: "Erase \(digit(wrongVal)) from \(cellName(target)) and leave the cell empty.",
                board: reason.board
            ),
            action: "Erase"
        )
    }

    private var lookFrame: HintFrame {
        HintFrame(text: "", board: BoardHint())
    }

    private func blockers(_ target: Int) -> [Int] {
        var seen = Set<Int>()
        var out = [Int]()
        for p in topology.peers[target] {
            let v = value(p)
            if v != 0 && seen.insert(v).inserted {
                out.append(p)
            }
        }
        return out
    }

    private func blockedGroups(_ target: Int, witnesses: [Int]) -> [HintFrame] {
        var byUnit = [Int: [Int]]()
        for w in witnesses {
            byUnit[topology.sharedUnit(target, w), default: []].append(w)
        }
        return byUnit.keys.sorted().compactMap { u in
            guard let group = byUnit[u] else { return nil }
            let sortedDigits = group.map { value($0) }.sorted()
            return HintFrame(
                text: "Rule out \(digitsList(sortedDigits)) in \(cellName(target)) to avoid a repeat \(unitName(u)).",
                board: BoardHint(
                    focus: [target],
                    region: Set(topology.units[u]),
                    support: Set(group)
                ),
                title: "Why this number cannot go here"
            )
        }
    }

    public func inspectCell(target: Int, hint: SmartHint, cage: CageCombinations? = nil) -> [HintFrame] {
        if target < 0 || target >= n * n || value(target) != 0 { return [] }
        if hint is SmartHintCorrection { return [] }
        if let unav = hint as? SmartHintUnavailable {
            if unav == .invalid || unav == .checkEntries || unav == .complete {
                return []
            }
        }
        let witnesses = blockers(target)
        let blockedValues = Set(witnesses.map { value($0) })
        let possible = (1...n).filter { !blockedValues.contains($0) }
        let remaining: [Int]
        if let ded = hint as? SmartHintDeduction {
            remaining = ded.candidates[target]
        } else {
            remaining = possible
        }
        let remainingSet = Set(remaining)
        let earlier = possible.filter { !remainingSet.contains($0) }
        let explanation: String
        if earlier.isEmpty {
            explanation = "The row, column and box allow \(digitsList(remaining)) in \(cellName(target))."
        } else {
            explanation = "Earlier steps ruled out \(digitsList(earlier)) in \(cellName(target)). That leaves \(digitsList(remaining))."
        }
        let result = HintFrame(
            text: explanation,
            board: BoardHint(
                focus: [target],
                candidates: Set(possible.map { Candidate(target, $0) }),
                primary: Set(remaining.map { Candidate(target, $0) }),
                removals: Set(earlier.map { Candidate(target, $0) }),
                isolatedDigit: possible.count == 1 ? possible.first : nil
            ),
            title: "Remaining candidates"
        )
        let pages = blockedGroups(target, witnesses: witnesses) + [result]
        if let cage = cage, cage.target == target {
            return pages + [inspectSum(cage, before: result.board.primary)]
        }
        return pages
    }

    private func inspectSum(_ cage: CageCombinations, before: Set<Candidate>) -> HintFrame {
        let target = cage.target
        let valid = Set(cage.examples.keys.map { Candidate(target, $0) })
        let last = cage.examples.values.first?.isEmpty ?? false
        let explanation: String
        if last {
            explanation = "The other cells add up to \(cage.total - cage.remaining). For \(cellName(target)), that leaves \(cage.total) − \(cage.total - cage.remaining) = \(cage.remaining). Its only candidate is \(digit(cage.remaining))."
        } else {
            let sums = cage.examples.keys.sorted().map { v -> String in
                let parts = ([v] + (cage.examples[v] ?? [])).map(String.init).joined(separator: " + ")
                let expression = "\(parts) = \(cage.remaining)"
                return n > 9 ? "\(digit(v)) → \(expression)" : expression
            }.joined(separator: "\n")
            let validDigits = digitsList(cage.examples.keys.sorted())
            if valid.count == 1 {
                explanation = "The cage total is \(cage.total). The empty cells need different numbers that add up to \(cage.remaining). Only \(validDigits) fits \(cellName(target)).\n\(sums)"
            } else {
                explanation = "The cage total is \(cage.total). The empty cells need different numbers that add up to \(cage.remaining). That leaves \(validDigits) in \(cellName(target)).\n\(sums)"
            }
        }
        return HintFrame(
            text: explanation,
            board: BoardHint(
                region: Set(cage.cells),
                focus: [target],
                candidates: cage.candidates.union(before),
                primary: valid,
                removals: before.subtracting(valid),
                isolatedDigit: (last && before.count == 1) ? cage.remaining : nil
            ),
            title: "Cage sum"
        )
    }

    private func single(_ hint: SmartHintDeduction, step: LogicalStep) -> HintGuide {
        guard let result = hint.placement else { return deduction(hint) }
        return singleHint(hint: hint, step: step, result: result)
    }

    private func singleHint(
        hint: SmartHintDeduction,
        step: LogicalStep,
        result: Candidate
    ) -> HintGuide {
        let target = result.cell
        let v = result.value
        let location = cellName(target)
        let peers = topology.peers[target]
        let look: HintFrame
        let reason: HintFrame
        let title: String
        var details = [HintFrame]()

        switch step.technique {
        case .fullHouse:
            title = "Full House"
            let u = step.units.first ?? topology.row[target]
            let region = Set(topology.units[u])
            look = HintFrame(
                text: "Only one cell is empty \(unitName(u)). What is missing?",
                board: BoardHint(region: region)
            )
            let present = region.map { value($0) }.filter { $0 > 0 }.sorted()
            reason = HintFrame(
                text: "You already have \(digitsList(present)). Each number must appear exactly once.",
                board: look.board.copy(focus: [target])
            )
        case .single:
            title = "Naked single"
            look = HintFrame(
                text: "Look at \(location). Which numbers can you rule out using its row, column and box?",
                board: BoardHint(focus: [target])
            )
            let blks = blockers(target)
            let excluded = hint.priorEliminations.filter { $0.cell == target }.map(\.value)
            let explanation: String
            if excluded.isEmpty {
                explanation = "The highlighted cells rule out \(digitsList(blks.map { value($0) }.sorted())). Only one number is left."
            } else {
                explanation = "In \(location), the earlier steps also ruled out \(digitsList(excluded)). Only one candidate remains."
            }
            reason = HintFrame(
                text: explanation,
                board: look.board.copy(region: Set(peers), support: Set(blks))
            )
            details = blockedGroups(target, witnesses: blks)
        default:
            title = "Hidden single"
            let u = step.units.first ?? topology.box[target]
            let region = Set(topology.units[u])
            look = HintFrame(
                text: "Where can \(digit(v)) go \(unitName(u))?",
                board: BoardHint(region: region)
            )
            let others = region.filter { value($0) == 0 && $0 != target }.sorted()
            var blockedBy = [(witness: Int, shared: Int, ruledOut: [Int])]()
            var keyIndex = [String: Int]()
            for other in others {
                guard let witness = topology.peers[other].first(where: { value($0) == v }) else { continue }
                let shared = topology.sharedUnit(witness, other)
                let key = "\(witness):\(shared)"
                if let idx = keyIndex[key] {
                    blockedBy[idx].ruledOut.append(other)
                } else {
                    keyIndex[key] = blockedBy.count
                    blockedBy.append((witness, shared, [other]))
                }
            }
            let blks = Set(blockedBy.map(\.witness))
            let previous = hint.priorEliminations
            let excluded = others.filter { c in previous.contains(Candidate(c, v)) }
            let why: String
            if others.isEmpty {
                why = "Only one cell is empty \(unitName(u)). What is missing?"
            } else if excluded.isEmpty {
                why = "The highlighted numbers rule out \(digit(v)) in the cells marked with a cross. Only one position remains."
            } else {
                why = "Earlier steps ruled out \(digit(v)) in \(cellsList(excluded)). Together with the numbers on the board, that leaves just one place."
            }
            reason = HintFrame(
                text: why,
                board: look.board.copy(support: blks, blocked: Set(others))
            )
            details = blockedBy.map { entry in
                HintFrame(
                    text: "You cannot place \(digit(v)) in \(cellsList(entry.ruledOut)). That would repeat the \(digit(v)) already \(unitName(entry.shared)) at \(cellName(entry.witness)).",
                    board: BoardHint(
                        region: Set(topology.units[entry.shared]),
                        support: [entry.witness],
                        blocked: Set(entry.ruledOut)
                    ),
                    title: "Why this number cannot go here"
                )
            }
        }
        return HintGuide(
            title: title,
            look: look,
            reason: reason,
            move: place(result, board: reason.board),
            action: "Place number",
            details: details.isEmpty ? nil : HintDetails(action: "Check the groups", pages: details)
        )
    }

    private func deduction(_ hint: SmartHintDeduction) -> HintGuide {
        if let cageStep = hint.step as? CageStep {
            return cageGuide(hint: hint, step: cageStep)
        }
        if let forcing = hint.step as? ForcingChain {
            return forcingGuide(hint: hint, proof: forcing, move: elimination(hint, board: BoardHint()))
        }
        guard let step = hint.step as? LogicalStep else { return lookGuide }
        if hint.placement != nil && step.technique != .aic, let p = hint.placement {
            return singleHint(hint: hint, step: step, result: p)
        }
        let pat = pattern(step)
        let ev = evidence(hint, step: step)
        var marks = Set<Candidate>()
        for c in pat.region {
            for v in hint.candidates[c] {
                marks.insert(Candidate(c, v))
            }
        }
        let look = HintFrame(
            text: pat.look,
            board: BoardHint(
                region: pat.region,
                candidates: marks,
                isolatedDigit: ev.isolatedDigit
            )
        )
        let reason = HintFrame(
            text: pat.reason,
            board: ev.copy(region: pat.region)
        )
        let move: HintFrame
        if let p = hint.placement {
            move = place(p, board: reason.board)
        } else {
            move = elimination(hint, board: reason.board)
        }
        return HintGuide(
            title: pat.title,
            look: look,
            reason: reason,
            move: move,
            action: hint.placement == nil ? "Update notes" : "Place number",
            details: patternDetails(hint, step: step, board: reason.board)
        )
    }

    private var lookGuide: HintGuide {
        HintGuide(
            title: "Smart hint",
            look: lookFrame,
            reason: lookFrame,
            move: lookFrame,
            action: "Close"
        )
    }

    public func review(_ hint: SmartHintDeduction, index: Int) -> HintFrame {
        let prior = hint.earlier(index: index)
        if let cageStep = prior.step as? CageStep {
            let reason = cageReason(cageStep, placement: nil)
            let result = elimination(prior, board: reason.board, reviewing: true)
            return HintFrame(
                text: reason.text + "\n\n" + result.text,
                board: result.board,
                title: "Cage sum"
            )
        }
        if let forcing = prior.step as? ForcingChain {
            return forcingReview(prior, proof: forcing)
        }
        guard let step = prior.step as? LogicalStep else {
            return elimination(prior, board: BoardHint(), reviewing: true)
        }
        let pat = pattern(step)
        let ev = evidence(prior, step: step).copy(region: pat.region)
        let result = elimination(prior, board: ev, reviewing: true)
        return HintFrame(
            text: pat.reason + "\n\n" + result.text,
            board: result.board,
            title: pat.title
        )
    }

    public func elimination(
        _ hint: SmartHintDeduction,
        board: BoardHint,
        reviewing: Bool = false
    ) -> HintFrame {
        var byTargets: [Int: [Int]] = [:]
        for r in hint.removals {
            byTargets[r.cell, default: []].append(r.value)
        }
        var grouped: [[Int]: [Int]] = [:]
        for (cell, valuesList) in byTargets {
            grouped[valuesList.sorted(), default: []].append(cell)
        }
        let message = reviewing ? "Ruled out" : "Rule out"
        let detail = grouped.keys.sorted { $0.map(String.init).joined() < $1.map(String.init).joined() }
            .compactMap { valuesList -> String? in
                guard let targets = grouped[valuesList] else { return nil }
                return "\(message) \(digitsList(valuesList)) in \(cellsList(targets.sorted()))."
            }.joined(separator: "\n")
        let affected = Set(hint.removals.map(\.cell))
        let explanation = reviewing ? detail : notePreview(hint, instruction: detail, affected: affected)
        var candidates = Set<Candidate>()
        for c in affected {
            for v in hint.candidates[c] {
                candidates.insert(Candidate(c, v))
            }
        }

        if let cageStep = hint.step as? CageStep {
            return HintFrame(
                text: explanation,
                board: board.copy(
                    candidates: cageStep.candidates.union(candidates),
                    focus: affected,
                    removals: Set(hint.removals)
                )
            )
        }
        if let forcing = hint.step as? ForcingChain {
            return HintFrame(
                text: explanation,
                board: BoardHint(
                    candidates: Set(hint.removals),
                    focus: affected,
                    isolatedDigit: forcing.assumption.value,
                    removals: Set(hint.removals)
                )
            )
        }
        guard let step = hint.step as? LogicalStep else {
            return HintFrame(text: explanation, board: board.copy(focus: affected))
        }

        let endpoints = eliminationWitnesses(step: step, board: board)
        if !endpoints.isEmpty && !reviewing {
            let iso = endpoints.first?.value
            let weak = weakLinks(from: Array(endpoints), to: hint.removals)
            return HintFrame(
                text: explanation,
                board: BoardHint(
                    candidates: endpoints.union(hint.removals),
                    isolatedDigit: iso,
                    primary: endpoints.intersection(board.primary),
                    secondary: endpoints.intersection(board.secondary),
                    focus: affected,
                    removals: Set(hint.removals),
                    links: weak
                )
            )
        }

        let lines: Set<Int>
        switch step.technique {
        case .xWing, .swordfish, .jellyfish:
            let coverUnits = Array(step.units.dropFirst(step.units.count / 2))
            lines = Set(coverUnits.flatMap { topology.units[$0] })
        case .finnedXWing:
            if let last = step.units.last {
                lines = Set(topology.units[last])
            } else {
                lines = board.region
            }
        default:
            lines = board.region
        }

        let links: [InferenceLink]
        if reviewing {
            links = board.links
        } else if step.technique == .colorTrap && affected.count <= 3 {
            var pair = [Candidate]()
            for target in hint.removals {
                if let p = board.primary.first(where: { topology.sees($0.cell, target.cell) }),
                   let s = board.secondary.first(where: { topology.sees($0.cell, target.cell) }) {
                    pair = [p, s]
                }
            }
            links = weakLinks(from: pair, to: [hint.removals.first].compactMap { $0 })
        } else {
            links = []
        }

        return HintFrame(
            text: explanation,
            board: board.copy(
                region: reviewing ? board.region : lines,
                candidates: board.candidates.union(candidates),
                removals: Set(hint.removals),
                focus: affected,
                links: links
            )
        )
    }

    private func notePreview(
        _ hint: SmartHintDeduction,
        instruction: String,
        affected: Set<Int>
    ) -> String {
        let after = hint.updateNotes(notes)
        let preview: String
        if affected.count <= 3 {
            var byCell = [Int: [Int]]()
            for note in after {
                byCell[note.row * n + note.col, default: []].append(note.value)
            }
            let lines = affected.sorted().map { index in
                "\(cellName(index)) → \(digitsList((byCell[index] ?? []).sorted()))"
            }.joined(separator: "\n")
            preview = "\(instruction)\nNotes after the move\n\(lines)"
        } else if !Set(notes).isSuperset(of: Set(after)) {
            preview = "\(instruction) Any marked cell left without notes will show all remaining candidates."
        } else {
            preview = "\(instruction) Only the marked cells will get updated notes."
        }
        return notesVisible ? preview : preview + "\nNotes are hidden. Press and hold the pencil to show them."
    }

    private func eliminationWitnesses(step: LogicalStep, board: BoardHint) -> Set<Candidate> {
        let support = step.supportCells
        guard let digit = step.eliminations.first?.value else { return [] }
        switch step.technique {
        case .xyWing:
            return Set(support.dropFirst().map { Candidate($0, digit) })
        case .xyzWing:
            return Set(support.map { Candidate($0, digit) })
        case .wWing:
            guard let first = support.first, let last = support.last else { return [] }
            return [Candidate(first, digit), Candidate(last, digit)]
        case .alsXz:
            return Set(board.candidates.filter { $0.value == digit })
        case .xChain, .xyChain, .aic, .twoStringKite, .skyscraper:
            guard let first = step.links.first?.from, let last = step.links.last?.to else { return [] }
            return first == last ? [] : [first, last]
        default:
            return []
        }
    }

    private func evidence(_ hint: SmartHintDeduction, step: LogicalStep) -> BoardHint {
        var primary = Set<Candidate>()
        var secondary = Set<Candidate>()
        let support = step.supportCells
        var candidates = Set<Candidate>()
        for c in support {
            for v in hint.candidates[c] {
                candidates.insert(Candidate(c, v))
            }
        }

        if !step.colors.isEmpty {
            for item in step.colors {
                if item.color == 0 {
                    primary.insert(item.candidate)
                } else {
                    secondary.insert(item.candidate)
                }
            }
        } else if step.technique == .alsXz {
            let aCells = Set(support.prefix(step.supportSplit))
            for c in candidates {
                if aCells.contains(c.cell) {
                    primary.insert(c)
                } else {
                    secondary.insert(c)
                }
            }
        } else if step.technique == .finnedXWing && step.units.count >= 4 {
            let coverUnits = [step.units[2], step.units[3]]
            for cell in support {
                let cand = Candidate(cell, step.value)
                if coverUnits.contains(where: { topology.units[$0].contains(cell) }) {
                    primary.insert(cand)
                } else {
                    secondary.insert(cand)
                }
            }
        } else if step.technique == .wWing, let link = step.links.first {
            primary.insert(link.from)
            primary.insert(link.to)
            if let first = support.first, let last = support.last {
                for c in candidates where c.cell == first || c.cell == last {
                    secondary.insert(c)
                }
            }
        } else if step.technique == .xyWing || step.technique == .xyzWing {
            let common = step.eliminations.first?.value ?? 0
            for c in candidates {
                if c.value == common {
                    secondary.insert(c)
                } else {
                    primary.insert(c)
                }
            }
        } else if step.technique == .emptyRectangle {
            let inside = support.dropLast(2)
            let pair = support.suffix(2)
            for cell in inside {
                primary.insert(Candidate(cell, step.value))
            }
            for cell in pair {
                secondary.insert(Candidate(cell, step.value))
            }
        } else if !step.links.isEmpty {
            for link in step.links {
                primary.insert(link.from)
                primary.insert(link.to)
            }
            if let first = step.links.first, let last = step.links.last {
                secondary.insert(first.from)
                secondary.insert(last.to)
            }
            primary.subtract(secondary)
        } else {
            for c in candidates where step.symbols.contains(c.value) {
                primary.insert(c)
            }
        }

        var conflict = Set<Int>()
        if step.technique == .colorWrap, let unit = step.units.first {
            let shared = Set(topology.units[unit])
            conflict = Set(step.eliminations.map(\.cell).filter { shared.contains($0) }.prefix(2))
        }
        return BoardHint(
            support: Set(support),
            focus: conflict,
            candidates: candidates,
            primary: primary,
            secondary: secondary,
            links: step.links,
            isolatedDigit: step.symbols.count == 1 ? step.symbols.first : nil
        )
    }

    private struct Pattern {
        let title: String
        let look: String
        let reason: String
        let region: Set<Int>
    }

    private func pattern(_ step: LogicalStep) -> Pattern {
        let units = step.units
        let support = step.supportCells
        let v = digit(step.value)
        let symbols = digitsList(step.symbols)
        let first = cellName(support.first ?? 0)
        let last = cellName(support.last ?? 0)
        func regionOf(_ unitList: [Int]) -> Set<Int> {
            Set(unitList.flatMap { topology.units[$0] })
        }
        func subset(_ title: String, hidden: Bool) -> Pattern {
            let reasonPart = hidden
                ? "Only \(cellsList(support)) can hold the numbers \(symbols). No other candidates can stay in those cells."
                : "The only candidates in \(cellsList(support)) are \(symbols). Those cells need all these numbers, so no other cell in the group can use them."
            let lookUnit = unitName(units.first ?? 0)
            return Pattern(
                title: title,
                look: "Compare the candidates \(lookUnit). Can you find \(support.count) cells that must contain a particular set of \(support.count) numbers?",
                reason: reasonPart,
                region: regionOf(units)
            )
        }
        func fish(_ title: String, finned: Bool = false) -> Pattern {
            let k = finned ? 2 : units.count / 2
            let bases = Array(units.prefix(k))
            let covers = Array(units.dropFirst(k).prefix(k))
            let isRows = (bases.first ?? 0) < n
            func nums(_ lines: [Int]) -> String {
                lines.map { String($0 % n + 1) }.joined(separator: ", ")
            }
            let look = isRows
                ? "Compare the positions of \(v) in rows \(nums(bases))."
                : "Compare the positions of \(v) in columns \(nums(bases))."
            let reason: String
            if finned {
                reason = "The four circles form an X-Wing if you ignore the squares. A \(v) in any square rules out the same cells \(unitName(units.last ?? 0))."
            } else if isRows {
                reason = "Each highlighted row needs a \(v). The only possible columns are \(nums(covers)), so each must contain a \(v) in one of the highlighted rows."
            } else {
                reason = "Each highlighted column needs a \(v). The only possible rows are \(nums(covers)), so each must contain a \(v) in one of the highlighted columns."
            }
            return Pattern(title: title, look: look, reason: reason, region: regionOf(bases))
        }
        func chain(_ title: String) -> Pattern {
            let start = step.links.first?.from ?? Candidate(0, 0)
            let end = step.links.last?.to ?? Candidate(0, 0)
            let symbol = digit(start.value)
            let why: String
            if start != end {
                why = "If \(first) is not \(symbol), then \(cellName(end.cell)) must be \(symbol). Any cell that sees both ends cannot contain it."
            } else if step.placements.isEmpty {
                why = "Putting \(symbol) in \(first) would rule itself out at the end of the chain. This candidate is impossible."
            } else {
                why = "Removing \(symbol) from \(first) forces it back at the end of the chain. It must go here."
            }
            return Pattern(
                title: title,
                look: "Start at \(first). Follow the links for candidate \(symbol).",
                reason: why,
                region: Set(support)
            )
        }

        switch step.technique {
        case .fullHouse, .single, .hiddenSingleRow, .hiddenSingleColumn, .hiddenSingleSection:
            return Pattern(title: "Single", look: "", reason: "", region: [])
        case .nakedPairRow, .nakedPairColumn, .nakedPairSection:
            return subset("Naked pair", hidden: false)
        case .hiddenPairRow, .hiddenPairColumn, .hiddenPairSection:
            return subset("Hidden pair", hidden: true)
        case .nakedTriple:
            return subset("Naked triple", hidden: false)
        case .hiddenTriple:
            return subset("Hidden triple", hidden: true)
        case .nakedQuad:
            return subset("Naked quad", hidden: false)
        case .hiddenQuad:
            return subset("Hidden quad", hidden: true)
        case .pointingPairTripleRow, .pointingPairTripleColumn, .rowBox, .columnBox:
            let tit = (units.first ?? 0) >= 2 * n ? "Pointing candidates" : "Box-line reduction"
            let u0 = units.first ?? 0
            let uLast = units.last ?? 0
            return Pattern(
                title: tit,
                look: "Find all possible positions for \(v) \(unitName(u0)). What do they have in common?",
                reason: "The only possible cells for \(symbols) \(unitName(uLast)) are \(cellsList(support)). All are \(unitName(u0)), so no other cell \(unitName(u0)) can contain \(symbols).",
                region: regionOf(Array(units.prefix(1)))
            )
        case .xWing:
            return fish("X-Wing")
        case .swordfish:
            return fish("Swordfish")
        case .jellyfish:
            return fish("Jellyfish")
        case .finnedXWing:
            return fish("Finned X-Wing", finned: true)
        case .xyWing, .xyzWing:
            let isXY = step.technique == .xyWing
            let w1 = cellName(support.count > 1 ? support[1] : 0)
            let commonDig = digit(step.eliminations.first?.value ?? 0)
            return Pattern(
                title: isXY ? "XY-Wing" : "XYZ-Wing",
                look: "Compare \(first) with its two neighbours, \(w1) and \(last).",
                reason: isXY
                    ? "Either choice in \(first) forces at least one of \(w1) and \(last) to be \(commonDig). Any cell that sees both cannot be \(commonDig)."
                    : "If \(first) is not \(commonDig), at least one of \(w1) and \(last) must be \(commonDig). Rule it out where all three cells are visible.",
                region: Set(support)
            )
        case .wWing:
            let s1 = cellName(support.count > 1 ? support[1] : 0)
            let s2 = cellName(support.count > 2 ? support[2] : 0)
            let zz = digit(step.symbols.last ?? 0)
            return Pattern(
                title: "W-Wing",
                look: "What do the two candidates in \(first) and \(last) have in common?",
                reason: "A \(v) must go in \(s1) or \(s2). Either choice forces one of the two outer cells to be \(zz).",
                region: Set(support)
            )
        case .skyscraper, .twoStringKite:
            let u0 = unitName(units.first ?? 0)
            let u1 = unitName(units.count > 1 ? units[1] : 0)
            let s1 = cellName(support.count > 1 ? support[1] : 0)
            let s2 = cellName(support.count > 2 ? support[2] : 0)
            return Pattern(
                title: step.technique == .skyscraper ? "Skyscraper" : "Two-string kite",
                look: "There are two places for \(v) \(u0) and two \(u1). Which two positions conflict?",
                reason: "\(s1) and \(s2) cannot both be \(v). At least one of the two ends (\(first) or \(last)) must be \(v).",
                region: regionOf(units)
            )
        case .emptyRectangle:
            let prev = cellName(support.count >= 2 ? support[support.count - 2] : 0)
            return Pattern(
                title: "Empty rectangle",
                look: "Find all possible positions for \(v) \(unitName(units.first ?? 0)). What do they have in common?",
                reason: "Either \(prev) or \(last) must contain \(v). If \(prev) contains \(v), all remaining positions for \(v) in the box lie on one line. That line rules out the same cell as a \(v) in \(last).",
                region: regionOf(Array(units.prefix(1)))
            )
        case .colorWrap, .colorTrap:
            let isWrap = step.technique == .colorWrap
            return Pattern(
                title: isWrap ? "Color contradiction" : "Color trap",
                look: "Find the groups where \(v) has only two possible positions. Follow the links between those cells.",
                reason: isWrap
                    ? "Each line joins opposite choices. Two identical shapes \(unitName(units.first ?? 0)) cannot both be \(v), so every mark of that shape is false."
                    : "Either all circles or all squares are \(v). A cell that sees both shapes can never be \(v).",
                region: Set(support)
            )
        case .xChain:
            return chain("X-Chain")
        case .xyChain:
            return chain("XY-Chain")
        case .aic:
            return chain("Alternating inference chain")
        case .alsXz:
            let left = cellsList(Array(support.prefix(step.supportSplit)))
            let right = cellsList(Array(support.dropFirst(step.supportSplit)))
            let z = digit(step.symbols.last ?? 0)
            return Pattern(
                title: "Almost locked sets",
                look: "Compare the groups \(left) and \(right). Each has one more candidate than cells.",
                reason: "Both groups cannot use \(v) at once. If neither used \(z), both would need \(v). So at least one group contains \(z).",
                region: Set(support)
            )
        }
    }

    // MARK: - Pattern Details

    private func patternDetails(_ hint: SmartHintDeduction, step: LogicalStep, board: BoardHint) -> HintDetails? {
        switch step.technique {
        case .xyWing, .xyzWing, .wWing:
            return HintDetails(action: "Try each case", pages: wingCases(hint, step: step))
        case .xWing, .finnedXWing:
            return HintDetails(action: "Try each case", pages: xWingCases(step: step, board: board))
        case .swordfish, .jellyfish:
            return HintDetails(action: "Check the groups", pages: fishLines(step: step))
        case .emptyRectangle:
            return HintDetails(action: "Try each case", pages: rectangleCases(step: step))
        case .colorTrap, .colorWrap:
            return HintDetails(action: "Check the pairs", pages: colorPairs(step: step, board: board))
        case .alsXz:
            return HintDetails(action: "Check the groups", pages: almostLockedSets(step: step, board: board))
        default:
            let links = chainLinks(step: step)
            return links.isEmpty ? nil : HintDetails(action: "Follow the chain", pages: links)
        }
    }

    private func xWingCases(step: LogicalStep, board: BoardHint) -> [HintFrame] {
        guard step.units.count >= 4 else { return [] }
        let first = step.units[0]
        let second = step.units[1]
        let coverA = step.units[2]
        let coverB = step.units[3]
        let covers = Set(topology.units[coverA]).union(topology.units[coverB])
        let corners = board.primary
        let fins = board.secondary
        let v = digit(step.value)
        let other = corners.filter { topology.units[second].contains($0.cell) }
        var frames = [HintFrame]()
        for start in corners where topology.units[first].contains(start.cell) {
            let line = topology.units[coverA].contains(start.cell) ? coverA : coverB
            let lineOpp = other.filter { topology.units[line].contains($0.cell) }
            guard let blocked = lineOpp.first else { continue }
            let forcedList = other.filter { $0 != blocked }
            guard let forced = forcedList.first else { continue }
            let why = "Suppose \(cellName(start.cell)) is \(v). This rules out \(cellName(blocked.cell)), leaving only \(cellName(forced.cell)) for \(v) \(unitName(second))."
            let text = fins.isEmpty ? why : "Assume \(v) is absent from the marked squares (\(cellsList(fins.map(\.cell)))). \(why)"
            frames.append(
                HintFrame(
                    text: text,
                    board: BoardHint(
                        region: covers,
                        candidates: corners.union(fins),
                        isolatedDigit: step.value,
                        focus: [start.cell],
                        secondary: fins,
                        primary: [start, forced],
                        removals: corners.subtracting([start, forced]).union(fins)
                    ),
                    title: "Testing a possibility"
                )
            )
        }
        if fins.isEmpty { return frames }
        if let box = step.units.last {
            frames.append(
                HintFrame(
                    text: "Now suppose one of the squares is \(v). This rules out every other position \(unitName(box)), including the ones the X-Wing ruled out there.",
                    board: BoardHint(
                        region: Set(topology.units[box]),
                        candidates: corners.union(fins),
                        isolatedDigit: step.value,
                        secondary: fins
                    ),
                    title: "Testing a possibility"
                )
            )
        }
        return frames
    }

    private func fishLines(step: LogicalStep) -> [HintFrame] {
        let baseUnits = step.units.prefix(step.units.count / 2)
        return baseUnits.map { line in
            let region = Set(topology.units[line])
            let positions = step.supportCells.filter { region.contains($0) }
            let marks = Set(positions.map { Candidate($0, step.value) })
            return HintFrame(
                text: "The only places for \(digit(step.value)) \(unitName(line)) are \(cellsList(positions)). Exactly one of them must be \(digit(step.value)).",
                board: BoardHint(
                    region: region,
                    candidates: marks,
                    isolatedDigit: step.value,
                    primary: marks
                ),
                title: step.technique == .swordfish ? "Swordfish" : "Jellyfish"
            )
        }
    }

    private func rectangleCases(step: LogicalStep) -> [HintFrame] {
        guard step.units.count >= 3, let link = step.links.first, let elim = step.eliminations.first else {
            return []
        }
        let box = step.units[0]
        let row = step.units[1]
        let column = step.units[2]
        let p = link.from
        let q = link.to
        let blockedLine = topology.units[row].contains(p.cell) ? row : column
        let remainingLine = blockedLine == row ? column : row
        let otherLine = topology.sharedUnit(q.cell, elim.cell)
        let inside = Set(step.supportCells.dropLast(2).map { Candidate($0, step.value) })
        let blocked = inside.filter { topology.units[blockedLine].contains($0.cell) }
        let v = digit(step.value)
        let pair = Set([p, q])
        return [
            HintFrame(
                text: "If \(cellName(p.cell)) is \(v), it rules out the crossed positions \(unitName(box)). Every remaining place for \(v) in that box is \(unitName(remainingLine)).",
                board: BoardHint(
                    region: Set(topology.units[box]).union(topology.units[remainingLine]),
                    candidates: pair.union(inside),
                    secondary: [p],
                    removals: blocked.union([q]),
                    primary: inside.subtracting(blocked),
                    links: step.links,
                    isolatedDigit: step.value
                ),
                title: "Testing a possibility"
            ),
            HintFrame(
                text: "If \(cellName(q.cell)) is \(v), no other cell \(unitName(otherLine)) can be \(v). Which cell is ruled out in both cases?",
                board: BoardHint(
                    region: Set(topology.units[otherLine]),
                    candidates: pair,
                    secondary: [q],
                    removals: [p],
                    links: step.links,
                    isolatedDigit: step.value
                ),
                title: "Testing a possibility"
            ),
        ]
    }

    private func wingCases(_ hint: SmartHintDeduction, step: LogicalStep) -> [HintFrame] {
        let support = step.supportCells
        func forcedWing(assumption: Candidate, wing: Int) -> HintFrame {
            let shared = topology.sharedUnit(assumption.cell, wing)
            let blocked = Candidate(wing, assumption.value)
            let forcedVal = step.eliminations.first?.value ?? 0
            let forced = Candidate(wing, forcedVal)
            return HintFrame(
                text: "Suppose \(cellName(assumption.cell)) is \(digit(assumption.value)). That rules out \(digit(assumption.value)) in \(cellName(wing)) because both cells are \(unitName(shared)). Only \(digit(forcedVal)) remains in \(cellName(wing)).",
                board: BoardHint(
                    region: Set(topology.units[shared]),
                    candidates: [assumption, blocked, forced],
                    secondary: [assumption],
                    removals: [blocked],
                    primary: [forced],
                    links: [InferenceLink(from: assumption, to: blocked, kind: .weak, unit: shared)]
                ),
                title: "Testing a possibility"
            )
        }

        switch step.technique {
        case .xyWing, .xyzWing:
            guard let pivot = support.first else { return [] }
            let common = step.eliminations.first?.value ?? 0
            return hint.candidates[pivot].map { v in
                let assumption = Candidate(pivot, v)
                if v == common {
                    return HintFrame(
                        text: "Suppose \(cellName(pivot)) is \(digit(common)). That rules out \(digit(common)) in every cell that sees \(cellName(pivot)).",
                        board: BoardHint(
                            region: Set(support),
                            candidates: [assumption],
                            secondary: [assumption],
                            isolatedDigit: common
                        ),
                        title: "Testing a possibility"
                    )
                } else if let wing = support.dropFirst().first(where: { hint.candidates[$0].contains(v) }) {
                    return forcedWing(assumption: assumption, wing: wing)
                }
                return forcedWing(assumption: assumption, wing: support.last ?? pivot)
            }
        case .wWing:
            guard let link = step.links.first, let first = support.first, let last = support.last else { return [] }
            return [
                forcedWing(assumption: link.from, wing: first),
                forcedWing(assumption: link.to, wing: last),
            ]
        default:
            return []
        }
    }

    private func colorPairs(step: LogicalStep, board: BoardHint) -> [HintFrame] {
        step.links.map { link in
            let pair = Set([link.from, link.to])
            return HintFrame(
                text: "The only places for \(digit(step.value)) \(unitName(link.unit)) are \(cellName(link.from.cell)) and \(cellName(link.to.cell)). Exactly one is right, so we mark them with different shapes.",
                board: BoardHint(
                    region: Set(topology.units[link.unit]),
                    candidates: pair,
                    isolatedDigit: step.value,
                    primary: pair.intersection(board.primary),
                    secondary: pair.intersection(board.secondary),
                    links: [link]
                ),
                title: "Why the shapes alternate"
            )
        }
    }

    private func almostLockedSets(step: LogicalStep, board: BoardHint) -> [HintFrame] {
        let groups = [board.primary, board.secondary]
        let z = digit(step.symbols.count > 1 ? step.symbols[1] : 0)
        let x = digit(step.symbols.first ?? 0)
        let lockedFrames = groups.enumerated().compactMap { index, group -> HintFrame? in
            guard index < step.units.count else { return nil }
            let excluded = group.filter { $0.value == (step.symbols.count > 1 ? step.symbols[1] : 0) }
            let remaining = Array(Set(group.subtracting(excluded).map(\.value))).sorted()
            let positions = Array(Set(group.map(\.cell))).sorted()
            return HintFrame(
                text: "Suppose \(cellsList(positions)) had no \(z). The group would need every remaining number (\(digitsList(remaining))) to fill its cells.",
                board: BoardHint(
                    region: Set(topology.units[step.units[index]]),
                    support: Set(positions),
                    primary: group.intersection(board.primary),
                    secondary: group.intersection(board.secondary),
                    candidates: group,
                    removals: Set(excluded)
                ),
                title: "Almost locked sets"
            )
        }
        let xVal = step.symbols.first ?? 0
        let first = Set(groups[0].filter { $0.value == xVal })
        let second = Set(groups[1].filter { $0.value == xVal })
        let linkFrame = HintFrame(
            text: "Each circle sees every square, so the two groups cannot both use \(x). At least one of them must use \(z).",
            board: BoardHint(
                candidates: first.union(second),
                isolatedDigit: xVal,
                primary: first,
                secondary: second,
                links: weakLinks(from: Array(first), to: Array(second))
            ),
            title: "Almost locked sets"
        )
        return lockedFrames + [linkFrame]
    }

    public func weakLinks(from: [Candidate], to: [Candidate]) -> [InferenceLink] {
        if from.count * to.count > 6 { return [] }
        var out = [InferenceLink]()
        for target in to {
            for source in from {
                out.append(
                    InferenceLink(
                        from: source,
                        to: target,
                        kind: .weak,
                        unit: topology.sharedUnit(source.cell, target.cell)
                    )
                )
            }
        }
        return out
    }

    private func chainLinks(step: LogicalStep) -> [HintFrame] {
        if step.links.count < 2 { return [] }
        return step.links.map { link in
            let from = link.from
            let to = link.to
            let strong = link.kind == .strong
            let line: String
            if link.unit == -1 {
                line = strong
                    ? "If \(cellName(from.cell)) is not \(digit(from.value)), the only other option is \(digit(to.value))."
                    : "If \(cellName(from.cell)) is \(digit(from.value)), it cannot also be \(digit(to.value))."
            } else {
                line = strong
                    ? "Only two cells \(unitName(link.unit)) can hold \(digit(from.value)). If it is not in \(cellName(from.cell)), it must be in \(cellName(to.cell))."
                    : "A \(digit(from.value)) in \(cellName(from.cell)) rules out the same number in \(cellName(to.cell)). Both cells are \(unitName(link.unit))."
            }
            return HintFrame(
                text: line,
                board: BoardHint(
                    region: link.unit == -1 ? [from.cell] : Set(topology.units[link.unit]),
                    candidates: [from, to],
                    isolatedDigit: from.value == to.value ? from.value : nil,
                    primary: [strong ? to : from],
                    removals: [strong ? from : to],
                    links: [link]
                )
            )
        }
    }

    // MARK: - Cage Guide & Forcing Guide

    public func cageCorrection(_ entry: Candidate, _ conflict: CageConflict) -> HintGuide {
        let look = BoardHint(region: Set(conflict.cells))
        let filled = conflict.cells.filter { value($0) != 0 }
        let empty = look.region.subtracting(filled)
        let numbers = filled.map { value($0) }
        let left = conflict.total - numbers.reduce(0, +)
        let subtraction = "\(conflict.total) − \(numbers.reduce(0, +)) = \(left)"
        let wrong = digit(entry.value)
        let target = cellName(entry.cell)
        let board = look.copy(
            support: Set(filled).subtracting([entry.cell]),
            focus: empty,
            mistake: entry.cell
        )
        func addition(_ vals: [Int]) -> String {
            vals.count == 1 ? String(vals[0]) : vals.map(String.init).joined(separator: " + ") + " = \(vals.reduce(0, +))"
        }
        let reason: HintFrame
        switch conflict.reason {
        case .duplicate(let other):
            reason = HintFrame(
                text: "\(target) and \(cellName(other)) both contain \(wrong). A number can only appear once in a cage.",
                board: board.copy(support: [other], focus: [])
            )
        case .wrongTotal:
            reason = HintFrame(
                text: "With \(wrong) in \(target), the numbers add up to \(addition(numbers)). The cage total must be \(conflict.total).",
                board: board
            )
        case .outsideRange(let bound):
            let isMin = left < bound.reduce(0, +)
            let template = isMin
                ? "With \(wrong) in \(target), the remaining cells must add up to \(subtraction). The smallest possible sum without repeats is \(addition(bound))."
                : "With \(wrong) in \(target), the remaining cells must add up to \(subtraction). The largest possible sum without repeats is \(addition(bound))."
            reason = HintFrame(text: template, board: board)
        case .lastBlocked(let cell, let blocker):
            reason = HintFrame(
                text: "That leaves \(subtraction) for \(cellName(cell)). The number \(digit(left)) is already in \(cellName(blocker)), so it cannot go here.",
                board: board.copy(support: board.support.union([blocker]).subtracting([entry.cell]))
            )
        case .noAssignment(let candidates):
            reason = HintFrame(
                text: "With \(wrong) in \(target), the remaining cells must add up to \(subtraction). You cannot place the candidates to make that sum without repeats.",
                board: board.copy(candidates: candidates)
            )
        }
        return HintGuide(
            title: "Wrong value",
            look: HintFrame(
                text: "Check the highlighted cage. Can you make \(conflict.total) without repeating a number?",
                board: look
            ),
            reason: reason,
            move: HintFrame(
                text: "Erase \(wrong) from \(target) and leave the cell empty.",
                board: look.copy(mistake: entry.cell)
            ),
            action: "Erase"
        )
    }

    public func cageGuide(_ hint: SmartHintDeduction, _ step: CageStep) -> HintGuide {
        let filled = step.cells.filter { value($0) != 0 }
        let empty = step.cells.filter { value($0) == 0 }
        let look = BoardHint(region: Set(step.cells))
        if let placement = hint.placement, empty.count == 1 {
            let reasonBoard = look.copy(support: Set(filled), focus: [placement.cell])
            let explanation = filled.isEmpty
                ? "There is only one cell in this cage, so its value is the total, \(step.total)."
                : "The cage total is \(step.total). Subtract \(filled.reduce(0) { $0 + value($1) }), the sum of the filled cells."
            return HintGuide(
                title: "Cage sum",
                look: HintFrame(text: "Find the cage with a total of \(step.total). Which number is missing?", board: look),
                reason: HintFrame(text: explanation, board: reasonBoard),
                move: place(placement, board: reasonBoard),
                action: "Place number"
            )
        }
        if let placement = hint.placement, empty.count == 2,
           let partner = empty.first(where: { $0 != placement.cell }) {
            func options(_ idx: Int) -> String {
                digitsList(step.candidates.filter { $0.cell == idx }.map(\.value).sorted())
            }
            let reasonBoard = look.copy(support: Set(filled), candidates: step.candidates)
            let other = Candidate(partner, step.remaining - placement.value)
            return HintGuide(
                title: "Cage pair",
                look: HintFrame(
                    text: "The highlighted cage adds up to \(step.total). Which two numbers could fill the empty cells?",
                    board: look
                ),
                reason: HintFrame(
                    text: "The two cells must add up to \(step.remaining). Choose one number from \(cellName(placement.cell)) (\(options(placement.cell))) and one from \(cellName(partner)) (\(options(partner))). They must be different.",
                    board: reasonBoard
                ),
                move: HintFrame(
                    text: "\(placement.value) + \(other.value) = \(step.remaining). Place \(digit(placement.value)) in \(cellName(placement.cell)).",
                    board: reasonBoard.copy(placement: placement, primary: [other])
                ),
                action: "Place number"
            )
        }
        let reason = cageReason(step, placement: hint.placement)
        let move = hint.placement.map { place($0, board: reason.board) } ?? elimination(hint, board: reason.board)
        return HintGuide(
            title: "Cage sum",
            look: HintFrame(
                text: "Look at the cage with a total of \(step.total). Which numbers can fill the empty cells without repeating?",
                board: look
            ),
            reason: reason,
            move: move,
            action: hint.placement != nil ? "Place number" : "Update notes"
        )
    }

    public func cageReason(_ step: CageStep, placement: Candidate?) -> HintFrame {
        let options = Set(step.combinations.flatMap { $0 })
        var support = Set(step.cells.filter { value($0) != 0 })
        let sums = step.combinations.map { nums in
            nums.map(String.init).joined(separator: " + ") + " = \(step.remaining)"
        }.joined(separator: "\n")
        let intro = step.remaining == step.total ? "" : "\(step.total) − \(step.total - step.remaining) = \(step.remaining)\n"
        let prompt: String
        if let placement = placement {
            let possible = step.candidates.filter { $0.cell == placement.cell }.map(\.value)
            let missing = options.subtracting(possible)
            if !missing.isEmpty && possible.filter { options.contains($0) }.count == 1 {
                for v in missing {
                    if let peer = topology.peers[placement.cell].first(where: { value($0) == v }) {
                        support.insert(peer)
                    }
                }
                prompt = "\(digitsList(missing.sorted())) cannot go in \(cellName(placement.cell)). Which number is left?"
            } else {
                prompt = "Which number must go in \(cellName(placement.cell)) for the rest to fit?"
            }
        } else {
            prompt = "Check where each number can go. Make sure the others still fit."
        }
        let template = step.combinations.count == 1
            ? "Only one set of numbers fits.\n\(sums)\n\(prompt)"
            : "These are the only sets that fit.\n\(sums)\n\(prompt)"
        return HintFrame(
            text: intro + template,
            board: BoardHint(
                region: Set(step.cells),
                support: support,
                candidates: step.candidates,
                primary: step.viable,
                focus: placement.map { [$0.cell] } ?? []
            )
        )
    }

    public func forcingGuide(_ hint: SmartHintDeduction, proof: ForcingChain, move: HintFrame) -> HintGuide {
        let target = proof.assumption.cell
        let cands = Set(hint.candidates[target].map { Candidate(target, $0) })
        let pages = forcingPages(proof, candidates: hint.candidates)
        let lastPage = pages.last ?? HintFrame(text: "", board: BoardHint(
            candidates: cands,
            focus: [target]
        ))
        return HintGuide(
            title: "Forcing chain",
            look: HintFrame(
                text: "Check the candidates in \(cellName(target)). Can you spot one that would lead to a contradiction?",
                board: BoardHint(focus: [target], candidates: cands)
            ),
            reason: HintFrame(text: lastPage.text, board: lastPage.board, title: nil),
            move: move,
            action: "Update notes",
            details: HintDetails(action: "Follow the chain", pages: pages)
        )
    }

    public func forcingReview(_ hint: SmartHintDeduction, proof: ForcingChain) -> HintFrame {
        let pages = forcingPages(proof, candidates: hint.candidates)
        let conclusion = pages.last ?? HintFrame(text: "", board: BoardHint())
        let combined = pages.map(\.text).joined(separator: "\n\n")
        return HintFrame(
            text: combined,
            board: conclusion.board.copy(removals: [proof.assumption]),
            title: "Forcing chain"
        )
    }

    public func forcingPages(
        _ proof: ForcingChain,
        candidates: [[Int]],
        entered: Bool = false
    ) -> [HintFrame] {
        let assumed = proof.assumption
        let start = cellName(assumed.cell)
        let v = digit(assumed.value)
        var pages = [HintFrame]()
        var placed = [Candidate]()
        var placedSet = Set<Candidate>()
        placed.append(assumed)
        placedSet.insert(assumed)

        func overlay() -> BoardHint {
            let cands = entered ? Set(placed.filter { $0 != assumed }) : placedSet
            return BoardHint(
                hypothetical: true,
                candidates: cands,
                secondary: entered ? [] : [assumed],
                mistake: entered ? assumed.cell : nil
            )
        }

        func otherEmpty(_ region: Set<Int>) -> Set<Int> {
            Set(region.filter { idx in value(idx) == 0 && !placedSet.contains(where: { $0.cell == idx }) })
        }

        pages.append(
            HintFrame(
                text: entered
                    ? "What happens if we keep \(v) in \(start)? Circles show the moves that would follow. Your board stays unchanged."
                    : "Suppose \(start) is \(v). The square marks this choice. Circles show the moves it forces. The board stays unchanged.",
                board: overlay(),
                title: "Testing a possibility"
            )
        )
        for step in proof.steps {
            guard let forced = step.placements.first else { continue }
            placed.append(forced)
            placedSet.insert(forced)
            let current = overlay().copy(primary: [forced], focus: [forced.cell])
            if let group = step.units.first {
                let region = Set(topology.units[group])
                let before = region.filter { candidates[$0].contains(forced.value) }.sorted()
                let why = before.count <= 1
                    ? "The only place for \(digit(forced.value)) \(unitName(group)) is \(cellName(forced.cell))."
                    : "The possible places for \(digit(forced.value)) \(unitName(group)) were \(cellsList(before)). Now only \(cellName(forced.cell)) is possible."
                pages.append(
                    HintFrame(
                        text: why,
                        board: current.copy(region: region, blocked: otherEmpty(region)),
                        title: step.technique == .fullHouse ? "Full House" : "Hidden single"
                    )
                )
            } else {
                let peers = topology.peers[forced.cell]
                let before = candidates[forced.cell]
                let causes = placed.filter { $0.cell != forced.cell && peers.contains($0.cell) && before.contains($0.value) }
                let why: String
                if causes.isEmpty {
                    why = "The only candidate left in \(cellName(forced.cell)) is \(digit(forced.value))."
                } else if causes.count == 1 {
                    let c = causes[0]
                    why = "The options in \(cellName(forced.cell)) were \(digitsList(before)). With \(digit(c.value)) in \(cellName(c.cell)), only \(digit(forced.value)) remains."
                } else {
                    why = "The options in \(cellName(forced.cell)) were \(digitsList(before)). The numbers in \(cellsList(causes.map(\.cell))) rule out all but \(digit(forced.value))."
                }
                pages.append(
                    HintFrame(
                        text: why,
                        board: current.copy(region: Set(peers), support: Set(causes.map(\.cell))),
                        title: "Naked single"
                    )
                )
            }
        }

        switch proof.blockage {
        case .noCandidates(let blockedCell):
            pages.append(
                HintFrame(
                    text: "Starting with \(v) in \(start) forces a sequence of moves that leaves \(cellName(blockedCell)) with no candidates. The starting choice is impossible.",
                    board: overlay().copy(region: Set(topology.peers[blockedCell]), focus: [blockedCell]),
                    title: "Contradiction"
                )
            )
        case .noPosition(let unit, let blockedVal):
            let region = Set(topology.units[unit])
            pages.append(
                HintFrame(
                    text: "Starting with \(v) in \(start) forces a sequence of moves that leaves no place for \(digit(blockedVal)) \(unitName(unit)). The starting choice is impossible.",
                    board: overlay().copy(region: region, blocked: otherEmpty(region)),
                    title: "Contradiction"
                )
            )
        }
        return pages
    }
}
