// SPDX-License-Identifier: GPL-3.0-only
import Foundation

public struct GameReplayFrame: Equatable, Sendable {
    public let moveIndex: Int
    public let elapsedSeconds: Int64
    public let board: [[Cell]]
    public let notes: [Note]
    public let filledCount: Int
    public let mistakesInFrame: Int
    public let isSolved: Bool

    public init(
        moveIndex: Int,
        elapsedSeconds: Int64,
        board: [[Cell]],
        notes: [Note],
        filledCount: Int,
        mistakesInFrame: Int,
        isSolved: Bool
    ) {
        self.moveIndex = moveIndex
        self.elapsedSeconds = elapsedSeconds
        self.board = board
        self.notes = notes
        self.filledCount = filledCount
        self.mistakesInFrame = mistakesInFrame
        self.isSolved = isSolved
    }
}

public struct ReplayAnalysis: Equatable, Sendable {
    public let frames: [GameReplayFrame]
    public let totalValuePlacements: Int
    public let totalErases: Int
    public let totalNoteChanges: Int
    public let firstMistakeMoveIndex: Int?
    public let solveCompletionMoveIndex: Int?
    public let accurateEntryRatioPercent: Int?

    public init(
        frames: [GameReplayFrame],
        totalValuePlacements: Int,
        totalErases: Int,
        totalNoteChanges: Int,
        firstMistakeMoveIndex: Int?,
        solveCompletionMoveIndex: Int?,
        accurateEntryRatioPercent: Int?
    ) {
        self.frames = frames
        self.totalValuePlacements = totalValuePlacements
        self.totalErases = totalErases
        self.totalNoteChanges = totalNoteChanges
        self.firstMistakeMoveIndex = firstMistakeMoveIndex
        self.solveCompletionMoveIndex = solveCompletionMoveIndex
        self.accurateEntryRatioPercent = accurateEntryRatioPercent
    }
}

public final class GameReplayEngine {
    private let gameType: GameType
    private let solverUtility: SudokuUtils

    public init(gameType: GameType) {
        self.gameType = gameType
        self.solverUtility = SudokuUtils()
    }

    public func analyze(log: GameMoveLog, solution: [[Cell]]) -> ReplayAnalysis {
        var frames = [GameReplayFrame]()
        var placements = 0
        var erases = 0
        var noteChanges = 0
        var firstMistake: Int?
        var completionMove: Int?
        var correctEntries = 0
        var wrongEntries = 0

        for move in log.allMoves {
            let board = move.snapshot.board
            let notes = move.snapshot.notes
            var filled = 0
            var mistakes = 0
            for r in 0..<board.count {
                for c in 0..<board[r].count {
                    let cell = board[r][c]
                    if cell.value != 0 {
                        filled += 1
                        if !cell.locked && !solverUtility.isValidCellDynamic(board: board, cell: cell, type: gameType) {
                            mistakes += 1
                        }
                    }
                }
            }
            for delta in move.deltas {
                if delta.previousValue != delta.newValue {
                    if delta.newValue != 0 {
                        placements += 1
                        if delta.row < solution.count &&
                            delta.col < solution[delta.row].count &&
                            solution[delta.row][delta.col].value == delta.newValue {
                            correctEntries += 1
                        } else {
                            wrongEntries += 1
                            if firstMistake == nil { firstMistake = move.index }
                        }
                    } else {
                        erases += 1
                    }
                }
                noteChanges += delta.addedNotes.count + delta.removedNotes.count
            }

            let solved = Self.matchesSolution(board: board, solution: solution)
            if solved && completionMove == nil {
                completionMove = move.index
            }

            frames.append(
                GameReplayFrame(
                    moveIndex: move.index,
                    elapsedSeconds: move.timestampOffsetSeconds,
                    board: board,
                    notes: notes,
                    filledCount: filled,
                    mistakesInFrame: mistakes,
                    isSolved: solved
                )
            )
        }

        let totalEntries = correctEntries + wrongEntries
        let accuracy: Int? = totalEntries > 0
            ? Int((Double(correctEntries) * 100.0 / Double(totalEntries)).rounded())
            : nil

        return ReplayAnalysis(
            frames: frames,
            totalValuePlacements: placements,
            totalErases: erases,
            totalNoteChanges: noteChanges,
            firstMistakeMoveIndex: firstMistake,
            solveCompletionMoveIndex: completionMove,
            accurateEntryRatioPercent: accuracy
        )
    }

