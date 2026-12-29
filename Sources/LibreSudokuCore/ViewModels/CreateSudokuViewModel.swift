// SPDX-License-Identifier: GPL-3.0-only
import Foundation
import Combine

public enum EditorSaveState: Equatable, Sendable {
    case idle
    case saving
    case saved
    case failed(error: PuzzleError, attempt: Int)
}

@MainActor
public final class CreateSudokuViewModel: ObservableObject {
    private let database: AppDatabase
    private let settingsStore: SettingsStore
    private let gameUid: Int64
    private let folderUid: Int64
    private let sudokuUtils = SudokuUtils()
    private let parser = SudokuParser()

    @Published public var gameType: GameType = .default9x9
    @Published public var gameDifficulty: GameDifficulty = .easy
    @Published public var gameBoard: [[Cell]] = (0..<9).map { r in (0..<9).map { c in Cell(r, c) } }
    @Published public var currCell: Cell = Cell(-1, -1, value: 0)
    @Published public var importStringValue: String = ""
    @Published public var importTextFieldError: Bool = false
    @Published public var saveState: EditorSaveState = .idle
    @Published public var digitFirstNumber: Int = -1

    private var undoRedoManager = UndoRedoManager(initialState: GameState(board: [], notes: []))
    private var overrideInputMethodDF = false

    public var isSaving: Bool { saveState == .saving }
    public var highlightIdentical: Bool { settingsStore.highlightIdentical }
    public var inputMethod: Int { settingsStore.inputMethod }
    public var funKeyboardOverNum: Bool { settingsStore.funKeyboardOverNumbers }

    public init(
        database: AppDatabase,
        settingsStore: SettingsStore,
        gameUid: Int64 = -1,
        folderUid: Int64 = -1
    ) {
        self.database = database
        self.settingsStore = settingsStore
        self.gameUid = gameUid
        self.folderUid = folderUid
        undoRedoManager = UndoRedoManager(initialState: GameState(board: gameBoard, notes: []))
        if gameUid != -1 {
            loadExistingBoard()
        }
    }

    private func loadExistingBoard() {
        guard let board = try? database.getBoard(uid: gameUid) else { return }
        if let parsed = try? parser.parseBoard(board: board.initialBoard, gameType: board.type) {
            replaceBoard(type: board.type, board: parsed)
            gameDifficulty = board.difficulty
        }
    }

    private func getBoardCopy() -> [[Cell]] {
        gameBoard.map { $0.map { $0 } }
    }

    public func processInput(cell: Cell) -> Bool {
        if isSaving { return false }
        if currCell.row == cell.row && currCell.col == cell.col && digitFirstNumber == 0 {
            currCell = Cell(-1, -1)
        } else {
            currCell = cell
        }
        if currCell.row >= 0 && currCell.col >= 0 {
            if (inputMethod == 1 || overrideInputMethodDF) && digitFirstNumber > 0 {
                processNumberInput(digitFirstNumber)
                undoRedoManager.addState(GameState(board: getBoardCopy(), notes: []))
            }
            return true
        }
        return false
    }

    public func processInputKeyboard(number: Int, longTap: Bool = false) {
        if isSaving { return }
        if !longTap {
            if inputMethod == 0 {
                overrideInputMethodDF = false
                digitFirstNumber = 0
                processNumberInput(number)
                undoRedoManager.addState(GameState(board: getBoardCopy(), notes: []))
            } else if inputMethod == 1 {
                digitFirstNumber = digitFirstNumber == number ? 0 : number
                currCell = Cell(-1, -1, value: digitFirstNumber)
            }
        } else if inputMethod == 0 {
            overrideInputMethodDF = true
            digitFirstNumber = digitFirstNumber == number ? 0 : number
            currCell = Cell(-1, -1, value: digitFirstNumber)
        }
    }

    private func processNumberInput(_ number: Int) {
        guard currCell.row >= 0, currCell.col >= 0,
              currCell.row < gameBoard.count, currCell.col < gameBoard[currCell.row].count else { return }
        let existing = gameBoard[currCell.row][currCell.col].value
        gameBoard = setValueCell(value: existing == number ? 0 : number)
    }

    private func setValueCell(value: Int, row: Int? = nil, col: Int? = nil) -> [[Cell]] {
        let r = row ?? currCell.row
        let c = col ?? currCell.col
        var new = getBoardCopy()
        new[r][c].value = value
        if currCell.row == r && currCell.col == c {
            var updated = currCell
            updated.value = new[r][c].value
            currCell = updated
        }
        if value == 0 {
            new[r][c].error = false
            if currCell.row == r && currCell.col == c {
                currCell.error = false
            }
            return new
        }
        new[r][c].error = !sudokuUtils.isValidCellDynamic(board: new, cell: new[r][c], type: gameType)
        for i in 0..<new.count {
            for j in 0..<new[i].count where new[i][j].value != 0 && new[i][j].error {
                new[i][j].error = !sudokuUtils.isValidCellDynamic(board: new, cell: new[i][j], type: gameType)
            }
        }
        return new
    }

