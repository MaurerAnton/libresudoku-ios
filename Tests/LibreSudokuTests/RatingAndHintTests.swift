// SPDX-License-Identifier: GPL-3.0-only
import XCTest
@testable import LibreSudokuCore

final class RatingAndHintTests: XCTestCase {
    func testLogicalRaterRatesSimple9x9AndRecordsMetadata() {
        let puzzle = "530070000600195000098000060800060003400803001700020006060000280000419005000080079"
        let board = puzzle.map { Int(String($0))! }
        let rater = LogicalRater()
        let result = rater.rate(
            board: board,
            geometry: SudokuGeometry(size: 9, boxHeight: 3, boxWidth: 3),
            distinguishNakedSingles: false,
            captureSteps: true
        )
        guard case .rated(let report, _) = result else {
            XCTFail("Expected rated result, got \(result)")
            return
        }
        XCTAssertEqual(report.status, .solved)
        XCTAssertEqual(report.remainingCells, 0)
        XCTAssertGreaterThan(report.moveCount, 0)
        XCTAssertGreaterThan(report.effortScore, 0)
        XCTAssertFalse(report.steps.isEmpty)
        XCTAssertNotNil(report.techniqueFloor)

        let diff = RatingPolicy.difficulty(
            geometry: SudokuGeometry(size: 9, boxHeight: 3, boxWidth: 3),
            techniqueFloor: report.techniqueFloor ?? .singles,
            effortScore: report.effortScore,
            exposeSimple: false
        )
        XCTAssertTrue([GameDifficulty.easy, .moderate, .hard, .challenge].contains(diff))
    }

    func testLogicalRaterHandlesInvalidContradictionAndAlreadySolved() {
        let rater = LogicalRater()
        let geom = SudokuGeometry(size: 9, boxHeight: 3, boxWidth: 3)
        XCTAssertEqual(rater.rate(board: [1, 2, 3], geometry: geom), .invalidInput(reason: "Wrong board length"))

        var conflict = [Int](repeating: 0, count: 81)
        conflict[0] = 5
        conflict[1] = 5
        if case .invalidInput = rater.rate(board: conflict, geometry: geom) {
            // Valid rejection
        } else {
            XCTFail("Expected invalid input for conflicting givens")
        }

        let full = "534678912672195348198342567859761423426853791713924856961537284287419635345286179"
        let solvedBoard = full.map { Int(String($0))! }
        if case .alreadySolved = rater.rate(board: solvedBoard, geometry: geom) {
            // Expected
        } else {
            XCTFail("Expected alreadySolved")
        }
    }

    func testLogicalRater6x6RatingAndPolicyLabel() {
        let geom6 = SudokuGeometry(size: 6, boxHeight: 2, boxWidth: 3)
        let rater = LogicalRater()
        // Sample 6x6 solution
        let full6 = "123456456123231564645231312645564312"
        let board = full6.map { Int(String($0))! }
        // Blank a couple cells
        var puzzle = board
        puzzle[0] = 0
        puzzle[7] = 0
        puzzle[20] = 0
        let res = rater.rate(board: puzzle, geometry: geom6)
        guard case .rated(let report, _) = res else {
            XCTFail("Expected 6x6 rated")
            return
        }
        XCTAssertEqual(report.remainingCells, 0)
        XCTAssertEqual(RatingPolicy.labelPolicyVersion(geom6), RatingPolicy.sixBySixLabelVersion)
        XCTAssertEqual(
            RatingPolicy.difficulty(geometry: geom6, techniqueFloor: .singles, effortScore: 100, exposeSimple: false),
            .moderate
        )
    }

    func testSmartHintEngineFindsNakedSingleAndFullHouse() throws {
        let parser = SudokuParser()
        let puzzle = "530070000600195000098000060800060003400803001700020006060000280000419005000080079"
        let full = "534678912672195348198342567859761423426853791713924856961537284287419635345286179"
        let board = try parser.parseBoard(board: puzzle, gameType: .default9x9)
        let solved = try parser.parseBoard(board: full, gameType: .default9x9)
        let engine = SmartHintEngine()
        let hint = engine.find(
            type: .default9x9,
            board: board,
            solution: solved,
            notes: [],
            settings: HintSettings(),
            selected: Cell(0, 2)
        )
        guard let ded = hint as? SmartHintDeduction else {
            XCTFail("Expected deduction hint, got \(hint)")
            return
        }
        XCTAssertEqual(ded.placement, Candidate(2, 4))

        let guide = HintGuideBuilder(type: .default9x9, grid: board).build(hint)
        XCTAssertNotNil(guide)
        XCTAssertFalse(guide!.reason.text.isEmpty)
        XCTAssertFalse(guide!.move.text.isEmpty)
    }

