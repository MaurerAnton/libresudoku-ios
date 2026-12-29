// SPDX-License-Identifier: GPL-3.0-only
import Foundation

public struct BoardDelta: Equatable, Sendable {
    public let row: Int
    public let col: Int
    public let previousValue: Int
    public let newValue: Int
    public let addedNotes: [Int]
    public let removedNotes: [Int]

    public init(
        row: Int,
        col: Int,
        previousValue: Int,
        newValue: Int,
        addedNotes: [Int],
        removedNotes: [Int]
    ) {
        self.row = row
        self.col = col
        self.previousValue = previousValue
        self.newValue = newValue
        self.addedNotes = addedNotes
        self.removedNotes = removedNotes
    }

    public var isEmpty: Bool {
        previousValue == newValue && addedNotes.isEmpty && removedNotes.isEmpty
    }
}

public struct RecordedMove: Equatable, Sendable {
    public let index: Int
    public let timestampOffsetSeconds: Int64
    public let deltas: [BoardDelta]
    public let snapshot: GameState

    public init(
        index: Int,
        timestampOffsetSeconds: Int64,
        deltas: [BoardDelta],
        snapshot: GameState
    ) {
        self.index = index
        self.timestampOffsetSeconds = timestampOffsetSeconds
        self.deltas = deltas
        self.snapshot = snapshot
    }
}

public final class GameMoveLog {
    private var moves: [RecordedMove] = []
    private var snapshots: [GameState] = []

    public init(initialState: GameState) {
        self.snapshots = [initialState]
    }

    public var moveCount: Int { moves.count }
    public var allMoves: [RecordedMove] { moves }
    public var currentState: GameState { snapshots.last ?? GameState(board: [], notes: []) }

    public func record(nextState: GameState, elapsedSeconds: Int64) -> RecordedMove? {
        guard let previous = snapshots.last else {
            snapshots.append(nextState)
            return nil
        }
        let deltas = GameMoveLog.diff(from: previous, to: nextState)
        if deltas.isEmpty { return nil }
        snapshots.append(nextState)
        let move = RecordedMove(
            index: moves.count,
            timestampOffsetSeconds: elapsedSeconds,
            deltas: deltas,
            snapshot: nextState
        )
        moves.append(move)
        return move
    }

    public func state(at moveIndex: Int) -> GameState? {
        guard moveIndex >= 0, moveIndex < snapshots.count else { return nil }
        return snapshots[moveIndex]
    }

    public func totalValuePlacements() -> Int {
        var count = 0
        for move in moves {
            for delta in move.deltas where delta.previousValue != delta.newValue && delta.newValue != 0 {
                count += 1
            }
        }
        return count
    }

    public func totalValueErases() -> Int {
        var count = 0
        for move in moves {
            for delta in move.deltas where delta.previousValue != 0 && delta.newValue == 0 {
                count += 1
            }
        }
        return count
    }

    public func totalNoteChanges() -> Int {
        var count = 0
        for move in moves {
            for delta in move.deltas {
                count += delta.addedNotes.count + delta.removedNotes.count
            }
        }
        return count
    }

    public func reset(to state: GameState) {
        moves.removeAll()
        snapshots = [state]
    }

    public static func diff(from previous: GameState, to next: GameState) -> [BoardDelta] {
        var deltas = [BoardDelta]()
        let rows = min(previous.board.count, next.board.count)
        for r in 0..<rows {
            let cols = min(previous.board[r].count, next.board[r].count)
            for c in 0..<cols {
                let oldVal = previous.board[r][c].value
                let newVal = next.board[r][c].value
                let oldNotes = Set(previous.notes.filter { $0.row == r && $0.col == c }.map(\.value))
                let newNotes = Set(next.notes.filter { $0.row == r && $0.col == c }.map(\.value))
                let added = Array(newNotes.subtracting(oldNotes)).sorted()
                let removed = Array(oldNotes.subtracting(newNotes)).sorted()
                if oldVal != newVal || !added.isEmpty || !removed.isEmpty {
                    deltas.append(
                        BoardDelta(
                            row: r,
                            col: c,
                            previousValue: oldVal,
                            newValue: newVal,
                            addedNotes: added,
                            removedNotes: removed
                        )
                    )
                }
            }
        }
        return deltas
    }

    public func accuracySummary(solution: [[Cell]]) -> (correctEntries: Int, wrongEntries: Int, accuracyPercent: Int?) {
        var correct = 0
        var wrong = 0
        for move in moves {
            for delta in move.deltas where delta.newValue != 0 && delta.newValue != delta.previousValue {
                if delta.row < solution.count &&
                    delta.col < solution[delta.row].count &&
                    solution[delta.row][delta.col].value == delta.newValue {
                    correct += 1
                } else {
                    wrong += 1
                }
            }
        }
        let total = correct + wrong
        let pct = total > 0 ? Int((Double(correct) * 100.0 / Double(total)).rounded()) : nil
        return (correct, wrong, pct)
    }
}
