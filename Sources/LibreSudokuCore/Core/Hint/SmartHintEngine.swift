// SPDX-License-Identifier: GPL-3.0-only
import Foundation

public final class SmartHintEngine {
    private let limits: EvaluationLimits
    private let rater: LogicalRater

    public init(limits: EvaluationLimits = EvaluationLimits()) {
        self.limits = limits
        self.rater = LogicalRater(limits: limits)
    }

    public func find(
        type: GameType,
        board: [[Cell]],
        solution: [[Cell]],
        notes: [Note] = [],
        settings: HintSettings = HintSettings(),
        selected: Cell? = nil,
        cages: [Cage] = [],
        checkpoint: @escaping () -> Void = {}
    ) -> SmartHint {
        checkpoint()
        let n = type.size
        if type == .unspecified || board.count != n || solution.count != n ||
            board.contains(where: { $0.count != n }) || solution.contains(where: { $0.count != n }) {
            return SmartHintUnavailable.invalid
        }

        let topology = Topology.of(SudokuGeometry(size: n, boxHeight: type.sectionHeight, boxWidth: type.sectionWidth))
        let state = LogicalState(topology: topology, control: EvaluationControl(limits: limits, checkpoint: checkpoint))
        let input = board.flatMap { $0.map(\.value) }
        let answer = solution.flatMap { $0.map(\.value) }
        let focus: Int? = selected.flatMap { cell in
            (cell.row >= 0 && cell.row < n && cell.col >= 0 && cell.col < n) ? (cell.row * n + cell.col) : nil
        }

        if input.contains(where: { $0 < 0 || $0 > n }) || answer.contains(0) || !state.initialize(answer) {
            return SmartHintUnavailable.invalid
        }
        for i in 0..<input.count where input[i] != 0 && input[i] != answer[i] {
            let cell = board[i / n][i % n]
            if cell.locked {
                return SmartHintUnavailable.invalid
            }
        }
        let wrong = (0..<input.count).filter { input[$0] != 0 && input[$0] != answer[$0] }
        let killerCages: [CageRegion] = type.isKiller ? cages.verifiedCages(n: n, answer: { answer[$0] }) : []
        if !wrong.isEmpty {
            if !settings.checkWrongValue {
                return SmartHintUnavailable.checkEntries
            }
            let cell = (focus != nil && wrong.contains(focus!)) ? focus! : wrong[0]
            let entry = Candidate(cell, input[cell])
            let conflicts = topology.peers[cell].filter { input[$0] == input[cell] }
            if wrong.count > 1 || !conflicts.isEmpty || !state.initialize(input) {
                return SmartHintCorrection(wrong: entry, conflicts: conflicts)
            }
            let blockage = state.blockageAfter(cell: cell)
            do {
                let cageConflict = try killerCages.first(where: { $0.cells.contains(cell) })?.conflict(state: state, entry: entry)
                if let foundCage = cageConflict {
                    return SmartHintCorrection(wrong: entry, conflicts: conflicts, cage: foundCage)
                }
                var refutation: SmartHintRefutation?
                if blockage == nil && settings.allowForcingChains {
                    var modified = input
                    modified[cell] = 0
                    _ = state.initialize(modified)
                    if let chain = try ForcingChains.refute(state: state, assumption: entry) {
                        refutation = SmartHintRefutation(
                            chain: chain,
                            candidates: state.masks.map { values($0) }
                        )
                    }
                }
                return SmartHintCorrection(
                    wrong: entry,
                    conflicts: conflicts,
                    blockage: blockage,
                    refutation: refutation
                )
            } catch is EvaluationBudgetExceeded {
                return SmartHintCorrection(wrong: entry, conflicts: conflicts, blockage: blockage)
            } catch {
                return SmartHintCorrection(wrong: entry, conflicts: conflicts, blockage: blockage)
            }
        }

        if !state.initialize(input) {
            return SmartHintUnavailable.invalid
        }
        if state.remaining == 0 {
            return SmartHintUnavailable.complete
        }
        do {
            return try findDeduction(
                state: state,
                settings: settings,
                focus: focus,
                cages: killerCages,
                notes: notes,
                answer: answer
            )
        } catch is EvaluationBudgetExceeded {
            return SmartHintUnavailable.limit
        } catch {
            return SmartHintUnavailable.limit
        }
    }

