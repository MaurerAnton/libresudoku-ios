// SPDX-License-Identifier: GPL-3.0-only
import Foundation

public struct BoardCellLayout: Equatable, Sendable {
    public let row: Int
    public let col: Int
    public let index: Int
    public let x: Double
    public let y: Double
    public let width: Double
    public let height: Double
    public let centerX: Double
    public let centerY: Double
    public let isSectionTop: Bool
    public let isSectionLeft: Bool
    public let isSectionBottom: Bool
    public let isSectionRight: Bool

    public init(
        row: Int,
        col: Int,
        index: Int,
        x: Double,
        y: Double,
        width: Double,
        height: Double,
        isSectionTop: Bool,
        isSectionLeft: Bool,
        isSectionBottom: Bool,
        isSectionRight: Bool
    ) {
        self.row = row
        self.col = col
        self.index = index
        self.x = x
        self.y = y
        self.width = width
        self.height = height
        self.centerX = x + width / 2.0
        self.centerY = y + height / 2.0
        self.isSectionTop = isSectionTop
        self.isSectionLeft = isSectionLeft
        self.isSectionBottom = isSectionBottom
        self.isSectionRight = isSectionRight
    }
}

public struct BoardGeometryMetrics: Equatable, Sendable {
    public let size: Int
    public let sectionHeight: Int
    public let sectionWidth: Int
    public let sideLength: Double
    public let cellSide: Double
    public let thinLineWidth: Double
    public let thickLineWidth: Double
    public let digitFontSize: Double
    public let noteFontSize: Double
    public let cageSumFontSize: Double
    public let isoPortraitBoardWidthRatio: Double

    public init(
        type: GameType,
        containerWidth: Double,
        containerHeight: Double,
        fontSizePreference: Int = 0
    ) {
        let n = max(1, type.size)
        let sh = max(1, type.sectionHeight)
        let sw = max(1, type.sectionWidth)
        self.size = n
        self.sectionHeight = sh
        self.sectionWidth = sw
        let wide = containerWidth >= 560 && containerWidth >= containerHeight * 0.85
        let side: Double
        if wide {
            side = min(containerWidth * 0.54, containerWidth - 288.0, containerHeight, 620.0)
        } else {
            let width = min(containerWidth, 580.0)
            let panelSpace: Double = n == 12 ? 216.0 : 184.0
            side = min(width, max(containerHeight * 0.46, containerHeight - panelSpace))
        }
        let clampedSide = max(180.0, side)
        let cell = clampedSide / Double(n)
        self.sideLength = clampedSide
        self.cellSide = cell
        self.thinLineWidth = max(0.75, cell * 0.03)
        self.thickLineWidth = max(1.75, cell * 0.075)
        let factor: Double
        switch fontSizePreference {
        case 1: factor = 0.46
        case 2: factor = 0.56
        case 3: factor = 0.68
        default: factor = n <= 6 ? 0.62 : (n <= 9 ? 0.52 : 0.42)
        }
        self.digitFontSize = cell * factor
        let noteCols = n <= 6 ? 2.0 : (n <= 9 ? 3.0 : 4.0)
        let noteRows = 3.0
        self.noteFontSize = min(cell / noteCols, cell / noteRows) * 0.78
        self.cageSumFontSize = cell * 0.28
        self.isoPortraitBoardWidthRatio = wide ? 0.54 : 1.0
    }

    public func cellLayouts() -> [BoardCellLayout] {
        var result = [BoardCellLayout]()
        result.reserveCapacity(size * size)
        for r in 0..<size {
            for c in 0..<size {
                let isSecTop = r % sectionHeight == 0
                let isSecLeft = c % sectionWidth == 0
                let isSecBottom = (r + 1) % sectionHeight == 0 || r == size - 1
                let isSecRight = (c + 1) % sectionWidth == 0 || c == size - 1
                result.append(
                    BoardCellLayout(
                        row: r,
                        col: c,
                        index: r * size + c,
                        x: Double(c) * cellSide,
                        y: Double(r) * cellSide,
                        width: cellSide,
                        height: cellSide,
                        isSectionTop: isSecTop,
                        isSectionLeft: isSecLeft,
                        isSectionBottom: isSecBottom,
                        isSectionRight: isSecRight
                    )
                )
            }
        }
        return result
    }

