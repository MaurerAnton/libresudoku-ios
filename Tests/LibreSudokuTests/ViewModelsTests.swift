// SPDX-License-Identifier: GPL-3.0-only
import XCTest
@testable import LibreSudokuCore

@MainActor
final class ViewModelsTests: XCTestCase {
    func testGameViewModelFullLifecycleWinAndUndoRedo() async throws {
        let db = try AppDatabase.inMemory()
        let settings = SettingsStore(suiteName: "vm-game-\(UUID().uuidString)")
        settings.inputMethod = 0
        settings.firstGame = false
        settings.timerEnabled = true
        settings.mistakesLimit = true

        // 6x6 unique puzzle
        let givens6 = "003020600900305001001806400008102900700000008006708200002609500800203009005010300"
        let solved6 = "534678912672195348198342567859761423426853791713924856961537284287419635345286179"
        // Use 6x6 valid puzzle instead
        let grid = try DlxGenerator.generateWithSolution(type: .default6x6, targetEmptyCells: 12, random: SeededRandom(seed: 2025))
        let parser = SudokuParser()
        let board = SudokuBoard(
            uid: 0,
            initialBoard: parser.boardToString(board: grid.puzzle),
            solvedBoard: parser.boardToString(board: grid.solution),
            difficulty: .easy,
            type: .default6x6
        )
        let uid = try db.insertBoard(board)
        _ = givens6
        _ = solved6

        var now = Date(timeIntervalSince1970: 1_700_000_000)
        let vm = GameViewModel(gameUid: uid, database: db, settingsStore: settings, clock: { now })
        vm.sendEvent(.screenResumed)
        XCTAssertFalse(vm.uiState.isLoading)
        XCTAssertNil(vm.uiState.loadError)
        XCTAssertTrue(vm.uiState.gamePlaying)
        XCTAssertEqual(vm.uiState.gameType, .default6x6)

        // Find an empty cell and enter its solution
        var emptyRow = -1
        var emptyCol = -1
        for r in 0..<6 where emptyRow < 0 {
            for c in 0..<6 where vm.uiState.gameBoard[r][c].value == 0 {
                emptyRow = r
                emptyCol = c
                break
            }
        }
        XCTAssertGreaterThanOrEqual(emptyRow, 0)
        let solutionDigit = vm.uiState.solvedBoard[emptyRow][emptyCol].value
        vm.sendEvent(.cellTapped(row: emptyRow, col: emptyCol))
        vm.sendEvent(.numberTapped(number: solutionDigit))
        XCTAssertEqual(vm.uiState.gameBoard[emptyRow][emptyCol].value, solutionDigit)

        // Undo and redo
        vm.sendEvent(.toolbarClicked(.undo))
        XCTAssertEqual(vm.uiState.gameBoard[emptyRow][emptyCol].value, 0)
        vm.sendEvent(.toolbarClicked(.redo))
        XCTAssertEqual(vm.uiState.gameBoard[emptyRow][emptyCol].value, solutionDigit)

        // Note toggle
        vm.sendEvent(.toolbarClicked(.note))
        XCTAssertTrue(vm.uiState.notesToggled)
        vm.sendEvent(.cellTapped(row: emptyRow, col: emptyCol))
        vm.sendEvent(.numberTapped(number: 1))
        XCTAssertTrue(vm.uiState.notes.contains(Note(row: emptyRow, col: emptyCol, value: 1)))
        vm.sendEvent(.toolbarClicked(.note))

        // Restart
        vm.sendEvent(.showRestartDialog)
        XCTAssertTrue(vm.uiState.restartDialog)
        vm.sendEvent(.confirmRestart)
        XCTAssertEqual(vm.uiState.gameBoard[emptyRow][emptyCol].value, 0)

        // Pause / resume
        vm.sendEvent(.togglePause)
        XCTAssertFalse(vm.uiState.gamePlaying)
        vm.sendEvent(.togglePause)
        XCTAssertTrue(vm.uiState.gamePlaying)

        // Give up
        vm.sendEvent(.showGiveUpDialog)
        XCTAssertTrue(vm.uiState.giveUpDialog)
        vm.sendEvent(.confirmGiveUp)
        XCTAssertEqual(vm.uiState.status, .givenUp)
        XCTAssertFalse(vm.uiState.gamePlaying)
    }

