// SPDX-License-Identifier: GPL-3.0-only
import Foundation
import Combine

public enum ToolBarItem: String, CaseIterable, Identifiable, Sendable {
    case undo, hint, note, remove, redo
    public var id: String { rawValue }
}

public enum GameUiEvent: Equatable, Sendable {
    case screenResumed
    case screenPaused
    case togglePause
    case firstGameFinished
    case cellTapped(row: Int, col: Int, longTap: Bool = false)
    case numberTapped(number: Int, longTap: Bool = false)
    case toolbarClicked(ToolBarItem)
    case toggleEraseMode
    case requestAdvancedHint
    case cancelAdvancedHint
    case applyAdvancedHint
    case revealSelectedCell
    case toggleSolution
    case showRestartDialog
    case dismissRestartDialog
    case confirmRestart
    case showGiveUpDialog
    case dismissGiveUpDialog
    case confirmGiveUp
    case setMenuVisible(Bool)
    case setNotesMenuVisible(Bool)
    case setUndoRedoMenuVisible(Bool)
    case toggleRenderNotes
    case computeNotes
    case clearNotes
    case navigateBack
    case openSettings
    case openHintSettings
    case exportBoard
    case setShareSheetVisible(Bool)
    case retryLoading
}

public enum GameUiSideEffect: Equatable, Sendable {
    case navigateBack
    case openSettings
    case openHintSettings
    case copyBoard(String)
    case hapticFeedback
    case gameRestarted
    case saveFailed
}

public struct GameSettings: Equatable, Sendable {
    public var firstGame: Bool = false
    public var keepScreenOn: Bool = EnumConstants.defaultKeepScreenOn
    public var remainingUse: Bool = EnumConstants.defaultRemainingUses
    public var timerEnabled: Bool = EnumConstants.defaultShowTimer
    public var identicalHighlight: Bool = EnumConstants.defaultHighlightIdentical
    public var mistakesMethod: Int = EnumConstants.defaultHighlightMistakes
    public var funKeyboardOverNum: Bool = EnumConstants.defaultFunKeyboardOverNum
    public var mistakesLimit: Bool = EnumConstants.defaultMistakesLimit
    public var autoEraseNotes: Bool = EnumConstants.defaultAutoEraseNotes
    public var resetTimerOnRestart: Bool = EnumConstants.defaultGameResetTimer
    public var disableHints: Bool = EnumConstants.defaultHintsDisabled
    public var inputMethod: Int = EnumConstants.defaultInputMethod
    public var advancedHintEnabled: Bool = EnumConstants.defaultAdvancedHint
    public var positionLines: Bool = EnumConstants.defaultPositionLines
    public var fontSize: Int = EnumConstants.defaultFontSizeFactor

    public init() {}
}

public struct HintSession: Equatable, Sendable {
    public let result: SmartHint?
    public let cage: CageCombinations?

    public init(result: SmartHint? = nil, cage: CageCombinations? = nil) {
        self.result = result
        self.cage = cage
    }

    public static func == (lhs: HintSession, rhs: HintSession) -> Bool {
        guard lhs.cage == rhs.cage else { return false }
        return hintsEqual(lhs.result, rhs.result)
    }

    private static func hintsEqual(_ a: SmartHint?, _ b: SmartHint?) -> Bool {
        switch (a, b) {
        case (nil, nil): return true
        case (let x as SmartHintCorrection, let y as SmartHintCorrection): return x == y
        case (let x as SmartHintDeduction, let y as SmartHintDeduction): return x == y
        case (let x as SmartHintUnavailable, let y as SmartHintUnavailable): return x == y
        default: return false
        }
    }
}

