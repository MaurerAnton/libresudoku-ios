// SPDX-License-Identifier: GPL-3.0-only
import Foundation

public struct BoardParseException: Error, LocalizedError, CustomStringConvertible, Equatable {
    public let message: String

    public init(_ message: String) {
        self.message = message
    }

    public var errorDescription: String? { message }
    public var description: String { "BoardParseException: \(message)" }
}

public final class SudokuParser {
    private let radix = 13

    public static let emptySeparators: Set<Character> = ["0", ".", "-", "_"]

    public init() {}

    public func parseBoard(
        board: String,
        gameType: GameType,
        locked: Bool = false,
        emptySeparator: Character? = nil
    ) throws -> [[Cell]] {
        let size = gameType.size
        let chars = Array(board)
        guard chars.count == size * size else {
            throw BoardParseException("Expected \(size * size) cells, got \(chars.count)")
        }
        let separators = emptySeparator.map { Set([$0]) } ?? SudokuParser.emptySeparators
        var result = [[Cell]]()
        result.reserveCapacity(size)
        for row in 0..<size {
            var rowCells = [Cell]()
            rowCells.reserveCapacity(size)
            for col in 0..<size {
                let index = row * size + col
                let ch = chars[index]
                let value: Int
                if separators.contains(ch) {
                    value = 0
                } else {
                    guard let parsed = parseRadixDigit(ch, radix: size + 1) else {
                        throw BoardParseException("Invalid digit at index \(index) for \(gameType)")
                    }
                    value = parsed
                }
                rowCells.append(Cell(row, col, value: value, locked: locked))
            }
            result.append(rowCells)
        }
        return result
    }

    public func boardToString(boardList: [[Cell]], emptySeparator: Character = "0") -> String {
        var out = ""
        out.reserveCapacity(boardList.count * boardList.count)
        for row in boardList {
            for cell in row {
                if cell.value <= 9 {
                    if cell.value != 0 {
                        out.append(String(cell.value))
                    } else {
                        out.append(emptySeparator)
                    }
                } else {
                    out.append(encodeRadix(cell.value, radix: radix))
                }
            }
        }
        return out
    }

    public func boardToString(board: [Int], emptySeparator: Character = "0") -> String {
        var out = ""
        out.reserveCapacity(board.count)
        for value in board {
            if value != 0 {
                out.append(encodeRadix(value, radix: radix))
            } else {
                out.append(emptySeparator)
            }
        }
        return out
    }

    public func parseNotes(_ notesString: String) -> [Note] {
        guard !notesString.isEmpty else { return [] }
        var notes = [Note]()
        let chars = Array(notesString)
        var i = 0
        while i < chars.count {
            guard let semiOffset = chars[i...].firstIndex(of: ";") else { break }
            let segment = chars[i..<semiOffset]
            if segment.count >= 5 {
                let segStart = segment.startIndex
                if let row = parseRadixDigit(segment[segStart], radix: radix),
                   let col = parseRadixDigit(segment[segStart + 2], radix: radix),
                   let value = parseRadixDigit(segment[segStart + 4], radix: radix) {
                    notes.append(Note(row: row, col: col, value: value))
                }
            }
            i = semiOffsetsAdvance(semiOffset: semiOffset, current: i)
        }
        return notes
    }

    public func notesToString(_ notes: [Note]) -> String {
        var out = ""
        for note in notes {
            out.append(encodeRadix(note.row, radix: radix))
            out.append(",")
            out.append(encodeRadix(note.col, radix: radix))
            out.append(",")
            out.append(encodeRadix(note.value, radix: radix))
            out.append(";")
        }
        return out
    }

    public func killerSudokuCagesToString(_ cages: [Cage]) -> String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        guard let data = try? encoder.encode(cages),
              let string = String(data: data, encoding: .utf8) else {
            return "[]"
        }
        return string
    }

    public func parseKillerSudokuCages(_ cagesString: String) -> [Cage] {
        guard let data = cagesString.data(using: .utf8) else { return [] }
        let decoder = JSONDecoder()
        guard let cages = try? decoder.decode([Cage].self, from: data) else {
            return []
        }
        return cages
    }

    private func semiOffsetsAdvance(semiOffset: Int, current: Int) -> Int {
        semiOffset + 1
    }

    private func parseRadixDigit(_ char: Character, radix: Int) -> Int? {
        guard let ascii = char.asciiValue else { return nil }
        let value: Int
        if ascii >= 48 && ascii <= 57 {
            value = Int(ascii - 48)
        } else if ascii >= 65 && ascii <= 90 {
            value = Int(ascii - 65) + 10
        } else if ascii >= 97 && ascii <= 122 {
            value = Int(ascii - 97) + 10
        } else {
            return nil
        }
        return value < radix ? value : nil
    }

    private func encodeRadix(_ value: Int, radix: Int) -> String {
        guard value >= radix else { return String(value) }
        let digits = "0123456789abc"
        let chars = Array(digits)
        var v = value
        var res = ""
        while v > 0 {
            res.append(chars[v % radix])
            v /= radix
        }
        return String(res.reversed())
    }
}

public final class SudokuUtils {
    public init() {}

    public func getBoxRowRange(cell: Cell, sectionHeight: Int) -> Range<Int> {
        let start = cell.row - cell.row % sectionHeight
        return start..<(start + sectionHeight)
    }

