// SPDX-License-Identifier: GPL-3.0-only
import XCTest
@testable import LibreSudokuCore

final class EngineCoreTests: XCTestCase {
    func testGameTypeDimensionsAndBaseMapping() throws {
        XCTAssertEqual(GameType.default9x9.size, 9)
        XCTAssertEqual(GameType.default9x9.sectionHeight, 3)
        XCTAssertEqual(GameType.default9x9.sectionWidth, 3)
        XCTAssertEqual(GameType.default6x6.size, 6)
        XCTAssertEqual(GameType.default6x6.sectionHeight, 2)
        XCTAssertEqual(GameType.default6x6.sectionWidth, 3)
        XCTAssertEqual(GameType.default12x12.size, 12)
        XCTAssertEqual(GameType.default12x12.sectionHeight, 3)
        XCTAssertEqual(GameType.default12x12.sectionWidth, 4)

        XCTAssertEqual(try ClassicGameTypes.baseType(.killer9x9), .default9x9)
        XCTAssertEqual(try ClassicGameTypes.baseType(.killer6x6), .default6x6)
        XCTAssertEqual(try ClassicGameTypes.baseType(.killer12x12), .default12x12)
        XCTAssertThrowsError(try ClassicGameTypes.baseType(.unspecified))

        XCTAssertTrue(ClassicGameTypes.isSupported(.default9x9))
        XCTAssertFalse(ClassicGameTypes.isSupported(.killer9x9))
        XCTAssertFalse(ClassicGameTypes.isSupported(.unspecified))
    }

    func testDifficultyAndStatusDatabaseRoundTrips() {
        for d in GameDifficulty.allCases {
            XCTAssertEqual(GameDifficulty.fromDatabaseCode(d.databaseCode), d)
        }
        XCTAssertEqual(GameDifficulty.fromDatabaseCode(99), .unspecified)

        for s in [GameStatus.inProgress, .won, .givenUp, .mistakesLimitReached, .lost] {
            XCTAssertEqual(GameStatus.fromDatabaseCode(s.databaseCode), s)
            XCTAssertEqual(s.isFinished, s != .inProgress)
        }
        XCTAssertNil(GameStatus.fromDatabaseCode(99))

        for t in GameType.allCases {
            XCTAssertEqual(GameType.fromDatabaseCode(t.databaseCode), t)
        }
    }

    func testSudokuParserBoardAndRadix13RoundTrip() throws {
        let parser = SudokuParser()
        let twelveBoard = String(repeating: "0", count: 144)
        let parsed = try parser.parseBoard(board: twelveBoard, gameType: .default12x12)
        XCTAssertEqual(parsed.count, 12)
        XCTAssertEqual(parsed[0].count, 12)

        var cells = parsed
        cells[0][0].value = 10
        cells[0][1].value = 11
        cells[0][2].value = 12
        cells[0][3].value = 9
        let str = parser.boardToString(boardList: cells)
        XCTAssertEqual(str.count, 144)
        XCTAssertTrue(str.hasPrefix("abc9"))
        let reparsed = try parser.parseBoard(board: str, gameType: .default12x12)
        XCTAssertEqual(reparsed[0][0].value, 10)
        XCTAssertEqual(reparsed[0][1].value, 11)
        XCTAssertEqual(reparsed[0][2].value, 12)
        XCTAssertEqual(reparsed[0][3].value, 9)

        XCTAssertThrowsError(try parser.parseBoard(board: "123", gameType: .default9x9))
        XCTAssertThrowsError(try parser.parseBoard(board: String(repeating: "x", count: 81), gameType: .default9x9))
    }

    func testSudokuParserNotesRoundTrip() {
        let parser = SudokuParser()
        let notes = [
            Note(row: 0, col: 3, value: 1),
            Note(row: 0, col: 3, value: 5),
            Note(row: 7, col: 7, value: 9),
            Note(row: 10, col: 11, value: 12),
        ]
        let encoded = parser.notesToString(notes)
        let decoded = parser.parseNotes(encoded)
        XCTAssertEqual(decoded, notes)
        XCTAssertEqual(parser.parseNotes(""), [])
    }

    func testSudokuUtilsCandidatesAndAutoErase() throws {
        let parser = SudokuParser()
        let board = try parser.parseBoard(
            board: "530070000600195000098000060800060003400803001700020006060000280000419005000080079",
            gameType: .default9x9
        )
        let utils = SudokuUtils()
        let cell = board[0][2]
        XCTAssertEqual(utils.getCandidates(board: board, cell: cell, type: .default9x9), [1, 2, 4])
        XCTAssertTrue(utils.isValidCellDynamic(board: board, cell: cell, type: .default9x9))

        // Invalid duplicate in row
        var bad = board
        bad[0][2].value = 5
        XCTAssertFalse(utils.isValidCellDynamic(board: bad, cell: bad[0][2], type: .default9x9))

        let notes = utils.computeNotes(board: board, type: .default9x9)
        XCTAssertFalse(notes.isEmpty)
        var placed = board
        placed[0][0].value = 2
        let erased = utils.autoEraseNotes(board: placed, notes: notes, cell: placed[0][0], type: .default9x9)
        XCTAssertFalse(erased.contains { $0.value == 2 && ($0.row == 0 || $0.col == 0 || ($0.row < 3 && $0.col < 3)) })
    }