public struct GameUiState: Sendable {
    public var isLoading: Bool = true
    public var loadError: PuzzleError?
    public var settings: GameSettings = GameSettings()
    public var gameType: GameType = .unspecified
    public var gameDifficulty: GameDifficulty = .unspecified
    public var gameBoard: [[Cell]] = (0..<9).map { r in (0..<9).map { c in Cell(r, c) } }
    public var solvedBoard: [[Cell]] = []
    public var cages: [Cage] = []
    public var notes: [Note] = []
    public var currCell: Cell = Cell(-1, -1)
    public var remainingUsesList: [Int] = []
    public var gamePlaying: Bool = false
    public var status: GameStatus = .inProgress
    public var timeText: String = "00:00"
    public var mistakesCount: Int = 0
    public var hintsUsed: Int = 0
    public var mistakesMade: Int = 0
    public var notesTaken: Int = 0
    public var digitFirstNumber: Int = 0
    public var notesToggled: Bool = false
    public var eraseButtonToggled: Bool = false
    public var showSolution: Bool = false
    public var renderNotes: Bool = true
    public var restartDialog: Bool = false
    public var giveUpDialog: Bool = false
    public var showMenu: Bool = false
    public var boardToShare: SudokuBoard?
    public var showNotesMenu: Bool = false
    public var showUndoRedoMenu: Bool = false
    public var hint: HintSession?
    public var recordTimes: RecordTimes?

    public init() {}

    public var size: Int { gameBoard.count }

    public var revealTarget: Cell? {
        guard gamePlaying, !settings.disableHints else { return nil }
        guard let hintResult = hint?.result else { return nil }
        if let unav = hintResult as? SmartHintUnavailable, unav == .invalid { return nil }
        guard currCell.row >= 0, currCell.row < gameBoard.count,
              currCell.col >= 0, currCell.col < gameBoard[currCell.row].count else {
            return nil
        }
        let cell = gameBoard[currCell.row][currCell.col]
        return (!cell.locked && cell.value == 0) ? cell : nil
    }
}

@MainActor
public final class GameViewModel: ObservableObject {
    @Published public var uiState = GameUiState()
    @Published public private(set) var sideEffects: [GameUiSideEffect] = []

    private let database: AppDatabase
    private let settingsStore: SettingsStore
    private let saveGame: SaveGameUseCase
    private let gameUid: Int64
    private let sudokuUtils = SudokuUtils()
    private let hintEngine = SmartHintEngine()
    private let parser = SudokuParser()

    private var boardEntity: SudokuBoard?
    private var initialBoard: [[Cell]] = []
    private var undoRedoManager = UndoRedoManager(initialState: GameState(board: [], notes: []))
    private var accumulatedDuration: Int64 = 0
    private var timerStartedAt: Date?
    private var timerTask: Task<Void, Never>?
    private var hintTask: Task<Void, Never>?
    private var solveAttempt = 0
    private var screenResumed = false
    private var playRequested = true
    private var overrideInputMethodDF = false
    private let clock: () -> Date

    public init(
        gameUid: Int64,
        database: AppDatabase,
        settingsStore: SettingsStore,
        clock: @escaping () -> Date = Date.init
    ) {
        self.gameUid = gameUid
        self.database = database
        self.settingsStore = settingsStore
        self.saveGame = SaveGameUseCase(database: database)
        self.clock = clock
        refreshSettings()
        loadGame()
    }

    deinit {
        timerTask?.cancel()
        hintTask?.cancel()
    }

    public func refreshSettings() {
        var s = uiState.settings
        s.firstGame = settingsStore.firstGame
        s.keepScreenOn = settingsStore.keepScreenOn
        s.remainingUse = settingsStore.remainingUse
        s.timerEnabled = settingsStore.timerEnabled
        s.identicalHighlight = settingsStore.highlightIdentical
        s.mistakesMethod = settingsStore.highlightMistakes
        s.funKeyboardOverNum = settingsStore.funKeyboardOverNumbers
        s.mistakesLimit = settingsStore.mistakesLimit
        s.autoEraseNotes = settingsStore.autoEraseNotes
        s.resetTimerOnRestart = settingsStore.resetTimerEnabled
        s.disableHints = settingsStore.hintsDisabled
        s.inputMethod = settingsStore.inputMethod
        s.advancedHintEnabled = settingsStore.advancedHintEnabled
        s.positionLines = settingsStore.positionLines
        s.fontSize = settingsStore.fontSize
        let previous = uiState.settings
        if !s.timerEnabled { playRequested = true }
        uiState.settings = s
        if uiState.hint != nil && (!s.advancedHintEnabled || s.disableHints) {
            cancelAdvancedHint()
        }
        if !uiState.isLoading && uiState.loadError == nil {
            if previous.mistakesMethod != s.mistakesMethod { checkMistakesAll() }
            if previous.inputMethod != s.inputMethod {
                overrideInputMethodDF = false
                uiState.digitFirstNumber = 0
                uiState.currCell = Cell(-1, -1)
            }
            if s.firstGame { pauseTimer() } else { startTimer() }
        }
    }

