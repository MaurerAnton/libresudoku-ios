// SPDX-License-Identifier: GPL-3.0-only
import Foundation

public final class ForcingChain: LogicalMove, Equatable, Sendable {
    public let boardSize: Int
    public let assumption: Candidate
    public let steps: [LogicalStep]
    public let blockage: Blockage
    public let placements: [Candidate] = []
    public let eliminations: [Candidate]

    public init(
        boardSize: Int,
        assumption: Candidate,
        steps: [LogicalStep],
        blockage: Blockage
    ) {
        self.boardSize = boardSize
        self.assumption = assumption
        self.steps = steps
        self.blockage = blockage
        self.eliminations = [assumption]
    }

    public static func == (lhs: ForcingChain, rhs: ForcingChain) -> Bool {
        lhs.boardSize == rhs.boardSize &&
            lhs.assumption == rhs.assumption &&
            lhs.steps == rhs.steps &&
            lhs.blockage == rhs.blockage
    }
}

public enum ForcingChains {
    private static let maxSingles = 24

    public static func find(state: LogicalState) throws -> ForcingChain? {
        let trial = LogicalState(topology: state.topology, control: state.control)
        var shortest = maxSingles + 1
        var best: Candidate?

        for count in 2...4 {
            for cell in 0..<state.masks.count {
                if population(state.masks[cell]) != count { continue }
                for value in values(state.masks[cell]) {
                    try state.control.check()
                    try assume(trial, source: state, cell: cell, value: value)
                    var depth = 0
                    while depth < shortest {
                        if try trial.contradiction() {
                            best = Candidate(cell, value)
                            shortest = depth
                            break
                        }
                        if depth + 1 == shortest {
                            break
                        }
                        guard try BasicTechniques.applySingle(trial, hidden: true) != nil else {
                            break
                        }
                        depth += 1
                    }
                }
            }
        }
        guard let found = best else { return nil }
        return try refute(state: state, assumption: found)
    }

    public static func refute(state: LogicalState, assumption: Candidate) throws -> ForcingChain? {
        let trial = LogicalState(topology: state.topology, control: state.control)
        var steps = [LogicalStep]()
        try assume(trial, source: state, cell: assumption.cell, value: assumption.value)
        while !(try trial.contradiction()) {
            if steps.count == maxSingles { return nil }
            guard let forced = try BasicTechniques.singles(trial, hidden: true) else {
                return nil
            }
            trial.apply(forced)
            steps.append(forced)
        }
        var proof = try buildProof(trial: trial, assumption: assumption, steps: steps)

        if steps.count >= 2 {
            for skip in stride(from: steps.count - 2, through: 0, by: -1) {
                try state.control.check()
                try assume(trial, source: state, cell: assumption.cell, value: assumption.value)
                var kept = [LogicalStep]()
                for (i, original) in proof.steps.enumerated() {
                    if i == skip { continue }
                    guard let forced = try BasicTechniques.singles(trial, hidden: true, focus: original.position) else {
                        break
                    }
                    if forced.placements != original.placements { break }
                    trial.apply(forced)
                    kept.append(forced)
                    if try trial.contradiction() {
                        proof = try buildProof(trial: trial, assumption: assumption, steps: kept)
                        break
                    }
                }
            }
        }
        return proof
    }

    private static func assume(_ trial: LogicalState, source: LogicalState, cell: Int, value: Int) throws {
        precondition(trial.initialize(source.board))
        trial.masks = source.masks
        trial.applySingle(cell, value)
    }

    private static func buildProof(
        trial: LogicalState,
        assumption: Candidate,
        steps: [LogicalStep]
    ) throws -> ForcingChain {
        let last = steps.last?.position ?? assumption.cell
        guard let blockage = trial.blockageAfter(cell: last) else {
            throw IllegalArgumentException("Forcing chain ended without blockage")
        }
        return ForcingChain(
            boardSize: trial.n,
            assumption: assumption,
            steps: steps,
            blockage: blockage
        )
    }
}