    public func toolbarClick(_ item: ToolBarItem) {
        if isSaving { return }
        switch item {
        case .undo:
            if undoRedoManager.canUndo {
                gameBoard = undoRedoManager.undo().board
                checkMistakes()
            }
        case .redo:
            if undoRedoManager.canRedo, let state = undoRedoManager.redo() {
                gameBoard = state.board
                checkMistakes()
            }
        case .remove:
            if currCell.row >= 0 && currCell.col >= 0 && !currCell.locked {
                let prev = gameBoard[currCell.row][currCell.col].value
                gameBoard = setValueCell(value: 0)
                if prev != 0 {
                    undoRedoManager.addState(GameState(board: getBoardCopy(), notes: []))
                }
                checkMistakes()
            }
        default:
            break
        }
    }

    public func changeGameType(_ newType: GameType) {
        if isSaving { return }
        if gameType != newType {
            let board = (0..<newType.size).map { r in (0..<newType.size).map { c in Cell(r, c) } }
            replaceBoard(type: newType, board: board)
        }
    }

    public func setFromString(_ puzzle: String) -> Bool {
        if isSaving { return false }
        let type: GameType
        switch puzzle.count {
        case 36: type = .default6x6
        case 81: type = .default9x9
        case 144: type = .default12x12
        default: return false
        }
        guard let board = try? parser.parseBoard(board: puzzle, gameType: type) else {
            return false
        }
        replaceBoard(type: type, board: board)
        return true
    }

    private func replaceBoard(type: GameType, board: [[Cell]]) {
        gameType = type
        gameBoard = board
        currCell = Cell(-1, -1)
        digitFirstNumber = -1
        overrideInputMethodDF = false
        undoRedoManager = UndoRedoManager(initialState: GameState(board: board, notes: []))
    }

    public func dismissSaveError() {
        if case .failed = saveState {
            saveState = .idle
        }
    }

    public func saveGame() {
        let attempt: Int
        switch saveState {
        case .idle:
            attempt = 0
        case .failed(let error, let prevAttempt):
            if error == .checkLimit {
                attempt = prevAttempt + 1
            } else if error == .saveFailed {
                attempt = prevAttempt
            } else {
                return
            }
        case .saving, .saved:
            return
        }
        saveState = .saving
        let givens = gameBoard.flatMap { $0.map(\.value) }
        let type = gameType
        let difficulty = gameDifficulty
        let result = SudokuSolver.solve(board: givens, type: type, attempt: attempt)
        let solution: [Int]
        switch result {
        case .success(let sol, let count) where count == 1:
            solution = sol
        case .success:
            saveState = .failed(error: .multipleSolutions, attempt: attempt)
            return
        case .impossible:
            saveState = .failed(error: .noSolution, attempt: attempt)
            return
        case .budgetExceeded:
            saveState = .failed(error: .checkLimit, attempt: attempt)
            return
        }
        let initialStr = parser.boardToString(board: givens)
        let solvedStr = parser.boardToString(board: solution)
        do {
            if gameUid != -1, var oldBoard = try database.getBoard(uid: gameUid) {
                oldBoard.initialBoard = initialStr
                oldBoard.solvedBoard = solvedStr
                oldBoard.difficulty = difficulty
                oldBoard.type = type
                if oldBoard.ratingMetadata != nil &&
                    (oldBoard.initialBoard != initialStr || oldBoard.type != type) {
                    oldBoard.ratingMetadata = nil
                }
                try database.updateBoard(oldBoard)
            } else {
                let board = SudokuBoard(
                    uid: 0,
                    initialBoard: initialStr,
                    solvedBoard: solvedStr,
                    difficulty: difficulty,
                    type: type,
                    folderId: folderUid != -1 ? folderUid : nil
                )
                _ = try database.insertBoard(board)
            }
            saveState = .saved
        } catch {
            saveState = .failed(error: .saveFailed, attempt: attempt)
        }
    }

    public func changeGameDifficulty(_ difficulty: GameDifficulty) {
        if isSaving { return }
        gameDifficulty = difficulty
    }

    private func checkMistakes() {
        var new = getBoardCopy()
        for i in 0..<new.count {
            for j in 0..<new[i].count where new[i][j].value != 0 {
                new[i][j].error = !sudokuUtils.isValidCellDynamic(board: new, cell: new[i][j], type: gameType)
            }
        }
        gameBoard = new
    }

    public func saveToDatabaseWithSolution(
        initial: String,
        solved: String,
        type: GameType,
        difficulty: GameDifficulty
    ) throws {
        if gameUid != -1, var old = try database.getBoard(uid: gameUid) {
            let same = old.initialBoard == initial && old.type == type
            old.initialBoard = initial
            old.solvedBoard = solved
            old.difficulty = difficulty
            old.type = type
            if !same { old.ratingMetadata = nil }
            try database.updateBoard(old)
        } else {
            _ = try database.insertBoard(
                SudokuBoard(
                    uid: 0,
                    initialBoard: initial,
                    solvedBoard: solved,
                    difficulty: difficulty,
                    type: type,
                    folderId: folderUid != -1 ? folderUid : nil
                )
            )
        }
    }
}