    public func drainEffects() -> [GameUiSideEffect] {
        let out = sideEffects
        sideEffects.removeAll()
        return out
    }

    public func sendEvent(_ event: GameUiEvent) {
        guard canHandle(event) else { return }
        let previous = uiState
        switch event {
        case .screenResumed: onScreenResumed()
        case .screenPaused: onScreenPaused()
        case .navigateBack: leaveScreen(.navigateBack)
        case .openSettings: leaveScreen(.openSettings)
        case .openHintSettings: leaveScreen(.openHintSettings)
        case .retryLoading: retryLoading()
        case .togglePause: togglePause()
        case .firstGameFinished: finishFirstGameOnboarding()
        case .cellTapped(let row, let col, let longTap):
            onCellTapped(row: row, col: col, longTap: longTap)
        case .numberTapped(let number, let longTap):
            processInputKeyboard(number: number, longTap: longTap)
        case .toolbarClicked(let item):
            toolbarClick(item)
        case .toggleEraseMode:
            toggleEraseMode()
        case .requestAdvancedHint:
            getAdvancedHint()
        case .cancelAdvancedHint:
            cancelAdvancedHint()
        case .applyAdvancedHint:
            applyAdvancedHint()
        case .revealSelectedCell:
            if uiState.revealTarget != nil {
                cancelAdvancedHint()
                useHint()
            }
        case .toggleSolution: toggleSolution()
        case .showRestartDialog: showRestartDialog()
        case .dismissRestartDialog: dismissRestartDialog()
        case .confirmRestart: confirmRestart()
        case .showGiveUpDialog: showGiveUpDialog()
        case .dismissGiveUpDialog: dismissGiveUpDialog()
        case .confirmGiveUp: confirmGiveUp()
        case .setMenuVisible(let visible): uiState.showMenu = visible
        case .setNotesMenuVisible(let visible): setNotesMenuVisible(visible)
        case .setUndoRedoMenuVisible(let visible): uiState.showUndoRedoMenu = visible && uiState.gamePlaying
        case .toggleRenderNotes: uiState.renderNotes.toggle()
        case .computeNotes: computeNotes()
        case .clearNotes: clearNotes()
        case .exportBoard: exportBoard()
        case .setShareSheetVisible(let visible): setShareSheetVisible(visible)
        }
        onGameStateChanged(previous: previous)
    }

    private func canHandle(_ event: GameUiEvent) -> Bool {
        switch event {
        case .screenResumed, .screenPaused, .navigateBack, .openSettings, .openHintSettings, .retryLoading:
            return true
        case .cellTapped, .numberTapped, .toolbarClicked, .toggleEraseMode, .computeNotes, .clearNotes, .requestAdvancedHint:
            return !uiState.isLoading && uiState.loadError == nil && uiState.hint == nil
        default:
            return !uiState.isLoading && uiState.loadError == nil
        }
    }

    private func onScreenResumed() {
        screenResumed = true
        startTimer()
    }

    private func onScreenPaused() {
        screenResumed = false
        pauseTimer()
        cancelAdvancedHint()
        uiState.currCell = Cell(-1, -1)
        queueSave()
    }

    private func retryLoading() {
        guard let error = uiState.loadError, error.canRetry else { return }
        if error == .checkLimit { solveAttempt += 1 }
        loadGame()
    }

    private func togglePause() {
        guard uiState.settings.timerEnabled else { return }
        cancelAdvancedHint()
        playRequested.toggle()
        if playRequested { startTimer() } else { pauseTimer() }
        uiState.currCell = Cell(-1, -1)
    }

    private func finishFirstGameOnboarding() {
        settingsStore.firstGame = false
        uiState.settings.firstGame = false
    }

