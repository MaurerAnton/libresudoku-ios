// SPDX-License-Identifier: GPL-3.0-only
import Foundation

public enum SolveResult: Equatable, Sendable {
    case success(solution: [Int], solutionCount: Int)
    case impossible
    case budgetExceeded
}

public enum SudokuSolver {
    public static func solve(
        board: [Int],
        type: GameType,
        attempt: Int = 0
    ) -> SolveResult {
        solveBlocking(board: board, type: type, attempt: attempt, checkpoint: {})
    }

    public static func solveBlocking(
        board: [Int],
        type: GameType,
        attempt: Int = 0,
        maxSearchNodes: Int64 = DlxEngine.defaultNodeLimit,
        checkpoint: @escaping () -> Void = {}
    ) -> SolveResult {
        guard attempt >= 0 && maxSearchNodes > 0 else {
            return .impossible
        }
        guard let base = try? ClassicGameTypes.baseType(type) else {
            return .impossible
        }
        let engine: DlxEngine
        if attempt == 0 {
            engine = DlxEngine.forSolving(
                boardSize: base.size,
                gridSizeRow: base.sectionHeight,
                gridSizeCol: base.sectionWidth,
                buildCheckpoint: checkpoint
            )
        } else {
            engine = DlxEngine(
                boardSize: base.size,
                gridSizeRow: base.sectionHeight,
                gridSizeCol: base.sectionWidth,
                random: SeededRandom(seed: UInt64(attempt)),
                buildCheckpoint: checkpoint
            )
        }
        let count: Int
        do {
            count = try engine.solve(
                initialBoard: board,
                maxSolutions: 2,
                checkpoint: checkpoint,
                maxSearchNodes: maxSearchNodes
            )
        } catch is IllegalArgumentException {
            return .impossible
        } catch is DlxSearchBudgetExceeded {
            return .budgetExceeded
        } catch {
            return .impossible
        }
        if count == 0 {
            return .impossible
        }
        return .success(solution: engine.solvedBoard, solutionCount: count)
    }

    public static func uniqueSolutionOrElse(
        _ result: SolveResult,
        onError: (PuzzleError) -> Never
    ) -> [Int] {
        switch result {
        case .success(let solution, let count):
            if count == 1 { return solution }
            switch onError(.multipleSolutions) {}
        case .impossible:
            switch onError(.noSolution) {}
        case .budgetExceeded:
            switch onError(.checkLimit) {}
        }
    }
}