    func testUndoRedoManagerBehavior() throws {
        let parser = SudokuParser()
        let initial = try parser.parseBoard(board: String(repeating: "0", count: 81), gameType: .default9x9)
        let s0 = GameState(board: initial, notes: [])
        let manager = UndoRedoManager(initialState: s0)
        XCTAssertFalse(manager.canUndo)
        XCTAssertFalse(manager.canRedo)

        var b1 = initial
        b1[0][0].value = 5
        let s1 = GameState(board: b1, notes: [])
        manager.addState(s1)
        XCTAssertTrue(manager.canUndo)
        XCTAssertFalse(manager.canRedo)

        // Duplicate state ignored
        manager.addState(s1)
        XCTAssertEqual(manager.count(), 2)

        var b2 = initial
        b2[0][1].value = 3
        let s2 = GameState(board: b2, notes: [Note(row: 0, col: 1, value: 9)])
        manager.addState(s2)
        XCTAssertEqual(manager.count(), 3)

        let undone = manager.undo()
        XCTAssertEqual(undone, s1)
        XCTAssertTrue(manager.canRedo)

        let redone = manager.redo()
        XCTAssertEqual(redone, s2)
        XCTAssertNil(manager.redo())

        // Branching truncates redo stack
        _ = manager.undo()
        let s3 = GameState(board: initial, notes: [])
        manager.addState(s3)
        XCTAssertFalse(manager.canRedo)
        XCTAssertEqual(manager.count(), 3)
    }

    func testDurationFormatting() {
        XCTAssertEqual(Int64(0).formattedDurationString(), "00:00")
        XCTAssertEqual(Int64(65).formattedDurationString(), "01:05")
        XCTAssertEqual(Int64(3661).formattedDurationString(), "01:01:01")
    }

    func testDLXSolver6x6And9x9UniquenessAndImpossible() {
        // Standard puzzle with unique solution
        let givens = "530070000600195000098000060800060003400803001700020006060000280000419005000080079"
        let parser = SudokuParser()
        let ints = givens.map { Int(String($0))! }
        let res = SudokuSolver.solve(board: ints, type: .default9x9)
        guard case .success(let solution, let count) = res else {
            XCTFail("Expected unique solution")
            return
        }
        XCTAssertEqual(count, 1)
        XCTAssertEqual(solution.count, 81)
        // Verify validity
        let solved = try! parser.parseBoard(board: parser.boardToString(board: solution), gameType: .default9x9)
        let utils = SudokuUtils()
        for r in 0..<9 {
            for c in 0..<9 {
                XCTAssertNotEqual(solved[r][c].value, 0)
                XCTAssertTrue(utils.isValidCellDynamic(board: solved, cell: solved[r][c], type: .default9x9))
            }
        }

        // Empty board must report multiple solutions (count == 2)
        let empty = [Int](repeating: 0, count: 81)
        let multi = SudokuSolver.solve(board: empty, type: .default9x9)
        guard case .success(_, let multiCount) = multi else {
            XCTFail("Expected multiple solutions")
            return
        }
        XCTAssertEqual(multiCount, 2)

        // Conflicting givens must be impossible
        var conflict = empty
        conflict[0] = 5
        conflict[1] = 5
        XCTAssertEqual(SudokuSolver.solve(board: conflict, type: .default9x9), .impossible)

        // Budget exceeded
        let tight = SudokuSolver.solveBlocking(board: empty, type: .default9x9, maxSearchNodes: 2)
        XCTAssertEqual(tight, .budgetExceeded)
    }

    func testDLX6x6GenerationAndUniqueness() throws {
        let grid = try DlxGenerator.generateWithSolution(
            type: .default6x6,
            targetEmptyCells: 16,
            random: SeededRandom(seed: 42)
        )
        XCTAssertEqual(grid.puzzle.count, 36)
        XCTAssertEqual(grid.solution.count, 36)
        XCTAssertGreaterThanOrEqual(grid.emptyCells, 10)
        let solveBack = SudokuSolver.solve(board: grid.puzzle, type: .default6x6)
        guard case .success(let sol, let count) = solveBack else {
            XCTFail("Expected unique solution for generated 6x6")
            return
        }
        XCTAssertEqual(count, 1)
        XCTAssertEqual(sol, grid.solution)
    }

    func testKillerCageGeneratorCoverageAndSums() throws {
        let grid = try DlxGenerator.generateWithSolution(
            type: .default6x6,
            targetEmptyCells: 12,
            random: SeededRandom(seed: 7)
        )
        let cells = (0..<6).map { r in (0..<6).map { c in Cell(r, c, value: grid.solution[r * 6 + c]) } }
        let gen = CageGenerator(board: cells, type: .killer6x6, seed: 99)
        let cages = gen.generate(minSize: 2, maxSize: 4)
        XCTAssertFalse(cages.isEmpty)
        let covered = cages.flatMap { $0.cells }.map { $0.row * 6 + $0.col }
        XCTAssertEqual(Set(covered).count, 36)
        XCTAssertEqual(covered.count, 36)
        for cage in cages {
            let sum = cage.cells.reduce(0) { $0 + $1.value }
            XCTAssertEqual(sum, cage.sum)
        }
    }
}