    private func toggleEraseMode() {
        guard uiState.gamePlaying else { return }
        toggleEraseButton()
        sideEffects.append(.hapticFeedback)
    }

    private func toggleSolution() {
        guard uiState.status.isFinished else { return }
        uiState.showSolution.toggle()
    }

    private func showRestartDialog() {
        guard !uiState.status.isFinished else { return }
        pauseTimer()
        cancelAdvancedHint()
        uiState.restartDialog = true
    }

    private func dismissRestartDialog() {
        uiState.restartDialog = false
        startTimer()
    }

    private func confirmRestart() {
        if uiState.restartDialog { resetGame() }
    }

    private func showGiveUpDialog() {
        guard !uiState.status.isFinished else { return }
        pauseTimer()
        cancelAdvancedHint()
        uiState.giveUpDialog = true
        uiState.showMenu = false
    }

    private func dismissGiveUpDialog() {
        uiState.giveUpDialog = false
        startTimer()
    }

    private func confirmGiveUp() {
        if uiState.giveUpDialog { finishGame(.givenUp) }
    }

    private func setNotesMenuVisible(_ visible: Bool) {
        if visible && !uiState.gamePlaying { return }
        uiState.showNotesMenu = visible
        if visible { sideEffects.append(.hapticFeedback) }
    }

    private func toggleEraseButton() {
        uiState.notesToggled = false
        uiState.currCell = Cell(-1, -1)
        uiState.digitFirstNumber = -1
        uiState.eraseButtonToggled.toggle()
    }

    private func computeNotes() {
        guard uiState.gamePlaying else { return }
        uiState.notes = sudokuUtils.computeNotes(board: uiState.gameBoard, type: uiState.gameType)
        rememberMove()
    }

    private func clearNotes() {
        guard uiState.gamePlaying else { return }
        uiState.notes = []
        rememberMove()
    }

    private func exportBoard() {
        let board = parser.boardToString(boardList: uiState.gameBoard, emptySeparator: ".").uppercased()
        sideEffects.append(.copyBoard(board))
    }

    private func setShareSheetVisible(_ visible: Bool) {
        if visible {
            guard let board = boardEntity else { return }
            pauseTimer()
            cancelAdvancedHint()
            uiState.boardToShare = board
            uiState.showMenu = false
        } else {
            uiState.boardToShare = nil
            startTimer()
        }
    }

    private func onGameStateChanged(previous: GameUiState) {
        let boardChanged = !boardsEqual(previous.gameBoard, uiState.gameBoard)
        let notesChanged = previous.notes != uiState.notes
        guard boardChanged || notesChanged else { return }
        cancelAdvancedHint()
        if uiState.status.isFinished { return }
        if uiState.settings.mistakesLimit && uiState.mistakesCount >= EnumConstants.mistakesLimit {
            finishGame(.mistakesLimitReached)
        } else if isCompleted() {
            finishGame(.won)
        } else {
            queueSave()
        }
    }

    private func boardsEqual(_ a: [[Cell]], _ b: [[Cell]]) -> Bool {
        if a.count != b.count { return false }
        for r in 0..<a.count {
            if a[r] != b[r] { return false }
        }
        return true
    }