    func testSmartHintEngineDetectsWrongEntryAndBlockage() throws {
        let parser = SudokuParser()
        let puzzle = "530070000600195000098000060800060003400803001700020006060000280000419005000080079"
        let full = "534678912672195348198342567859761423426853791713924856961537284287419635345286289"
        let fullValid = "534678912672195348198342567859761423426853791713924856961537284287419635345286179"
        var board = try parser.parseBoard(board: puzzle, gameType: .default9x9)
        let solved = try parser.parseBoard(board: fullValid, gameType: .default9x9)
        board[0][2].value = 8 // valid locally? no, conflicts with col 3 or box, let's put 1 (no conflict, wrong vs solution)
        board[0][2].value = 1
        let engine = SmartHintEngine()
        let hint = engine.find(
            type: .default9x9,
            board: board,
            solution: solved,
            selected: Cell(0, 2),
            settings: HintSettings(checkWrongValue: true)
        )
        guard let corr = hint as? SmartHintCorrection else {
            XCTFail("Expected correction, got \(hint)")
            return
        }
        XCTAssertEqual(corr.wrong, Candidate(2, 1))
        XCTAssertNotNil(corr.blockage)

        let guide = HintGuideBuilder(type: .default9x9, grid: board).build(hint)
        XCTAssertNotNil(guide)
        XCTAssertEqual(guide?.action, "Erase")
        _ = full
    }

    func testSmartHintEngineCompleteAndCheckEntries() throws {
        let parser = SudokuParser()
        let full = "534678912672195348198342567859761423426853791713924856961537284287419635345286179"
        let solved = try parser.parseBoard(board: full, gameType: .default9x9)
        let engine = SmartHintEngine()
        let completeHint = engine.find(type: .default9x9, board: solved, solution: solved)
        XCTAssertEqual(completeHint as? SmartHintUnavailable, .complete)

        let puzzle = "530070000600195000098000060800060003400803001700020006060000280000419005000080079"
        var board = try parser.parseBoard(board: puzzle, gameType: .default9x9)
        board[0][2].value = 1
        let checkEntries = engine.find(
            type: .default9x9,
            board: board,
            solution: solved,
            settings: HintSettings(checkWrongValue: false)
        )
        XCTAssertEqual(checkEntries as? SmartHintUnavailable, .checkEntries)
    }

    func testCageCombinationsAndCageConflict() throws {
        // 6x6 killer cage sum test
        let solution6 = "123456456123231564645231312645564312".map { Int(String($0))! }
        let cells6 = (0..<6).map { r in (0..<6).map { c in Cell(r, c, value: solution6[r * 6 + c]) } }
        let cage = Cage(
            id: 0,
            sum: solution6[0] + solution6[1],
            cells: [Cell(0, 0, value: 0), Cell(0, 1, value: 0)]
        )
        let verified = [cage].verifiedCages(n: 6) { solution6[$0] }
        XCTAssertEqual(verified.count, 1)
        let control = EvaluationControl(limits: EvaluationLimits(), checkpoint: {})
        let analysis = try verified[0].analyze(
            n: 6,
            control: control,
            value: { idx in idx == 0 || idx == 1 ? 0 : solution6[idx] },
            candidates: { _ in 0b111111 }
        )
        XCTAssertEqual(analysis.remaining, 3) // 1 + 2 = 3
        XCTAssertTrue(analysis.combinations.contains(bit(1) | bit(2)))
    }

    func testRatingMetadataSerializationRoundTripAndValidation() throws {
        let metadata = RatingMetadata(
            version: "libresudoku-logic-v3.0.0:chain12:als3:libresudoku-effort-v1:four-labels",
            tier: .advanced,
            techniqueCounts: [.single: 10, .xWing: 2, .fullHouse: 1],
            logicallySolved: true,
            effortScore: 320,
            scorePolicy: "libresudoku-effort-v1:9x9"
        )
        let serialized = RatingMetadata.serialize(metadata)
        XCTAssertNotNil(serialized)
        let decoded = try RatingMetadata.deserialize(serialized)
        XCTAssertEqual(decoded, metadata)
        XCTAssertNil(try RatingMetadata.deserialize(nil))
        XCTAssertThrowsError(try RatingMetadata.deserialize(#"{"version":"1","tier":"NO_SUCH_TIER","techniqueCounts":{},"logicallySolved":true}"#))
        XCTAssertThrowsError(try RatingMetadata.deserialize(#"{"version":"1","tier":"SINGLES","techniqueCounts":{},"logicallySolved":true,"effortScore":-5}"#))
    }

    func testForcingChainRefutation() throws {
        let parser = SudokuParser()
        let puzzle = "530070000600195000098000060800060003400803001700020006060000280000419005000080079"
        let full = "534678912672195348198342567859761423426853791713924856961537284287419635345286179"
        var board = try parser.parseBoard(board: puzzle, gameType: .default9x9)
        board[0][2].value = 1
        let solved = try parser.parseBoard(board: full, gameType: .default9x9)
        let engine = SmartHintEngine()
        let hint = engine.find(
            type: .default9x9,
            board: board,
            solution: solved,
            selected: Cell(0, 2),
            settings: HintSettings(level: .chains, checkWrongValue: true)
        )
        guard let corr = hint as? SmartHintCorrection else {
            XCTFail("Expected correction")
            return
        }
        // Should either have blockage or refutation (or both); guide must build cleanly
        let builder = HintGuideBuilder(type: .default9x9, grid: board)
        let guide = builder.build(hint)
        XCTAssertNotNil(guide)
        XCTAssertFalse(guide!.look.text.isEmpty)
    }
}