    public func cellIndex(atX x: Double, y: Double) -> Int? {
        guard x >= 0, y >= 0, x < sideLength, y < sideLength, cellSide > 0 else { return nil }
        let col = min(size - 1, max(0, Int(x / cellSide)))
        let row = min(size - 1, max(0, Int(y / cellSide)))
        return row * size + col
    }

    public func noteSlotCenter(cellIndex: Int, value: Int) -> (x: Double, y: Double, fontSize: Double)? {
        guard cellIndex >= 0, cellIndex < size * size, value >= 1, value <= size else { return nil }
        let row = cellIndex / size
        let col = cellIndex % size
        let noteCols = size <= 6 ? 2 : (size <= 9 ? 3 : 4)
        let noteRows = 3
        let colIdx = (value - 1) % noteCols
        let rowIdx = (value - 1) / noteCols
        guard rowIdx < noteRows else { return nil }
        let inset = cellSide * 0.06
        let stepW = (cellSide - 2.0 * inset) / Double(noteCols)
        let stepH = (cellSide - 2.0 * inset) / Double(noteRows)
        let cx = Double(col) * cellSide + inset + (Double(colIdx) + 0.5) * stepW
        let cy = Double(row) * cellSide + inset + (Double(rowIdx) + 0.5) * stepH
        return (cx, cy, min(stepW, stepH) * 0.78)
    }

    public func cageEdgeSegments(for cage: Cage, totalSize: Int = 0) -> [((Double, Double), (Double, Double))] {
        let n = totalSize > 0 ? totalSize : size
        guard n > 0 else { return [] }
        let cellSet = Set(cage.cells.map { $0.row * n + $0.col })
        let inset = cellSide * 0.09
        var segments = [((Double, Double), (Double, Double))]()
        for cell in cage.cells {
            let x = Double(cell.col) * cellSide + inset
            let y = Double(cell.row) * cellSide + inset
            let w = cellSide - inset * 2.0
            let h = cellSide - inset * 2.0
            let idx = cell.row * n + cell.col
            if cell.row == 0 || !cellSet.contains(idx - n) {
                segments.append(((x, y), (x + w, y)))
            }
            if cell.row == n - 1 || !cellSet.contains(idx + n) {
                segments.append(((x, y + h), (x + w, y + h)))
            }
            if cell.col == 0 || !cellSet.contains(idx - 1) {
                segments.append(((x, y), (x, y + h)))
            }
            if cell.col == n - 1 || !cellSet.contains(idx + 1) {
                segments.append(((x + w, y), (x + w, y + h)))
            }
        }
        return segments
    }
}

public enum BoardAccessibility {
    public static func cellLabel(
        cell: Cell,
        boardSize: Int,
        notes: [Note],
        isSelected: Bool,
        isLocked: Bool
    ) -> String {
        let pos = "Row \(cell.row + 1), Column \(cell.col + 1)"
        var parts = [pos]
        if cell.value != 0 {
            let digitStr = String(cell.value, radix: 16).uppercased()
            parts.append(isLocked || cell.locked ? "given \(digitStr)" : "value \(digitStr)")
        } else {
            parts.append("empty")
            let cellNotes = notes.filter { $0.row == cell.row && $0.col == cell.col }.map(\.value).sorted()
            if !cellNotes.isEmpty {
                let noteStr = cellNotes.map { String($0, radix: 16).uppercased() }.joined(separator: ", ")
                parts.append("notes \(noteStr)")
            }
        }
        if cell.error && !isLocked {
            parts.append("error")
        }
        if isSelected {
            parts.append("selected")
        }
        return parts.joined(separator: ", ")
    }

    public static func boardSummary(
        board: [[Cell]],
        gameType: GameType,
        gameStatus: GameStatus,
        timeText: String
    ) -> String {
        let filled = board.flatMap { $0 }.filter { $0.value != 0 }.count
        let total = max(1, board.count * board.count)
        return "\(gameType.displayName) board, \(gameStatus.message), \(filled) of \(total) cells filled, time \(timeText)"
    }
}