    func testGameViewModelCompletesPuzzleWhenAllCellsCorrect() throws {
        let db = try AppDatabase.inMemory()
        let settings = SettingsStore(suiteName: "vm-win-\(UUID().uuidString)")
        settings.inputMethod = 0
        settings.firstGame = false
        settings.autoEraseNotes = true

        // 6x6 puzzle with only 2 empty cells
        let solutionStr = "123456456123231564645231312645564312"
        let winningMoveRow = 0
        let winningMoveCol = 0
        var puzzleChars = Array(solutionStr)
        puzzleChars[0] = "0"
        let puzzleStr = String(puzzleChars)

        let uid = try db.insertBoard(SudokuBoard(
            uid: 0,
            initialBoard: puzzleStr,
            solvedBoard: solutionStr,
            difficulty: .easy,
            type: .default6x6
        ))

        let vm = GameViewModel(gameUid: uid, database: db, settingsStore: settings)
        vm.sendEvent(.screenResumed)
        XCTAssertEqual(vm.uiState.status, .inProgress)

        vm.sendEvent(.cellTapped(row: winningMoveRow, col: winningMoveCol))
        vm.sendEvent(.numberTapped(number: 1))
        XCTAssertEqual(vm.uiState.status, .won)
        XCTAssertFalse(vm.uiState.gamePlaying)
        XCTAssertNotNil(vm.uiState.recordTimes)
    }

    func testGameViewModelRegularHintAdds30SecondsAndAppliesHint() throws {
        let db = try AppDatabase.inMemory()
        let settings = SettingsStore(suiteName: "vm-hint-\(UUID().uuidString)")
        settings.inputMethod = 0
        settings.firstGame = false
        settings.advancedHintEnabled = true

        let solutionStr = "123456456123231564645231312645564312"
        var puzzleChars = Array(solutionStr)
        puzzleChars[0] = "0"
        puzzleChars[1] = "0"
        puzzleChars[2] = "0"
        let uid = try db.insertBoard(SudokuBoard(
            uid: 0,
            initialBoard: String(puzzleChars),
            solvedBoard: solutionStr,
            difficulty: .easy,
            type: .default6x6
        ))

        let vm = GameViewModel(gameUid: uid, database: db, settingsStore: settings)
        vm.sendEvent(.screenResumed)

        // Regular hint
        vm.sendEvent(.cellTapped(row: 0, col: 0))
        vm.sendEvent(.toolbarClicked(.hint))
        XCTAssertEqual(vm.uiState.gameBoard[0][0].value, 1)
        XCTAssertEqual(vm.uiState.hintsUsed, 1)
        XCTAssertTrue(vm.uiState.timeText.hasPrefix("00:30"))

        // Advanced hint
        vm.sendEvent(.cellTapped(row: 0, col: 1))
        vm.sendEvent(.requestAdvancedHint)
        XCTAssertNotNil(vm.uiState.hint)
        vm.sendEvent(.cancelAdvancedHint)
        XCTAssertNil(vm.uiState.hint)
    }

    func testHomeAndStatisticsAndHistoryViewModels() throws {
        let db = try AppDatabase.inMemory()
        let settings = SettingsStore(suiteName: "vm-home-\(UUID().uuidString)")
        let theme = ThemeSettingsStore(suiteName: "vm-theme-\(UUID().uuidString)")
        let tips = TipCardsStore(suiteName: "vm-tips-\(UUID().uuidString)")
        settings.lastSelectedGameDifficultyType = (.hard, .default6x6)

        let home = HomeViewModel(database: db, settingsStore: settings)
        XCTAssertEqual(home.selectedDifficulty, .hard)
        XCTAssertEqual(home.selectedType, .default6x6)
        home.changeDifficulty(step: 1)
        XCTAssertEqual(home.selectedDifficulty, .challenge)
        home.changeDifficulty(step: 1)
        XCTAssertEqual(home.selectedDifficulty, .easy)
        home.changeType(step: -1)
        XCTAssertEqual(home.selectedType, .killer6x6)

        // Insert won game and check stats
        let givens = "530070000600195000098000060800060003400803001700020006060000280000419005000080079"
        let uid = try db.insertBoard(SudokuBoard(uid: 0, initialBoard: givens, solvedBoard: "", difficulty: .hard, type: .default9x9))
        try db.saveGame(SavedGame(uid: uid, currentBoard: givens, notes: "", timer: 240, status: .won, finishedAt: Date()))

        let stats = StatisticsViewModel(database: db, settingsStore: settings, tipCardsStore: tips)
        XCTAssertEqual(stats.statistics.won, 1)
        XCTAssertEqual(stats.statistics.winRate, 100)
        XCTAssertEqual(stats.statistics.streak.current, 1)
        XCTAssertEqual(stats.statistics.streak.best, 1)

        stats.setDifficulty(.hard)
        stats.setType(.default9x9)
        XCTAssertEqual(stats.leaderboard.records.count, 1)
        XCTAssertEqual(stats.leaderboard.times?.best, 240)
        stats.deleteRecord(boardUid: uid)
        XCTAssertTrue(stats.leaderboard.records.isEmpty)

        let history = HistoryViewModel(database: db, settingsStore: settings)
        XCTAssertEqual(history.filteredGames.count, 1)
        history.selectFilter(.completed)
        XCTAssertEqual(history.filteredGames.count, 1)
        history.selectFilter(.inProgress)
        XCTAssertEqual(history.filteredGames.count, 0)
    }