    public func loadGame() {
        uiState.isLoading = true
        uiState.loadError = nil
        do {
            guard var entity = try database.getBoard(uid: gameUid) else {
                uiState.isLoading = false
                uiState.loadError = .loadFailed
                return
            }
            let saved = try database.getSavedGame(uid: entity.uid)
            let initial = try parser.parseBoard(board: entity.initialBoard, gameType: entity.type)
                .map { row in row.map { cell in
                    var copy = cell
                    copy.locked = cell.value != 0
                    return copy
                } }
            let needsSolution = entity.solvedBoard.isEmpty ||
                entity.solvedBoard.contains(where: { SudokuParser.emptySeparators.contains($0) })
            if needsSolution {
                let givens = initial.flatMap { $0.map(\.value) }
                let solveResult = SudokuSolver.solve(board: givens, type: entity.type, attempt: solveAttempt)
                switch solveResult {
                case .success(let solution, let count) where count == 1:
                    entity.solvedBoard = parser.boardToString(board: solution)
                    try database.updateBoard(entity)
                case .success:
                    uiState.isLoading = false
                    uiState.loadError = .multipleSolutions
                    return
                case .impossible:
                    uiState.isLoading = false
                    uiState.loadError = .noSolution
                    return
                case .budgetExceeded:
                    uiState.isLoading = false
                    uiState.loadError = .checkLimit
                    return
                }
            }
            let solved = try parser.parseBoard(board: entity.solvedBoard, gameType: entity.type)
            var restoredBoard = try saved.map { try parser.parseBoard(board: $0.currentBoard, gameType: entity.type) } ?? initial
            for r in 0..<restoredBoard.count {
                for c in 0..<restoredBoard[r].count {
                    restoredBoard[r][c].locked = initial[r][c].locked
                }
            }
            boardEntity = entity
            initialBoard = initial
            accumulatedDuration = saved?.timer ?? 0
            uiState.isLoading = false
            uiState.gameType = entity.type
            uiState.gameDifficulty = entity.difficulty
            uiState.gameBoard = restoredBoard
            uiState.solvedBoard = solved
            uiState.cages = entity.killerCages.map { parser.parseKillerSudokuCages($0) } ?? []
            uiState.notes = saved.map { parser.parseNotes($0.notes) } ?? []
            uiState.timeText = accumulatedDuration.formattedDurationString()
            uiState.mistakesCount = saved?.mistakes ?? 0
            uiState.status = saved?.status ?? .inProgress
            uiState.remainingUsesList = countRemainingUses(board: restoredBoard)
            checkMistakesAll()
            undoRedoManager = UndoRedoManager(initialState: GameState(board: uiState.gameBoard, notes: uiState.notes))
            if uiState.status == .won { observeRecordTimes() }
            if !uiState.status.isFinished { queueSave() }
            startTimer()
        } catch {
            uiState.isLoading = false
            uiState.loadError = .loadFailed
        }
    }

    private func onCellTapped(row: Int, col: Int, longTap: Bool) {
        guard !uiState.status.isFinished,
              row >= 0, row < uiState.gameBoard.count,
              col >= 0, col < uiState.gameBoard.count else { return }
        if !uiState.gamePlaying {
            if !longTap {
                playRequested = true
                startTimer()
                if uiState.gamePlaying { sideEffects.append(.hapticFeedback) }
            }
            return
        }
        let cell = uiState.gameBoard[row][col]
        if uiState.currCell.row == cell.row && uiState.currCell.col == cell.col && uiState.digitFirstNumber == 0 {
            uiState.currCell = Cell(-1, -1)
        } else {
            uiState.currCell = cell
        }
        let selected = uiState.currCell
        if selected.row < 0 || selected.locked { return }
        if (uiState.settings.inputMethod == 1 || overrideInputMethodDF) && uiState.digitFirstNumber > 0 {
            if longTap {
                setValueCell(0)
                setNote(uiState.digitFirstNumber)
                rememberMove()
            } else if !uiState.settings.remainingUse ||
                        (uiState.digitFirstNumber - 1 < uiState.remainingUsesList.count &&
                         uiState.remainingUsesList[uiState.digitFirstNumber - 1] > 0) {
                processNumberInput(uiState.digitFirstNumber)
                rememberMove()
                if uiState.notesToggled {
                    var updated = selected
                    updated.value = uiState.digitFirstNumber
                    uiState.currCell = updated
                }
            }
        } else if uiState.eraseButtonToggled {
            processNumberInput(0)
            rememberMove()
        }
        if longTap { sideEffects.append(.hapticFeedback) }
    }

    private func processInputKeyboard(number: Int, longTap: Bool) {
        guard uiState.gamePlaying, number >= 1, number <= uiState.size else { return }
        if !longTap {
            if uiState.settings.inputMethod == 0 && selectedCellEditable() {
                overrideInputMethodDF = false
                uiState.digitFirstNumber = 0
                processNumberInput(number)
                rememberMove()
            } else if uiState.settings.inputMethod == 1 {
                selectDigit(number)
            }
        } else if uiState.settings.inputMethod == 0 {
            overrideInputMethodDF = true
            selectDigit(number)
        }
        uiState.eraseButtonToggled = false
    }