    public func getBoxColRange(cell: Cell, sectionWidth: Int) -> Range<Int> {
        let start = cell.col - cell.col % sectionWidth
        return start..<(start + sectionWidth)
    }

    public func getCandidates(board: [[Cell]], cell: Cell, type: GameType) -> [Int] {
        var candidates = Set(1...max(1, type.size))
        if type == .unspecified { return [] }
        let rowRange = getBoxRowRange(cell: cell, sectionHeight: type.sectionHeight)
        let colRange = getBoxColRange(cell: cell, sectionWidth: type.sectionWidth)
        for i in rowRange {
            for j in colRange {
                let value = board[i][j].value
                if value != 0 && (i != cell.row || j != cell.col) {
                    candidates.remove(value)
                }
            }
        }
        for i in 0..<type.size {
            let colVal = board[i][cell.col].value
            if colVal != 0 && i != cell.row {
                candidates.remove(colVal)
            }
            let rowVal = board[cell.row][i].value
            if rowVal != 0 && i != cell.col {
                candidates.remove(rowVal)
            }
        }
        return candidates.sorted()
    }

    public func isValidCellDynamic(board: [[Cell]], cell: Cell, type: GameType) -> Bool {
        if cell.value == 0 || type == .unspecified { return true }
        let rowRange = getBoxRowRange(cell: cell, sectionHeight: type.sectionHeight)
        let colRange = getBoxColRange(cell: cell, sectionWidth: type.sectionWidth)
        for i in rowRange {
            for j in colRange {
                if board[i][j].value != 0 &&
                    board[i][j].value == cell.value &&
                    (i != cell.row || j != cell.col) {
                    return false
                }
            }
        }
        for i in 0..<type.size {
            if (board[i][cell.col].value == cell.value && i != cell.row) ||
                (board[cell.row][i].value == cell.value && i != cell.col) {
                return false
            }
        }
        return true
    }

    public func countNumberInBoard(board: [[Cell]], number: Int) -> Int {
        var count = 0
        for row in board {
            for cell in row where cell.value == number {
                count += 1
            }
        }
        return count
    }

    public func computeNotes(board: [[Cell]], type: GameType) -> [Note] {
        guard type != .unspecified else { return [] }
        var notes = [Note]()
        for row in board {
            for cell in row where cell.value == 0 {
                for candidate in getCandidates(board: board, cell: cell, type: type) {
                    notes.append(Note(row: cell.row, col: cell.col, value: candidate))
                }
            }
        }
        return notes
    }

    public func autoEraseNotes(
        board: [[Cell]],
        notes: [Note],
        cell: Cell,
        type: GameType
    ) -> [Note] {
        guard cell.value != 0, type != .unspecified else { return notes }
        var newNotes = Set(notes)
        let rowRange = getBoxRowRange(cell: cell, sectionHeight: type.sectionHeight)
        let colRange = getBoxColRange(cell: cell, sectionWidth: type.sectionWidth)
        for i in rowRange {
            for j in colRange where board[i][j].value == 0 {
                newNotes.remove(Note(row: i, col: j, value: cell.value))
            }
        }
        for i in 0..<type.size {
            if board[i][cell.col].value == 0 {
                newNotes.remove(Note(row: i, col: cell.col, value: cell.value))
            }
            if board[cell.row][i].value == 0 {
                newNotes.remove(Note(row: cell.row, col: i, value: cell.value))
            }
        }
        return Array(newNotes)
    }
}

public struct GameState: Equatable, Sendable {
    public let board: [[Cell]]
    public let notes: [Note]

    public init(board: [[Cell]], notes: [Note]) {
        self.board = board
        self.notes = notes
    }
}

public final class UndoRedoManager {
    private let initialState: GameState
    private var states: [GameState]
    private var currentState: Int

    public init(initialState: GameState) {
        self.initialState = initialState
        self.states = [initialState]
        self.currentState = 0
    }

    public func addState(_ gameState: GameState) {
        if currentState >= 0 && currentState < states.count && gameState == states[currentState] {
            return
        }
        if currentState < states.count - 1 {
            states = Array(states[0...(currentState)])
        }
        states.append(gameState)
        currentState = states.count - 1
    }

    public func undo() -> GameState {
        if canUndo {
            currentState -= 1
            return states[currentState]
        }
        return initialState
    }

    public func redo() -> GameState? {
        if canRedo {
            currentState += 1
            return states[currentState]
        }
        return nil
    }

    public var canRedo: Bool {
        currentState < states.count - 1
    }

    public var canUndo: Bool {
        currentState > 0 && !states.isEmpty
    }

    public func count() -> Int {
        states.count
    }

    public func clear() {
        states.removeAll()
        currentState = 0
    }
}

public extension Int64 {
    func formattedDurationString() -> String {
        let totalSeconds = Swift.max(Int64(0), self)
        let hours = totalSeconds / 3600
        let minutes = (totalSeconds % 3600) / 60
        let seconds = totalSeconds % 60
        if hours > 0 {
            return String(format: "%02d:%02d:%02d", hours, minutes, seconds)
        } else {
            return String(format: "%02d:%02d", minutes, seconds)
        }
    }
}

public extension TimeInterval {
    func formattedDurationString() -> String {
        Int64(Swift.max(0, self)).formattedDurationString()
    }
}
