// SPDX-License-Identifier: GPL-3.0-only
import XCTest
@testable import LibreSudokuCore

final class SharingAndParsingTests: XCTestCase {
    func testPuzzleShareCodecClassic6x6And9x9RoundTrip() throws {
        let board9 = SudokuBoard(
            uid: 0,
            initialBoard: "530070000600195000098000060800060003400803001700020006060000280000419005000080079",
            solvedBoard: "",
            difficulty: .easy,
            type: .default9x9
        )
        let uri9 = try PuzzleShareCodec.encode(board: board9)
        XCTAssertTrue(uri9.hasPrefix("libresudoku://p/1/c9/"))
        XCTAssertLessThanOrEqual(uri9.count, PuzzleShareCodec.maxURILength)
        let decoded9 = try PuzzleShareCodec.decode(uri: uri9)
        XCTAssertEqual(decoded9.initialBoard, board9.initialBoard)
        XCTAssertEqual(decoded9.type, .default9x9)
        XCTAssertEqual(decoded9.solvedBoard.count, 81)
        XCTAssertNil(decoded9.killerCages)

        // Tampering must fail CRC
        let tampered = String(uri9.dropLast()) + (uri9.last == "A" ? "B" : "A")
        XCTAssertThrowsError(try PuzzleShareCodec.decode(uri: tampered))
    }

    func testPuzzleShareCodecKillerRoundTrip() throws {
        let grid = try DlxGenerator.generateWithSolution(type: .default6x6, targetEmptyCells: 12, random: SeededRandom(seed: 11))
        let cells = (0..<6).map { r in (0..<6).map { c in Cell(r, c, value: grid.solution[r * 6 + c]) } }
        let cages = CageGenerator(board: cells, type: .killer6x6, seed: 55).generate(minSize: 2, maxSize: 4)
        let parser = SudokuParser()
        let board = SudokuBoard(
            uid: 0,
            initialBoard: parser.boardToString(board: grid.puzzle),
            solvedBoard: parser.boardToString(board: grid.solution),
            difficulty: .easy,
            type: .killer6x6,
            killerCages: parser.killerSudokuCagesToString(cages)
        )
        let uri = try PuzzleShareCodec.encode(board: board)
        XCTAssertTrue(uri.hasPrefix("libresudoku://p/1/k6/"))
        let decoded = try PuzzleShareCodec.decode(uri: uri)
        XCTAssertEqual(decoded.type, .killer6x6)
        XCTAssertEqual(decoded.initialBoard, board.initialBoard)
        XCTAssertNotNil(decoded.killerCages)
        let decodedCages = parser.parseKillerSudokuCages(decoded.killerCages!)
        XCTAssertEqual(decodedCages.count, cages.count)
    }

    func testSdmParserImportAndExport() {
        let sdm = """
        530070000600195000098000060800060003400803001700020006060000280000419005000080079
        000605000003020800045090270500000001062000540400000007098060450006040700000203000
        """
        let result = SdmParser().toBoards(content: sdm)
        guard case .success(let boards) = result else {
            XCTFail("Expected SDM import success")
            return
        }
        XCTAssertEqual(boards.count, 2)
        XCTAssertEqual(boards[0].count, 81)
        XCTAssertEqual(SdmParser().toBoards(content: "invalid").intoFailure(), true)

        let exported = SdmParser().boardsToSdm(boards: [
            SudokuBoard(uid: 1, initialBoard: boards[0], solvedBoard: "", difficulty: .easy, type: .default9x9),
            SudokuBoard(uid: 2, initialBoard: boards[1], solvedBoard: "", difficulty: .easy, type: .default9x9),
        ])
        XCTAssertEqual(exported.split(separator: "\n").count, 2)
    }

    func testOpenSudokuXmlV1ParserSkipsEditableCells() {
        let xml = """
        <?xml version="1.0" encoding="utf-8"?>
        <opensudoku version="1">
          <game data="530070000600195000098000060800060003400803001700020006060000280000419005000080079" />
        </opensudoku>
        """
        let parser = OpenSudokuParser()
        guard case .success(let boards) = parser.toBoards(content: xml) else {
            XCTFail("Expected OpenSudoku XML import success")
            return
        }
        XCTAssertEqual(boards.count, 1)
        XCTAssertTrue(boards[0].hasPrefix("530070000"))

        // Legacy cells_data version 2 format with editable flag
        let cell = "5|0|0|" // version 2: value|notes|editable|
        let editableCell = "9|0|1|"
        let dataAttr = "version:2 " + String(repeating: cell, count: 80) + editableCell
        let xml2 = """
        <opensudoku version="2">
          <game data="\(dataAttr)" />
        </opensudoku>
        """
        guard case .success(let boards2) = parser.toBoards(content: xml2) else {
            XCTFail("Expected OpenSudoku v2 cells_data import success")
            return
        }
        XCTAssertEqual(boards2[0].count, 81)
        XCTAssertEqual(boards2[0].last, "0") // editable cell must become empty
        XCTAssertEqual(boards2[0].first, "5")

        // Unsupported version rejected
        let badXml = "<opensudoku version=\"99\"><game data=\"530070000600195000098000060800060003400803001700020006060000280000419005000080079\"/></opensudoku>"
        XCTAssertEqual(parser.toBoards(content: badXml), .failure)
    }

    func testGsudokuParserImport() {
        let xml = """
        <onegravitysudoku>
          <sudoku data="53..7....6..195....98....6.8...6...34..8.3..17...2...6.6....28....419..5....8..79" />
        </onegravitysudoku>
        """
        let parser = GsudokuParser()
        guard case .success(let boards) = parser.toBoards(content: xml) else {
            XCTFail("Expected Gsudoku import success")
            return
        }
        XCTAssertEqual(boards.count, 1)
        XCTAssertTrue(boards[0].hasPrefix("530070000"))
    }

    func testOpenSudokuV4JsonParser() {
        let json = """
        {
          "format": "opensudoku",
          "version": 4,
          "folders": [
            {
              "puzzles": [
                {"givens": "530070000600195000098000060800060003400803001700020006060000280000419005000080079"},
                {"givens": "invalid"}
              ]
            }
          ]
        }
        """
        let res = OpenSudokuV4Parser.toBoards(data: Data(json.utf8), compressed: false)
        guard case .success(let boards) = res else {
            XCTFail("Expected OpenSudoku v4 import success")
            return
        }
        XCTAssertEqual(boards.count, 1)
    }

    func testShareLinkInspector() throws {
        let board = SudokuBoard(
            uid: 0,
            initialBoard: "530070000600195000098000060800060003400803001700020006060000280000419005000080079",
            solvedBoard: "",
            difficulty: .easy,
            type: .default9x9
        )
        let uri = try PuzzleShareCodec.encode(board: board)
        let stats = ShareLinkInspector.inspect(uri: uri)
        XCTAssertEqual(stats?.variant, .default9x9)
        XCTAssertFalse(stats?.isKiller ?? true)
        XCTAssertTrue(stats?.hasValidCRC ?? false)
        XCTAssertNil(ShareLinkInspector.inspect(uri: "https://example.com"))
    }
}

private extension FileImportResult {
    func intoFailure() -> Bool {
        if case .failure = self { return true }
        return false
    }
}