    private func selectDigit(_ number: Int) {
        let digit = uiState.digitFirstNumber == number ? 0 : number
        uiState.digitFirstNumber = digit
        uiState.currCell = Cell(-1, -1, value: digit)
    }

    private func selectedCellEditable() -> Bool {
        let c = uiState.currCell
        if c.row < 0 || c.row >= uiState.gameBoard.count || c.col < 0 || c.col >= uiState.gameBoard.count {
            return false
        }
        return !uiState.gameBoard[c.row][c.col].locked
    }

    private func processNumberInput(_ number: Int) {
        guard uiState.gamePlaying, selectedCellEditable() else { return }
        if uiState.notesToggled && number > 0 {
            setValueCell(0)
            setNote(number)
        } else {
            clearNotesAtCell()
            let cell = uiState.currCell
            let existing = uiState.gameBoard[cell.row][cell.col].value
            setValueCell(existing == number ? 0 : number)
        }
    }

    private func clearNotesAtCell() {
        let r = uiState.currCell.row
        let c = uiState.currCell.col
        uiState.notes.removeAll { $0.row == r && $0.col == c }
    }

    private func setNote(_ number: Int) {
        let note = Note(row: uiState.currCell.row, col: uiState.currCell.col, value: number)
        if let idx = uiState.notes.firstIndex(of: note) {
            uiState.notes.remove(at: idx)
        } else {
            uiState.notes.append(note)
            uiState.notesTaken += 1
        }
    }

    private func setValueCell(_ value: Int, countMistake: Bool = true) {
        let selected = uiState.currCell
        var board = uiState.gameBoard.map { $0.map { var c = $0; c.value = c.value; return c } }
        board[selected.row][selected.col].value = value
        var checked = checkedBoard(board: board)
        if !countMistake {
            checked[selected.row][selected.col].error = false
        }
        let cell = checked[selected.row][selected.col]
        let wasError = cell.error
        uiState.gameBoard = checked
        uiState.currCell = cell
        uiState.remainingUsesList = countRemainingUses(board: checked)
        if countMistake && wasError {
            uiState.mistakesMade += 1
            if uiState.settings.mistakesLimit {
                uiState.mistakesCount += 1
            }
        }
        if value != 0 && uiState.settings.autoEraseNotes {
            uiState.notes = sudokuUtils.autoEraseNotes(
                board: checked,
                notes: uiState.notes,
                cell: cell,
                type: uiState.gameType
            )
        }
    }

    private func checkedBoard(board: [[Cell]]) -> [[Cell]] {
        board.map { row in
            row.map { cell in
                var copy = cell
                if cell.value == 0 || cell.locked {
                    copy.error = false
                } else {
                    switch uiState.settings.mistakesMethod {
                    case 1:
                        copy.error = !sudokuUtils.isValidCellDynamic(board: board, cell: cell, type: uiState.gameType)
                    case 2:
                        if cell.row < uiState.solvedBoard.count &&
                            cell.col < uiState.solvedBoard[cell.row].count {
                            copy.error = uiState.solvedBoard[cell.row][cell.col].value != cell.value
                        } else {
                            copy.error = false
                        }
                    default:
                        copy.error = false
                    }
                }
                return copy
            }
        }
    }

    private func checkMistakesAll() {
        let board = checkedBoard(board: uiState.gameBoard)
        uiState.gameBoard = board
        if uiState.currCell.row >= 0 && uiState.currCell.row < board.count &&
            uiState.currCell.col >= 0 && uiState.currCell.col < board[uiState.currCell.row].count {
            uiState.currCell = board[uiState.currCell.row][uiState.currCell.col]
        }
    }

    private func countRemainingUses(board: [[Cell]]) -> [Int] {
        let size = board.count
        return (1...size).map { size - sudokuUtils.countNumberInBoard(board: board, number: $0) }
    }

    private func rememberMove() {
        undoRedoManager.addState(GameState(board: uiState.gameBoard, notes: uiState.notes))
    }

