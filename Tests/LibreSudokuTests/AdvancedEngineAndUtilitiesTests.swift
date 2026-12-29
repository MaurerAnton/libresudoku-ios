// SPDX-License-Identifier: GPL-3.0-only
import XCTest
@testable import LibreSudokuCore

final class AdvancedEngineAndUtilitiesTests: XCTestCase {
    func testPuzzleLibraryServiceExportsDuplicatesAndStats() throws {
        let db = try AppDatabase.inMemory()
        let service = PuzzleLibraryService(database: db)
        let givens = "530070000600195000098000060800060003400803001700020006060000280000419005000080079"
        let folderId = try db.insertFolder(Folder(uid: 0, name: "TestFolder"))
        let id1 = try db.insertBoard(SudokuBoard(uid: 0, initialBoard: givens, solvedBoard: "", difficulty: .unspecified, type: .default9x9, folderId: folderId))
        let id2 = try db.insertBoard(SudokuBoard(uid: 0, initialBoard: givens, solvedBoard: "", difficulty: .easy, type: .default9x9, folderId: folderId))
        try db.saveGame(SavedGame(uid: id1, currentBoard: givens, notes: "", timer: 60, status: .won, finishedAt: Date()))

        let summary = try service.folderStatistics(folderUid: folderId)
        XCTAssertEqual(summary?.totalPuzzles, 2)
        XCTAssertEqual(summary?.wonCount, 1)
        XCTAssertEqual(summary?.unplayedCount, 1)
        XCTAssertEqual(summary?.completionRatePercent, 50)

        let duplicates = try service.findDuplicatePuzzles()
        XCTAssertEqual(duplicates.count, 1)
        XCTAssertEqual(Set(duplicates[0].boardUids), Set([id1, id2]))

        let sdmExport = try service.exportFolder(folderUid: folderId, format: .sdm)
        XCTAssertEqual(sdmExport.exportedCount, 2)
        XCTAssertEqual(sdmExport.content.split(separator: "\n").count, 2)

        let xmlExport = try service.exportFolder(folderUid: folderId, format: .openSudokuXml)
        XCTAssertTrue(xmlExport.content.contains("<opensudoku"))
        let parsedBack = OpenSudokuParser().toBoards(content: xmlExport.content)
        guard case .success(let imported) = parsedBack else {
            XCTFail("Exported OpenSudoku XML must parse back")
            return
        }
        XCTAssertEqual(imported.count, 2)

        let search = try service.searchBoards(difficulty: .easy, type: .default9x9)
        XCTAssertEqual(search.count, 1)
        XCTAssertEqual(search.first?.0.uid, id2)
    }

    func testBoardGeometryAndAccessibility() {
        let metrics9 = BoardGeometryMetrics(type: .default9x9, containerWidth: 390, containerHeight: 844, fontSizePreference: 0)
        XCTAssertEqual(metrics9.cellLayouts().count, 81)
        XCTAssertEqual(metrics9.cellIndex(atX: 1.0, y: 1.0), 0)
        let slot = metrics9.noteSlotCenter(cellIndex: 0, value: 9)
        XCTAssertNotNil(slot)
        XCTAssertGreaterThan(slot!.fontSize, 0)

        let label = BoardAccessibility.cellLabel(
            cell: Cell(0, 0, value: 5, locked: true),
            boardSize: 9,
            notes: [],
            isSelected: true,
            isLocked: true
        )
        XCTAssertTrue(label.contains("Row 1, Column 1"))
        XCTAssertTrue(label.contains("given 5"))
        XCTAssertTrue(label.contains("selected"))

        let cage = Cage(id: 0, sum: 6, cells: [Cell(0, 0), Cell(0, 1)])
        let segments = metrics9.cageEdgeSegments(for: cage)
        XCTAssertFalse(segments.isEmpty)
    }

    func testGameMoveLogAndReplayEngine() {
        let parser = SudokuParser()
        let initialBoard = (try? parser.parseBoard(board: String(repeating: "0", count: 36), gameType: .default6x6)) ?? []
        let solutionBoard = (try? parser.parseBoard(board: "123456456123231564645231312645564312", gameType: .default6x6)) ?? []
        let log = GameMoveLog(initialState: GameState(board: initialBoard, notes: []))
        var board = initialBoard
        board[0][0].value = 1
        let move1 = log.record(nextState: GameState(board: board, notes: [Note(row: 0, col: 1, value: 2)]), elapsedSeconds: 5)
        XCTAssertNotNil(move1)
        XCTAssertEqual(log.totalValuePlacements(), 1)
        XCTAssertEqual(log.totalNoteChanges(), 1)

        board[0][1].value = 6 // wrong
        _ = log.record(nextState: GameState(board: board, notes: []), elapsedSeconds: 10)
        XCTAssertEqual(log.totalValuePlacements(), 2)
        XCTAssertEqual(log.totalNoteChanges(), 2)

        let engine = GameReplayEngine(gameType: .default6x6)
        let analysis = engine.analyze(log: log, solution: solutionBoard)
        XCTAssertEqual(analysis.frames.count, 2)
        XCTAssertEqual(analysis.totalValuePlacements, 2)
        XCTAssertEqual(analysis.accurateEntryRatioPercent, 50)
        XCTAssertEqual(analysis.firstMistakeMoveIndex, 1)
    }