    public static func matchesSolution(board: [[Cell]], solution: [[Cell]]) -> Bool {
        guard !solution.isEmpty, board.count == solution.count else { return false }
        for r in 0..<board.count {
            guard board[r].count == solution[r].count else { return false }
            for c in 0..<board[r].count {
                if board[r][c].value != solution[r][c].value {
                    return false
                }
            }
        }
        return true
    }

    public static func reconstructFromInitialAndMoves(
        initial: GameState,
        log: GameMoveLog
    ) -> GameState {
        var board = initial.board
        var noteSet = Set(initial.notes)
        for move in log.allMoves {
            for delta in move.deltas {
                if delta.row < board.count && delta.col < board[delta.row].count {
                    board[delta.row][delta.col].value = delta.newValue
                }
            }
            for delta in move.deltas {
                for removed in delta.removedNotes {
                    noteSet.remove(Note(row: delta.row, col: delta.col, value: removed))
                }
                for added in delta.addedNotes {
                    noteSet.insert(Note(row: delta.row, col: delta.col, value: added))
                }
            }
        }
        return GameState(board: board, notes: Array(noteSet))
    }
}

public struct PreferenceValidationIssue: Equatable, Sendable {
    public let key: String
    public let message: String

    public init(key: String, message: String) {
        self.key = key
        self.message = message
    }
}

public enum PreferenceValidator {
    public static func validate(settings: SettingsStore, theme: ThemeSettingsStore) -> [PreferenceValidationIssue] {
        var issues = [PreferenceValidationIssue]()
        if settings.inputMethod != 0 && settings.inputMethod != 1 {
            issues.append(.init(key: "input_method", message: "Input method must be 0 (cell-first) or 1 (digit-first)"))
        }
        if settings.highlightMistakes < 0 || settings.highlightMistakes > 2 {
            issues.append(.init(key: "mistakes_highlight", message: "Mistake checking mode must be 0, 1, or 2"))
        }
        if settings.fontSize < 0 || settings.fontSize > 3 {
            issues.append(.init(key: "board_font_size", message: "Font size preference must be 0..3"))
        }
        if settings.autoBackupInterval < 0 {
            issues.append(.init(key: "auto_backup_interval", message: "Auto-backup interval cannot be negative"))
        }
        if settings.autoBackupsNumber < 1 || settings.autoBackupsNumber > 100 {
            issues.append(.init(key: "auto_backups_max_number", message: "Auto-backup retention must be 1..100"))
        }
        if theme.darkTheme < 0 || theme.darkTheme > 2 {
            issues.append(.init(key: "dark_theme", message: "Dark theme mode must be 0, 1, or 2"))
        }
        if theme.themePaletteStyle < 0 || theme.themePaletteStyle >= PaletteStyle.allCases.count {
            issues.append(.init(key: "palette_style", message: "Palette style index out of range"))
        }
        return issues
    }

    public static func normalize(settings: SettingsStore, theme: ThemeSettingsStore) -> Int {
        var fixed = 0
        if settings.inputMethod != 0 && settings.inputMethod != 1 {
            settings.inputMethod = EnumConstants.defaultInputMethod
            fixed += 1
        }
        if settings.highlightMistakes < 0 || settings.highlightMistakes > 2 {
            settings.highlightMistakes = EnumConstants.defaultHighlightMistakes
            fixed += 1
        }
        if settings.fontSize < 0 || settings.fontSize > 3 {
            settings.fontSize = EnumConstants.defaultFontSizeFactor
            fixed += 1
        }
        if settings.autoBackupInterval < 0 {
            settings.autoBackupInterval = EnumConstants.defaultAutoBackupInterval
            fixed += 1
        }
        if settings.autoBackupsNumber < 1 || settings.autoBackupsNumber > 100 {
            settings.autoBackupsNumber = EnumConstants.defaultAutoBackupsNumber
            fixed += 1
        }
        if theme.darkTheme < 0 || theme.darkTheme > 2 {
            theme.darkTheme = EnumConstants.defaultDarkTheme
            fixed += 1
        }
        if theme.themePaletteStyle < 0 || theme.themePaletteStyle >= PaletteStyle.allCases.count {
            theme.themePaletteStyle = EnumConstants.defaultPaletteStyle
            fixed += 1
        }
        return fixed
    }
}