    private func toolbarClick(_ item: ToolBarItem) {
        guard uiState.gamePlaying else { return }
        switch item {
        case .undo:
            if undoRedoManager.canUndo { restoreMove(undoRedoManager.undo()) }
        case .redo:
            if undoRedoManager.canRedo, let state = undoRedoManager.redo() { restoreMove(state) }
        case .hint:
            if !uiState.settings.disableHints { useHint() }
        case .note:
            uiState.notesToggled.toggle()
            uiState.eraseButtonToggled = false
        case .remove:
            if uiState.settings.inputMethod == 1 || uiState.eraseButtonToggled {
                toggleEraseButton()
            } else if selectedCellEditable() {
                clearNotesAtCell()
                setValueCell(0)
                rememberMove()
            }
        }
    }

    private func restoreMove(_ move: GameState) {
        let board = checkedBoard(board: move.board)
        uiState.gameBoard = board
        uiState.notes = move.notes
        uiState.remainingUsesList = countRemainingUses(board: board)
        if uiState.currCell.row >= 0 && uiState.currCell.row < board.count &&
            uiState.currCell.col >= 0 && uiState.currCell.col < board[uiState.currCell.row].count {
            uiState.currCell = board[uiState.currCell.row][uiState.currCell.col]
        }
    }

    private func useHint() {
        guard selectedCellEditable() else { return }
        let r = uiState.currCell.row
        let c = uiState.currCell.col
        let solution = uiState.solvedBoard[r][c].value
        if solution < 1 || solution > uiState.size || solution == uiState.gameBoard[r][c].value { return }
        clearNotesAtCell()
        setValueCell(solution, countMistake: false)
        accumulatedDuration += 30
        uiState.timeText = currentDuration().formattedDurationString()
        uiState.hintsUsed += 1
        rememberMove()
    }

    private func resetGame() {
        cancelAdvancedHint()
        if uiState.settings.resetTimerOnRestart {
            accumulatedDuration = 0
        }
        overrideInputMethodDF = false
        let board = initialBoard.map { $0.map { var c = $0; c.error = false; return c } }
        var fresh = GameUiState()
        fresh.isLoading = false
        fresh.settings = uiState.settings
        fresh.gameType = uiState.gameType
        fresh.gameDifficulty = uiState.gameDifficulty
        fresh.gameBoard = board
        fresh.solvedBoard = uiState.solvedBoard
        fresh.cages = uiState.cages
        fresh.remainingUsesList = countRemainingUses(board: board)
        fresh.timeText = accumulatedDuration.formattedDurationString()
        fresh.renderNotes = uiState.renderNotes
        uiState = fresh
        undoRedoManager = UndoRedoManager(initialState: GameState(board: uiState.gameBoard, notes: uiState.notes))
        playRequested = true
        startTimer()
        queueSave()
        sideEffects.append(.gameRestarted)
    }

    private func isCompleted() -> Bool {
        guard !uiState.solvedBoard.isEmpty, uiState.gameBoard.count == uiState.solvedBoard.count else { return false }
        for r in 0..<uiState.gameBoard.count {
            if uiState.gameBoard[r].count != uiState.solvedBoard[r].count { return false }
            for c in 0..<uiState.gameBoard[r].count {
                if uiState.gameBoard[r][c].value != uiState.solvedBoard[r][c].value {
                    return false
                }
            }
        }
        return true
    }

    private func finishGame(_ status: GameStatus) {
        guard !uiState.status.isFinished else { return }
        pauseTimer()
        cancelAdvancedHint()
        uiState.status = status
        uiState.currCell = Cell(-1, -1)
        uiState.giveUpDialog = false
        uiState.showMenu = false
        queueSave()
        if status == .won { observeRecordTimes() }
    }

    private func observeRecordTimes() {
        guard let board = boardEntity else { return }
        uiState.recordTimes = try? database.getRecordTimes(difficulty: board.difficulty, type: board.type)
    }

    private func currentDuration() -> Int64 {
        guard let started = timerStartedAt else { return accumulatedDuration }
        return accumulatedDuration + Int64(max(0, clock().timeIntervalSince(started)))
    }