    private func findDeduction(
        state: LogicalState,
        settings: HintSettings,
        focus: Int?,
        cages: [CageRegion],
        notes: [Note],
        answer: [Int]
    ) throws -> SmartHint {
        let n = state.n
        var marks = [Int](repeating: 0, count: n * n)
        for note in notes {
            if note.row < 0 || note.row >= n || note.col < 0 || note.col >= n || note.value < 1 || note.value > n {
                continue
            }
            let index = note.row * n + note.col
            marks[index] |= bit(note.value)
        }
        let tier: LogicTier
        switch settings.level {
        case .singles: tier = .singles
        case .basic: tier = .basic
        case .advanced: tier = .advanced
        case .chains: tier = .chains
        }

        func single(_ cell: Int?) throws -> LogicalStep? {
            try BasicTechniques.singles(
                state,
                hidden: settings.hiddenSingle,
                fullHouse: settings.fullHouse,
                naked: settings.nakedSingle,
                focus: cell
            )
        }

        let groups: [CageRegion] = cages.compactMap { group -> (CageRegion, Int)? in
            let count = group.cells.filter { state.board[$0] == 0 }.count
            if count == 0 { return nil }
            if count == 1 && !settings.fullHouse { return nil }
            if count > 1 && settings.level == .singles { return nil }
            return (group, count)
        }.sorted { $0.1 < $1.1 }.map(\.0)

        var previous = [LogicalMove]()
        var iteration = 0
        while true {
            iteration += 1
            if iteration > 2000 {
                return SmartHintUnavailable.stalled
            }
            try state.control.check()
            if try state.contradiction() {
                return SmartHintUnavailable.invalid
            }
            let singleResult: LogicalStep?
            if let focus = focus {
                singleResult = try single(focus)
            } else {
                singleResult = try single(nil)
            }
            let cageResult: CageStep?
            if groups.isEmpty {
                cageResult = nil
            } else if singleResult == nil {
                cageResult = try cageMove(state: state, groups: groups, focus: focus)
            } else if let focus = focus, singleResult!.position != focus {
                cageResult = try cageMove(state: state, groups: groups, focus: focus, focusedOnly: true)
            } else {
                cageResult = nil
            }

            let step: LogicalMove
            if let c = cageResult {
                step = c
            } else if let s = singleResult {
                step = s
            } else if let rated = try rater.afterSingles(state, tier: tier) {
                step = rated
            } else if !settings.allowForcingChains {
                return SmartHintUnavailable.filtered
            } else if let forcing = try ForcingChains.find(state: state) {
                step = forcing
            } else {
                return SmartHintUnavailable.stalled
            }

            if step.placements.contains(where: { answer[$0.cell] != $0.value }) ||
                step.eliminations.contains(where: { answer[$0.cell] == $0.value }) {
                return SmartHintUnavailable.invalid
            }

            if !step.placements.isEmpty || !alreadyMarked(step: step, state: state, marks: marks) {
                return SmartHintDeduction(
                    step: step,
                    candidates: state.masks.map { values($0) },
                    priorSteps: previous
                )
            }
            previous.append(step)
            state.apply(step)
        }
    }

    private func alreadyMarked(step: LogicalMove, state: LogicalState, marks: [Int]) -> Bool {
        step.eliminations.allSatisfy { e in
            (marks[e.cell] & state.masks[e.cell]) != 0 && (marks[e.cell] & bit(e.value)) == 0
        }
    }

    private func cageMove(
        state: LogicalState,
        groups: [CageRegion],
        focus: Int?,
        focusedOnly: Bool = false
    ) throws -> CageStep? {
        var placement: CageStep?
        var elimination: CageStep?
        for group in groups {
            let selected = focus != nil && group.cells.contains(focus!) && state.board[focus!] == 0
            if !selected && (focusedOnly || placement != nil) { continue }
            let result = try group.analyze(
                n: state.n,
                control: state.control,
                value: { state.board[$0] },
                candidates: { state.masks[$0] }
            )
            if result.combinations.isEmpty { continue }
            var forced = [Candidate]()
            for cell in group.cells {
                if let opts = result.examples[cell], opts.count == 1, let digit = opts.keys.first {
                    forced.append(Candidate(cell, digit))
                }
            }
            if let preferred = forced.first(where: { $0.cell == focus }) {
                return result.step(state: state, placement: preferred)
            }
            if focusedOnly { continue }
            if !forced.isEmpty {
                if placement == nil {
                    placement = result.step(state: state, placement: forced.first)
                }
                if focus == nil {
                    return placement
                }
            } else if elimination == nil || selected {
                guard let removal = result.step(state: state, placement: nil) else { continue }
                if elimination == nil || removal.eliminations.contains(where: { $0.cell == focus }) {
                    elimination = removal
                }
            }
        }
        return placement ?? elimination
    }
}