    func testStatisticsReportBuilderAndCSV() throws {
        let db = try AppDatabase.inMemory()
        let givens = "530070000600195000098000060800060003400803001700020006060000280000419005000080079"
        let uid1 = try db.insertBoard(SudokuBoard(uid: 0, initialBoard: givens, solvedBoard: "", difficulty: .hard, type: .default9x9))
        let uid2 = try db.insertBoard(SudokuBoard(uid: 0, initialBoard: givens, solvedBoard: "", difficulty: .hard, type: .default9x9))
        try db.saveGame(SavedGame(uid: uid1, currentBoard: givens, notes: "", timer: 100, status: .won, finishedAt: Date()))
        try db.saveGame(SavedGame(uid: uid2, currentBoard: givens, notes: "", timer: 200, status: .won, finishedAt: Date(), recordHidden: true))

        let report = try StatisticsReportBuilder(database: db).buildDetailedReport()
        XCTAssertEqual(report.overall.won, 2)
        XCTAssertEqual(report.visibleWinsCount, 1)
        XCTAssertEqual(report.hiddenWinsCount, 1)
        XCTAssertEqual(report.totalPlayTimeSeconds, 300)
        XCTAssertEqual(report.byDifficulty.first?.bestTimeSeconds, 100)
        let csv = report.exportCSV()
        XCTAssertTrue(csv.contains("overall,all"))
        XCTAssertTrue(csv.contains("difficulty,Hard"))
    }

    func testValidatorAndInteractiveTutorialsAndDiagnostics() {
        let givens = "530070000600195000098000060800060003400803001700020006060000280000419005000080079".map { Int(String($0))! }
        let report = SudokuValidator.fullValidation(givens: givens, type: .default9x9)
        XCTAssertTrue(report.isValid)
        XCTAssertTrue(report.hasUniqueSolution)
        XCTAssertNotNil(report.solution)
        XCTAssertNotNil(report.difficulty)

        let lesson = InteractiveTutorialCatalog.lessons[0]
        let session = InteractiveTutorialSession(lesson: lesson)
        let step = session.currentStep!
        XCTAssertFalse(session.submitEntry(row: 0, col: 0, value: 1))
        XCTAssertEqual(session.incorrectAttempts, 1)
        XCTAssertTrue(session.submitEntry(row: step.expectedRow, col: step.expectedCol, value: step.expectedValue))
        XCTAssertTrue(session.isFinished)

        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("ls-crash-\(UUID().uuidString)")
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let store = CrashDiagnosticsStore(directory: dir)
        store.saveReport(CrashReport(message: "Test crash", stack: "stack"))
        XCTAssertEqual(store.loadLastCrash()?.message, "Test crash")
        XCTAssertNotNil(CrashDiagnosticsStore.githubIssueURL(for: store.loadLastCrash()!))
        store.clear()
        XCTAssertNil(store.loadLastCrash())
        try? FileManager.default.removeItem(at: dir)
    }

    func testMonetPaletteAndPreferenceValidatorAndTechniqueCatalog() {
        var pSettings = SettingsStore(suiteName: "val-settings-\(UUID().uuidString)")
        pSettings.inputMethod = 9
        pSettings.fontSize = 12
        var pTheme = ThemeSettingsStore(suiteName: "val-theme-\(UUID().uuidString)")
        pTheme.darkTheme = 7
        pTheme.themePaletteStyle = 99

        let issues = PreferenceValidator.validate(settings: pSettings, theme: pTheme)
        XCTAssertEqual(issues.count, 4)
        let fixed = PreferenceValidator.normalize(settings: pSettings, theme: pTheme)
        XCTAssertEqual(fixed, 4)
        XCTAssertTrue(PreferenceValidator.validate(settings: pSettings, theme: pTheme).isEmpty)

        for tech in Technique.allCases {
            XCTAssertFalse(TechniqueDescriptionCatalog.title(for: tech).isEmpty)
            XCTAssertFalse(TechniqueDescriptionCatalog.summary(for: tech).isEmpty)
        }

        let meta = RatingMetadata(
            version: "v3",
            tier: .basic,
            techniqueCounts: [.single: 5, .nakedPairRow: 1],
            effortScore: 80
        )
        let insight = RatingInsightBuilder.buildInsights(metadata: meta, difficulty: .moderate)
        XCTAssertEqual(insight.moveCount, 6)
        XCTAssertEqual(insight.effortScore, 80)
        XCTAssertFalse(insight.explanation.isEmpty)
    }

    func testGenerationProfilesAndSixBySixTwelveByTwelveGeneration() async throws {
        XCTAssertTrue(RatingPolicy.canSkipSingles(
            geometry: SudokuGeometry(size: 9, boxHeight: 3, boxWidth: 3),
            maxHoles: 40,
            target: .hard,
            exposeSimple: false
        ))

        let profile9 = try ClassicGenerationProfiles.forType(.default9x9)
        XCTAssertEqual(profile9.topK, 4)
        XCTAssertEqual(profile9.plan(difficulty: .challenge, killerBase: false).order, .shuffled)

        // 6x6 & 12x12 generation smoke test with fast target
        let gen = GamePuzzleGenerator()
        let p6 = try await gen.generate(type: .default6x6, targetDifficulty: .unspecified)
        XCTAssertEqual(p6.solutionCount, 1)
        let sol6 = SudokuSolver.solve(board: p6.puzzle, type: .default6x6)
        guard case .success(_, let count6) = sol6 else {
            XCTFail("Generated 6x6 must be uniquely solvable")
            return
        }
        XCTAssertEqual(count6, 1)

        let p12 = try await gen.generate(type: .default12x12, targetDifficulty: .unspecified)
        XCTAssertEqual(p12.solutionCount, 1)
        XCTAssertEqual(p12.puzzle.count, 144)
    }
}