    public func startTimer() {
        guard screenResumed, playRequested, !uiState.isLoading, uiState.loadError == nil,
              !uiState.status.isFinished, !uiState.settings.firstGame,
              !uiState.restartDialog, !uiState.giveUpDialog,
              uiState.boardToShare == nil, timerTask == nil else { return }
        timerStartedAt = clock()
        uiState.gamePlaying = true
        timerTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 500_000_000)
                guard let self = self, !Task.isCancelled else { return }
                await MainActor.run {
                    let elapsed = self.currentDuration()
                    self.uiState.timeText = elapsed.formattedDurationString()
                    self.queueSave()
                }
            }
        }
    }

    public func pauseTimer() {
        accumulatedDuration = currentDuration()
        timerStartedAt = nil
        timerTask?.cancel()
        timerTask = nil
        uiState.gamePlaying = false
        uiState.timeText = accumulatedDuration.formattedDurationString()
    }

    @discardableResult
    private func queueSave() -> Bool {
        guard let entity = boardEntity, !uiState.isLoading, uiState.loadError == nil else { return false }
        let snapshot = GameSnapshot(
            boardUid: entity.uid,
            gameBoard: uiState.gameBoard,
            notes: uiState.notes,
            durationSeconds: currentDuration(),
            mistakesCount: uiState.mistakesCount,
            status: uiState.status
        )
        do {
            try saveGame(snapshot)
            return true
        } catch {
            sideEffects.append(.saveFailed)
            return false
        }
    }

    private func getAdvancedHint() {
        guard uiState.gamePlaying, uiState.settings.advancedHintEnabled, !uiState.settings.disableHints else { return }
        let snapshot = uiState
        let hintSettings = settingsStore.advancedHintSettings
        let engine = hintEngine
        uiState.hint = HintSession(result: nil, cage: nil)
        hintTask?.cancel()
        hintTask = Task { [weak self] in
            let result = await Task.detached(priority: .userInitiated) {
                let found = engine.find(
                    type: snapshot.gameType,
                    board: snapshot.gameBoard,
                    solution: snapshot.solvedBoard,
                    notes: snapshot.notes,
                    settings: hintSettings,
                    selected: snapshot.currCell,
                    cages: snapshot.cages
                )
                let cage = inspectCage(
                    type: snapshot.gameType,
                    board: snapshot.gameBoard,
                    solution: snapshot.solvedBoard,
                    cages: snapshot.cages,
                    selected: snapshot.currCell,
                    hint: found
                )
                return HintSession(result: found, cage: cage)
            }.value
            guard let self = self, !Task.isCancelled else { return }
            await MainActor.run {
                if self.uiState.hint != nil {
                    self.uiState.hint = result
                }
            }
        }
    }

    private func cancelAdvancedHint() {
        hintTask?.cancel()
        hintTask = nil
        if uiState.hint != nil { uiState.hint = nil }
    }

    private func applyAdvancedHint() {
        guard uiState.gamePlaying else { return }
        guard let hint = uiState.hint?.result else { return }
        if let corr = hint as? SmartHintCorrection {
            applyValue(target: corr.wrong, erase: true)
        } else if let ded = hint as? SmartHintDeduction {
            if let placement = ded.placement {
                applyValue(target: placement, erase: false)
            } else {
                uiState.notes = ded.updateNotes(uiState.notes)
            }
        } else {
            return
        }
        rememberMove()
        cancelAdvancedHint()
    }

    private func applyValue(target: Candidate, erase: Bool) {
        let row = target.cell / uiState.size
        let col = target.cell % uiState.size
        guard row >= 0, row < uiState.gameBoard.count, col >= 0, col < uiState.gameBoard[row].count else { return }
        let cell = uiState.gameBoard[row][col]
        if cell.locked || cell.value != (erase ? target.value : 0) { return }
        uiState.currCell = cell
        clearNotesAtCell()
        setValueCell(erase ? 0 : target.value, countMistake: false)
    }

    private func leaveScreen(_ effect: GameUiSideEffect) {
        screenResumed = false
        pauseTimer()
        cancelAdvancedHint()
        uiState.showMenu = false
        queueSave()
        sideEffects.append(effect)
    }
}