    func testCreateSudokuViewModelValidationAndSave() throws {
        let db = try AppDatabase.inMemory()
        let settings = SettingsStore(suiteName: "vm-create-\(UUID().uuidString)")
        settings.inputMethod = 0
        let vm = CreateSudokuViewModel(database: db, settingsStore: settings)

        let puzzle = "530070000600195000098000060800060003400803001700020006060000280000419005000080079"
        XCTAssertTrue(vm.setFromString(puzzle))
        XCTAssertEqual(vm.gameType, .default9x9)
        vm.saveGame()
        XCTAssertEqual(vm.saveState, .saved)
        XCTAssertEqual(try db.getAllBoards().count, 1)

        // Invalid multiple-solution puzzle
        let vm2 = CreateSudokuViewModel(database: db, settingsStore: settings)
        vm2.setFromString(String(repeating: "0", count: 36))
        vm2.changeGameType(.default6x6)
        vm2.saveGame()
        if case .failed(let error, _) = vm2.saveState {
            XCTAssertEqual(error, .multipleSolutions)
        } else {
            XCTFail("Expected multipleSolutions failure")
        }
    }

    func testImportPuzzleViewModelAndFolderOperations() throws {
        let db = try AppDatabase.inMemory()
        let board = SudokuBoard(
            uid: 0,
            initialBoard: "530070000600195000098000060800060003400803001700020006060000280000419005000080079",
            solvedBoard: "",
            difficulty: .easy,
            type: .default9x9
        )
        let link = try PuzzleShareCodec.encode(board: board)
        let vm = ImportPuzzleViewModel(database: db, initialLink: link)
        XCTAssertNotNil(vm.uiState.preview)
        XCTAssertNil(vm.uiState.error)

        vm.sendEvent(.showFolderDialog)
        if case .create = vm.uiState.folderDialog {
            // Expected since no folders exist yet
        } else {
            XCTFail("Expected create folder dialog when no folders exist")
        }
        vm.sendEvent(.changeFolderName("Shared Set"))
        vm.sendEvent(.createFolder)
        XCTAssertTrue(vm.drainEffects().contains(where: {
            if case .openFolder = $0 { return true }
            return false
        }))
        XCTAssertEqual(try db.getAllBoards().count, 1)
        XCTAssertEqual(try db.getAllFolders().first?.name, "Shared Set")

        // Invalid link
        let vmBad = ImportPuzzleViewModel(database: db)
        vmBad.sendEvent(.pasteLink("not-a-valid-link"))
        XCTAssertNotNil(vmBad.uiState.error)
        XCTAssertNil(vmBad.uiState.preview)
    }

    func testWinStreakAndGameStatistics() {
        let results: [GameResult] = [
            GameResult(status: .won, streakInterrupted: false),
            GameResult(status: .won, streakInterrupted: false),
            GameResult(status: .won, streakInterrupted: false),
            GameResult(status: .givenUp, streakInterrupted: false),
            GameResult(status: .won, streakInterrupted: false),
            GameResult(status: .inProgress, streakInterrupted: false),
        ]
        let streak = winStreak(results)
        XCTAssertEqual(streak.current, 1)
        XCTAssertEqual(streak.best, 3)
        XCTAssertTrue(streak.hasActiveGame)

        let stats = gameStatistics(results)
        XCTAssertEqual(stats.started, 6)
        XCTAssertEqual(stats.finished, 5)
        XCTAssertEqual(stats.won, 4)
        XCTAssertEqual(stats.winRate, 80)
    }
}
