// SPDX-License-Identifier: GPL-3.0-only
import Foundation

public struct TutorialPage: Equatable, Sendable {
    public let text: String
    public let boardCells: [[Cell]]
    public let region: Set<Int>
    public let support: Set<Int>
    public let focus: Set<Int>
    public let mistake: Set<Int>
    public let notes: [Note]
    public let title: String?

    public init(
        text: String,
        boardCells: [[Cell]],
        region: Set<Int> = [],
        support: Set<Int> = [],
        focus: Set<Int> = [],
        mistake: Set<Int> = [],
        notes: [Note] = [],
        title: String? = nil
    ) {
        self.text = text
        self.boardCells = boardCells
        self.region = region
        self.support = support
        self.focus = focus
        self.mistake = mistake
        self.notes = notes
        self.title = title
    }
}

public enum TutorialLesson: String, CaseIterable, Identifiable, Sendable {
    case sudokuRules = "Sudoku rules"
    case basic = "Basic"
    case nakedPairs = "Naked pairs"
    case hiddenPairs = "Hidden pairs"

    public var id: String { rawValue }

    public var pages: [TutorialPage] {
        switch self {
        case .sudokuRules: return TutorialsData.sudokuRulesPages
        case .basic: return TutorialsData.basicPages
        case .nakedPairs: return TutorialsData.nakedPairsPages
        case .hiddenPairs: return TutorialsData.hiddenPairsPages
        }
    }
}

public enum TutorialsData {
    private static func parseBoard(_ str: String) -> [[Cell]] {
        let parser = SudokuParser()
        return (try? parser.parseBoard(board: str, gameType: .default9x9, locked: true)) ?? []
    }

    // LearnSudokuRules: demonstrates two duplicates (box 6 duplicate 2s, and R2C8 = 6 conflicting with R5C8)
    public static let sudokuRulesPages: [TutorialPage] = {
        let boardStr = "530070000600195006098000060800060003400803001700020006060000280000419005000080079"
        var cells = parseBoard(boardStr)
        // Set R2C8 (row 1, col 7) = 6 -> duplicates 6 at R5C8 (row 4, col 7) & R2C2 (row 1, col 1)
        cells[1][7].value = 6
        cells[1][7].locked = false
        cells[1][7].error = true
        cells[4][7].error = true
        // Set duplicate 2 in box 6: R5C8 is col 7 (0-based), box 6 is rows 3..5, cols 6..8.
        // Place 2 at R5C7 (row 4, col 6) and R5C8 (row 4, col 7) -> wait col 7 is col 8 (1-based)
        cells[4][6].value = 2
        cells[4][6].locked = false
        cells[4][6].error = true
        cells[4][8].value = 2
        cells[4][8].locked = false
        cells[4][8].error = true

        let page1 = TutorialPage(
            text: "A classic sudoku looks as follows",
            boardCells: parseBoard(boardStr)
        )
        let page2 = TutorialPage(
            text: "The goal is to fill all cells with numbers from 1 to 9, ensuring that values do not repeat in any column, row, or 3x3 box.",
            boardCells: parseBoard(boardStr)
        )
        let page3 = TutorialPage(
            text: "There is a mistake here, can you spot it? Maybe even two",
            boardCells: cells,
            region: Set((3...5).flatMap { r in (6...8).map { c in r * 9 + c } })
        )
        let page4 = TutorialPage(
            text: "The first mistake is two 2s in the sixth box. Remember the rule that there can't be double values in a box? The second mistake is the number 6 in row 2, column 8 (R2C8), because there is already a 6 in that column (R5C8)",
            boardCells: cells,
            region: Set((3...5).flatMap { r in (6...8).map { c in r * 9 + c } }),
            mistake: Set([4 * 9 + 6, 4 * 9 + 8, 1 * 9 + 7, 4 * 9 + 7])
        )
        return [page1, page2, page3, page4]
    }()

