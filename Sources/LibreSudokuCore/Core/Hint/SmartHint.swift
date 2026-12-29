// SPDX-License-Identifier: GPL-3.0-only
import Foundation

public protocol SmartHint: Equatable, Sendable {}

public struct SmartHintRefutation: Equatable, Sendable {
    public let chain: ForcingChain
    public let candidates: [[Int]]

    public init(chain: ForcingChain, candidates: [[Int]]) {
        self.chain = chain
        self.candidates = candidates
    }
}

public struct SmartHintCorrection: SmartHint {
    public let wrong: Candidate
    public let conflicts: [Int]
    public let blockage: Blockage?
    public let refutation: SmartHintRefutation?
    public let cage: CageConflict?

    public init(
        wrong: Candidate,
        conflicts: [Int],
        blockage: Blockage? = nil,
        refutation: SmartHintRefutation? = nil,
        cage: CageConflict? = nil
    ) {
        self.wrong = wrong
        self.conflicts = conflicts
        self.blockage = blockage
        self.refutation = refutation
        self.cage = cage
    }
}

public struct SmartHintDeduction: SmartHint {
    public let step: LogicalMove
    public let candidates: [[Int]]
    public let priorSteps: [LogicalMove]

    public init(step: LogicalMove, candidates: [[Int]], priorSteps: [LogicalMove]) {
        self.step = step
        self.candidates = candidates
        self.priorSteps = priorSteps
    }

    public static func == (lhs: SmartHintDeduction, rhs: SmartHintDeduction) -> Bool {
        lhs.stepSignature == rhs.stepSignature &&
            lhs.candidates == rhs.candidates &&
            lhs.priorSignatures == rhs.priorSignatures
    }

    private var stepSignature: String {
        if let s = step as? LogicalStep { return s.signature() }
        if let c = step as? CageStep {
            return "cage|\(c.cells)|\(c.total)|\(c.remaining)|\(c.placements)|\(c.eliminations)"
        }
        if let f = step as? ForcingChain {
            return "forcing|\(f.assumption)|\(f.blockage)"
        }
        return ""
    }

    private var priorSignatures: [String] {
        priorSteps.map { step in
            if let s = step as? LogicalStep { return s.signature() }
            return ""
        }
    }

    public var placement: Candidate? {
        step.placements.count == 1 ? step.placements.first : nil
    }

    public var priorEliminations: [Candidate] {
        priorSteps.flatMap(\.eliminations)
    }

    public var removals: [Candidate] {
        placement == nil ? step.eliminations : []
    }

    public func earlier(index: Int) -> SmartHintDeduction {
        let earlierStep = priorSteps[index]
        var restored = candidates
        for i in index..<priorSteps.count {
            for elim in priorSteps[i].eliminations {
                restored[elim.cell] = (restored[elim.cell] + [elim.value]).sorted()
            }
        }
        return SmartHintDeduction(
            step: earlierStep,
            candidates: restored,
            priorSteps: Array(priorSteps.prefix(index))
        )
    }

    public func updateNotes(_ notes: [Note]) -> [Note] {
        let boardSize = step.boardSize
        var removed = [Int: Set<Int>]()
        for r in removals {
            let cell = r.cell
            removed[cell, default: []].insert(r.value)
        }
        var result = notes.filter { note in
            let cell = note.row * boardSize + note.col
            return !(removed[cell]?.contains(note.value) ?? false)
        }
        for (cell, digits) in removed {
            let remaining = candidates[cell].filter { !digits.contains($0) }
            let hasAny = result.contains { $0.row * boardSize + $0.col == cell && remaining.contains($0.value) }
            if !hasAny {
                for digit in remaining {
                    result.append(Note(row: cell / boardSize, col: cell % boardSize, value: digit))
                }
            }
        }
        return result
    }
}

public enum SmartHintUnavailable: String, SmartHint, Hashable, Sendable {
    case complete = "COMPLETE"
    case invalid = "INVALID"
    case checkEntries = "CHECK_ENTRIES"
    case filtered = "FILTERED"
    case stalled = "STALLED"
    case limit = "LIMIT"

    public var message: String {
        switch self {
        case .complete: return "All cells are filled correctly"
        case .invalid: return "The puzzle and the saved solution do not match. Check the original clues before continuing."
        case .checkEntries: return "Review your entries before continuing. You can turn on mistake detection in the hint settings."
        case .filtered: return "No logical move found with the selected techniques. Try enabling more techniques."
        case .stalled: return "No logical move found with the available techniques"
        case .limit: return "This position needs a longer search. Try again after your next move."
        }
    }
}