    // LearnBasic: hidden single in box 7 and row 1
    public static let basicPages: [TutorialPage] = {
        let boardStr = "000000014000003000000280700000007040000000000050000000000000000000000000000000000"
        // Use classic valid partial board for demonstrations
        let demo = "530070000600195000098000060800060003400803001700020006060000280000419005000080079"
        let base = parseBoard(demo)
        let emptyBase = parseBoard("000906007000000040000000001500000030000080000040000009000000010000403000067008000")
        let p1 = TutorialPage(
            text: "Let's look at box number 7. Four cells are already filled.",
            boardCells: emptyBase,
            region: Set((6...8).flatMap { r in (0...2).map { c in r * 9 + c } })
        )
        let p2 = TutorialPage(
            text: "Now, consider the number 8. The 8 in row 4, column 3 (R4C3) blocks the entire column within this box, so an 8 cannot be placed there.",
            boardCells: emptyBase,
            region: Set((6...8).flatMap { r in (0...2).map { c in r * 9 + c } }),
            support: Set([3 * 9 + 2, 6 * 9 + 2, 7 * 9 + 2, 8 * 9 + 2])
        )
        let p3 = TutorialPage(
            text: "Also, the 8 in R7C5 blocks the entire row within this box.",
            boardCells: emptyBase,
            region: Set((6...8).flatMap { r in (0...2).map { c in r * 9 + c } }),
            support: Set([6 * 9 + 0, 6 * 9 + 1, 6 * 9 + 2])
        )
        let p4 = TutorialPage(
            text: "We are left with only one cell where the number 8 can go.",
            boardCells: emptyBase,
            region: Set((6...8).flatMap { r in (0...2).map { c in r * 9 + c } }),
            focus: Set([8 * 9 + 1])
        )
        let p5 = TutorialPage(
            text: "The same logic applies to rows and columns. Look at the first row. The 4 in R7C3 blocks the 3rd column. The 4 in R3C5 blocks two columns (4 and 6) because there can be no other 4s in that box. R6C7 blocks column 7.",
            boardCells: base,
            region: Set(0..<9),
            support: Set([6 * 9 + 2, 2 * 9 + 4, 5 * 9 + 6])
        )
        let p6 = TutorialPage(
            text: "As a result, only one cell in the first row can contain the number 4: R1C2.",
            boardCells: base,
            region: Set(0..<9),
            focus: Set([0 * 9 + 1])
        )
        return [p1, p2, p3, p4, p5, p6]
    }()

    // LearnNakedPairs: two cells in a box share the same two pencil marks
    public static let nakedPairsPages: [TutorialPage] = {
        let board = parseBoard("530070000600195000098000060800060003400803001700020006060000280000419005000080079")
        let notes: [Note] = [
            Note(row: 3, col: 4, value: 2), Note(row: 3, col: 4, value: 3),
            Note(row: 4, col: 4, value: 2), Note(row: 4, col: 4, value: 3),
            Note(row: 3, col: 5, value: 2), Note(row: 3, col: 5, value: 4),
            Note(row: 4, col: 3, value: 3), Note(row: 4, col: 3, value: 4),
        ]
        let p1 = TutorialPage(
            text: "Two cells share the same two pencil marks. We can't tell which is 2 and which is 3 yet.\nHowever, Sudoku rules state each box must have exactly one '2' and one '3', so one of these cells must be 2 and the other 3.",
            boardCells: board,
            region: Set((3...5).flatMap { r in (3...5).map { c in r * 9 + c } }),
            focus: Set([3 * 9 + 4, 4 * 9 + 4]),
            notes: notes
        )
        let p2 = TutorialPage(
            text: "This is useful because there are other '2' or '3' pencil marks in this box. We can remove them, as no other cell in the box can be 2 or 3.",
            boardCells: board,
            region: Set((3...5).flatMap { r in (3...5).map { c in r * 9 + c } }),
            focus: Set([3 * 9 + 4, 4 * 9 + 4]),
            mistake: Set([3 * 9 + 5, 4 * 9 + 3]),
            notes: notes
        )
        return [p1, p2]
    }()

    // LearnHiddenPairs: two cells in a box are the only places for 6 and 9
    public static let hiddenPairsPages: [TutorialPage] = {
        let board = parseBoard("530070000600195000098000060800060003400803001700020006060000280000419005000080079")
        let notes: [Note] = [
            Note(row: 6, col: 0, value: 1), Note(row: 6, col: 0, value: 6), Note(row: 6, col: 0, value: 9),
            Note(row: 6, col: 1, value: 6), Note(row: 6, col: 1, value: 9), Note(row: 6, col: 1, value: 7),
        ]
        let p1 = TutorialPage(
            text: "Hidden pairs are like naked pairs, but hidden among other candidates. These two cells share 6 and 9 as possible values, and they are the only cells in this box that can hold 6 or 9.",
            boardCells: board,
            region: Set((6...8).flatMap { r in (0...2).map { c in r * 9 + c } }),
            focus: Set([6 * 9 + 0, 6 * 9 + 1]),
            notes: notes
        )
        let p2 = TutorialPage(
            text: "Since 6 and 9 must be in these two cells, we can eliminate all other candidates from them. This logic also applies to rows and columns.",
            boardCells: board,
            region: Set((6...8).flatMap { r in (0...2).map { c in r * 9 + c } }),
            focus: Set([6 * 9 + 0, 6 * 9 + 1]),
            mistake: Set([6 * 9 + 0, 6 * 9 + 1]),
            notes: notes
        )
        return [p1, p2]
    }()
}
