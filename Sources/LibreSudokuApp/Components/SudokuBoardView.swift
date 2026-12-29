// SPDX-License-Identifier: GPL-3.0-only
import SwiftUI
import LibreSudokuCore

public struct SudokuBoardView: View {
    public let board: [[Cell]]
    public let gameType: GameType
    public let notes: [Note]
    public let cages: [Cage]
    public let selectedCell: Cell
    public let selectedDigit: Int
    public let settings: GameSettings
    public let theme: AppThemeColors
    public let highlightIdentical: Bool
    public let monetBoardAccent: Bool
    public let crossHighlight: Bool
    public let hintBoard: BoardHint?
    public let showSolution: Bool
    public let solvedBoard: [[Cell]]
    public let locked: Bool

    public var onCellTap: ((Int, Int, Bool) -> Void)?

    @State private var lastLongPressTime: Date?
    @State private var dragStartDate: Date?
    @State private var didLongFire = false

    public init(
        board: [[Cell]],
        gameType: GameType,
        notes: [Note] = [],
        cages: [Cage] = [],
        selectedCell: Cell = Cell(-1, -1),
        selectedDigit: Int = 0,
        settings: GameSettings = GameSettings(),
        theme: AppThemeColors,
        highlightIdentical: Bool = true,
        monetBoardAccent: Bool = true,
        crossHighlight: Bool = false,
        hintBoard: BoardHint? = nil,
        showSolution: Bool = false,
        solvedBoard: [[Cell]] = [],
        locked: Bool = false,
        onCellTap: ((Int, Int, Bool) -> Void)? = nil
    ) {
        self.board = board
        self.gameType = gameType
        self.notes = notes
        self.cages = cages
        self.selectedCell = selectedCell
        self.selectedDigit = selectedDigit
        self.settings = settings
        self.theme = theme
        self.highlightIdentical = highlightIdentical
        self.monetBoardAccent = monetBoardAccent
        self.crossHighlight = crossHighlight
        self.hintBoard = hintBoard
        self.showSolution = showSolution
        self.solvedBoard = solvedBoard
        self.locked = locked
        self.onCellTap = onCellTap
    }

    private var boardSize: Int {
        max(1, board.count)
    }

    private var displayBoard: [[Cell]] {
        if showSolution && !solvedBoard.isEmpty {
            return solvedBoard
        }
        return board
    }

    private var activeValue: Int {
        if selectedCell.row >= 0 && selectedCell.col >= 0 &&
            selectedCell.row < displayBoard.count && selectedCell.col < displayBoard[selectedCell.row].count {
            let v = displayBoard[selectedCell.row][selectedCell.col].value
            if v != 0 { return v }
        }
        return max(0, selectedDigit)
    }

    public var body: some View {
        GeometryReader { geo in
            let side = min(geo.size.width, geo.size.height)
            let cellSide = side / CGFloat(boardSize)
            let columns = gameType.sectionWidth
            let rows = gameType.sectionHeight

            ZStack {
                Canvas { context, size in
                    drawBoard(
                        context: &context,
                        size: size,
                        cellSide: cellSide,
                        columns: columns,
                        rows: rows
                    )
                }
                .background(theme.scheme.surface)
                .clipShape(RoundedRectangle(cornerRadius: 8))
                .frame(width: side, height: side)
                .contentShape(Rectangle())
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { value in
                            if dragStartDate == nil {
                                dragStartDate = Date()
                                didLongFire = false
                            }
                            if !didLongFire, let start = dragStartDate,
                               Date().timeIntervalSince(start) > 0.45 {
                                didLongFire = true
                                handleTap(at: value.startLocation, side: side, cellSide: cellSide, longTap: true)
                            }
                        }
                        .onEnded { value in
                            dragStartDate = nil
                            if !didLongFire {
                                handleTap(at: value.location, side: side, cellSide: cellSide, longTap: false)
                            }
                        }
                )
                .accessibilityIdentifier("board")
            }
            .frame(width: side, height: side)
        }
        .aspectRatio(1, contentMode: .fit)
    }

    private func handleTap(at location: CGPoint, side: CGFloat, cellSide: CGFloat, longTap: Bool) {
        guard side > 0, boardSize > 0 else { return }
        let col = max(0, min(boardSize - 1, Int(location.x / cellSide)))
        let row = max(0, min(boardSize - 1, Int(location.y / cellSide)))
        onCellTap?(row, col, longTap)
    }

    private func drawBoard(
        context: inout GraphicsContext,
        size: CGSize,
        cellSide: CGFloat,
        columns: Int,
        rows: Int
    ) {
        let n = boardSize
        let scheme = theme.scheme
        let fontSizeFactor: CGFloat
        switch settings.fontSize {
        case 1: fontSizeFactor = 0.46
        case 2: fontSizeFactor = 0.56
        case 3: fontSizeFactor = 0.68
        default: fontSizeFactor = n <= 6 ? 0.62 : (n <= 9 ? 0.52 : 0.42)
        }
        let digitFontSize = cellSide * fontSizeFactor

        // 1. Cell background highlights
        for r in 0..<n {
            for c in 0..<n {
                let rect = CGRect(x: CGFloat(c) * cellSide, y: CGFloat(r) * cellSide, width: cellSide, height: cellSide)
                var bgColor: Color = monetBoardAccent && !scheme.isDark
                    ? scheme.surface.blend(with: scheme.primaryContainer, fraction: 0.08)
                    : scheme.surface
                let cell = displayBoard[r][c]
                let isSelected = selectedCell.row == r && selectedCell.col == c
                let isCross = crossHighlight && selectedCell.row >= 0 && (r == selectedCell.row || c == selectedCell.col)
                let isIdentical = highlightIdentical && activeValue > 0 && cell.value == activeValue && !isSelected

                if isCross {
                    bgColor = bgColor.blend(with: scheme.primary, fraction: 0.10)
                }
                if isIdentical {
                    bgColor = bgColor.blend(with: scheme.primary, fraction: 0.22)
                }
                if cell.error && !locked {
                    bgColor = bgColor.blend(with: theme.errorColor, fraction: 0.25)
                }
                if isSelected {
                    bgColor = bgColor.blend(with: scheme.primary, fraction: 0.30)
                }
                context.fill(Path(rect), with: .color(bgColor))

                // Hint overlays
                if let hint = hintBoard {
                    let idx = r * n + c
                    if hint.region.contains(idx) {
                        context.fill(Path(rect), with: .color(scheme.primary.opacity(0.09)))
                    }
                    if hint.support.contains(idx) {
                        let inset = cellSide * 0.06
                        let rRect = rect.insetBy(dx: inset, dy: inset)
                        context.fill(Path(roundedRect: rRect, cornerRadius: cellSide * 0.18), with: .color(scheme.primary.opacity(0.18)))
                    }
                    if hint.focus.contains(idx) {
                        let inset = cellSide * 0.06
                        let rRect = rect.insetBy(dx: inset, dy: inset)
                        context.stroke(
                            Path(roundedRect: rRect, cornerRadius: cellSide * 0.18),
                            with: .color(scheme.primary),
                            lineWidth: 2.0
                        )
                    }
                    if hint.mistake == idx {
                        let inset = cellSide * 0.06
                        let rRect = rect.insetBy(dx: inset, dy: inset)
                        context.fill(Path(roundedRect: rRect, cornerRadius: cellSide * 0.18), with: .color(theme.errorColor.opacity(0.14)))
                        context.stroke(
                            Path(roundedRect: rRect, cornerRadius: cellSide * 0.18),
                            with: .color(theme.errorColor),
                            lineWidth: 2.0
                        )
                    }
                    if hint.blocked.contains(idx) {
                        let cx = rect.midX
                        let cy = rect.midY
                        let rad = cellSide * 0.12
                        var xPath = Path()
                        xPath.move(to: CGPoint(x: cx - rad, y: cy - rad))
                        xPath.addLine(to: CGPoint(x: cx + rad, y: cy + rad))
                        xPath.move(to: CGPoint(x: cx + rad, y: cy - rad))
                        xPath.addLine(to: CGPoint(x: cx - rad, y: cy + rad))
                        context.stroke(xPath, with: .color(scheme.onSurfaceVariant.opacity(0.65)), lineWidth: 1.6)
                    }
                }
            }
        }

        // 2. Killer cage dashed borders and sum labels
        if !cages.isEmpty {
            drawCages(context: &context, cellSide: cellSide, n: n)
        }

        // 3. Grid lines (thin cell lines + thick section lines)
        let thinWidth: CGFloat = max(0.75, cellSide * 0.03)
        let thickWidth: CGFloat = max(1.75, cellSide * 0.075)

        for i in 0...n {
            let pos = CGFloat(i) * cellSide
            let isSectionRow = (i % rows == 0) || (i == n)
            let isSectionCol = (i % columns == 0) || (i == n)

            // Horizontal
            var hPath = Path()
            hPath.move(to: CGPoint(x: 0, y: pos))
            hPath.addLine(to: CGPoint(x: CGFloat(n) * cellSide, y: pos))
            let hIsThick = (i % rows == 0) || i == n
            context.stroke(
                hPath,
                with: .color(hIsThick ? theme.thickLineColor : theme.thinLineColor),
                lineWidth: hIsThick ? thickWidth : thinWidth
            )

            // Vertical
            var vPath = Path()
            vPath.move(to: CGPoint(x: pos, y: 0))
            vPath.addLine(to: CGPoint(x: pos, y: CGFloat(n) * cellSide))
            let vIsThick = (i % columns == 0) || i == n
            context.stroke(
                vPath,
                with: .color(vIsThick ? theme.thickLineColor : theme.thinLineColor),
                lineWidth: vIsThick ? thickWidth : thinWidth
            )
            _ = isSectionRow
            _ = isSectionCol
        }

        // 4. Digits, notes, and hint candidate markers
        let noteCols = n <= 6 ? 2 : (n <= 9 ? 3 : 4)
        let noteRows = n <= 6 ? 3 : (n <= 9 ? 3 : 3)

        for r in 0..<n {
            for c in 0..<n {
                let cell = displayBoard[r][c]
                let rect = CGRect(x: CGFloat(c) * cellSide, y: CGFloat(r) * cellSide, width: cellSide, height: cellSide)
                let idx = r * n + c

                if cell.value != 0 {
                    let color: Color
                    if cell.error && !locked {
                        color = theme.errorColor
                    } else if cell.locked || locked {
                        color = theme.altForegroundColor
                    } else if monetBoardAccent {
                        color = theme.foregroundColor
                    } else {
                        color = scheme.onSurface
                    }
                    let text = Text(String(cell.value, radix: 16).uppercased())
                        .font(.system(size: digitFontSize, weight: cell.locked || locked ? .semibold : .regular, design: .rounded))
                        .foregroundColor(color)
                    let resolved = context.resolve(text)
                    let textSize = resolved.measure(in: size)
                    let origin = CGPoint(
                        x: rect.midX - textSize.width / 2,
                        y: rect.midY - textSize.height / 2
                    )
                    context.draw(resolved, at: origin, anchor: .topLeading)

                    // Hint overlay markers on filled cells (e.g. hypothetical forcing placements / primary)
                    if let hint = hintBoard {
                        if let p = hint.placement, p.cell == idx {
                            context.fill(
                                Path(ellipseIn: rect.insetBy(dx: cellSide * 0.14, dy: cellSide * 0.14)),
                                with: .color(scheme.primary.opacity(0.28))
                            )
                            if p.value != cell.value && hint.hypothetical {
                                let forcedText = Text(String(p.value, radix: 16).uppercased())
                                    .font(.system(size: digitFontSize, weight: .bold, design: .rounded))
                                    .foregroundColor(scheme.primary)
                                context.draw(forcedText, at: CGPoint(x: rect.midX, y: rect.midY), anchor: .center)
                            }
                        }
                        if hint.primary.contains(Candidate(idx, cell.value)) ||
                            hint.secondary.contains(Candidate(idx, cell.value)) {
                            let strokeColor = hint.primary.contains(Candidate(idx, cell.value))
                                ? scheme.primary
                                : scheme.secondary
                            let circle = Path(ellipseIn: rect.insetBy(dx: cellSide * 0.12, dy: cellSide * 0.12))
                            context.stroke(circle, with: .color(strokeColor), lineWidth: 2.0)
                        }
                    }
                } else if !locked && !showSolution {
                    // Notes
                    let cellNotes = notes.filter { $0.row == r && $0.col == c }.map(\.value)
                    if !cellNotes.isEmpty && settings.showNotesInternal {
                        let topPad = !cages.isEmpty && cellHasCageStart(idx, n: n) ? cellSide * 0.18 : cellSide * 0.04
                        let inset = cellSide * 0.06
                        let availH = cellSide - topPad - inset
                        let stepW = (cellSide - 2 * inset) / CGFloat(noteCols)
                        let stepH = availH / CGFloat(noteRows)
                        let noteFont = min(stepW, stepH) * 0.78
                        for v in cellNotes {
                            let colIdx = (v - 1) % noteCols
                            let rowIdx = (v - 1) / noteCols
                            if rowIdx >= noteRows { continue }
                            let nx = rect.minX + inset + (CGFloat(colIdx) + 0.5) * stepW
                            let ny = rect.minY + topPad + (CGFloat(rowIdx) + 0.5) * stepH
                            let noteText = Text(String(v, radix: 16).uppercased())
                                .font(.system(size: noteFont, weight: .medium, design: .rounded))
                                .foregroundColor(theme.notesColor)
                            context.draw(noteText, at: CGPoint(x: nx, y: ny), anchor: .center)
                        }
                    }
                    // Hint candidates highlighted on empty cells
                    if let hint = hintBoard {
                        for cand in hint.primary where cand.cell == idx {
                            let inset = cellSide * 0.10
                            let topPad = !cages.isEmpty && cellHasCageStart(idx, n: n) ? cellSide * 0.18 : 0
                            let stepW = (cellSide - 2 * inset) / CGFloat(noteCols)
                            let stepH = (cellSide - 2 * inset - topPad) / CGFloat(noteRows)
                            let colIdx = (cand.value - 1) % noteCols
                            let rowIdx = (cand.value - 1) / noteCols
                            if rowIdx >= noteRows { continue }
                            let nx = rect.minX + inset + (CGFloat(colIdx) + 0.5) * stepW
                            let ny = rect.minY + topPad + inset + (CGFloat(rowIdx) + 0.5) * stepH
                            let text = Text(String(cand.value, radix: 16).uppercased())
                                .font(.system(size: min(stepW, stepH) * 0.78, weight: .bold, design: .rounded))
                                .foregroundColor(scheme.primary)
                            context.draw(text, at: CGPoint(x: nx, y: ny), anchor: .center)
                        }
                    }
                }
            }
        }

        // 5. Inference link lines
        if let hint = hintBoard, !hint.links.isEmpty {
            drawLinks(context: &context, links: hint.links, cellSide: cellSide, n: n)
        }

        // 6. Outer border
        let borderRect = CGRect(x: thickWidth / 2, y: thickWidth / 2, width: CGFloat(n) * cellSide - thickWidth, height: CGFloat(n) * cellSide - thickWidth)
        context.stroke(Path(borderRect), with: .color(theme.thickLineColor), lineWidth: thickWidth)
    }

    private func cellHasCageStart(_ idx: Int, n: Int) -> Bool {
        cages.contains { cage in
            cage.cells.first.map { $0.row * n + $0.col == idx } ?? false
        }
    }

    private func drawCages(context: inout GraphicsContext, cellSide: CGFloat, n: Int) {
        var cagePath = Path()
        for cage in cages {
            let cellSet = Set(cage.cells.map { $0.row * n + $0.col })
            let lineOffset: CGFloat = cellSide * 0.09
            for cell in cage.cells {
                let x = CGFloat(cell.col) * cellSide + lineOffset
                let y = CGFloat(cell.row) * cellSide + lineOffset
                let w = cellSide - lineOffset * 2
                let h = cellSide - lineOffset * 2
                let idx = cell.row * n + cell.col
                // Top edge
                if cell.row == 0 || !cellSet.contains(idx - n) {
                    cagePath.move(to: CGPoint(x: x, y: y))
                    cagePath.addLine(to: CGPoint(x: x + w, y: y))
                }
                // Bottom edge
                if cell.row == n - 1 || !cellSet.contains(idx + n) {
                    cagePath.move(to: CGPoint(x: x, y: y + h))
                    cagePath.addLine(to: CGPoint(x: x + w, y: y + h))
                }
                // Left edge
                if cell.col == 0 || !cellSet.contains(idx - 1) {
                    cagePath.move(to: CGPoint(x: x, y: y))
                    cagePath.addLine(to: CGPoint(x: x, y: y + h))
                }
                // Right edge
                if cell.col == n - 1 || !cellSet.contains(idx + 1) {
                    cagePath.move(to: CGPoint(x: x + w, y: y))
                    cagePath.addLine(to: CGPoint(x: x + w, y: y + h))
                }
            }
            if let first = cage.cells.first {
                let sumText = Text("\(cage.sum)")
                    .font(.system(size: cellSide * 0.28, weight: .bold, design: .rounded))
                    .foregroundColor(theme.foregroundColor)
                context.draw(
                    sumText,
                    at: CGPoint(x: CGFloat(first.col) * cellSide + cellSide * 0.14, y: CGFloat(first.row) * cellSide + cellSide * 0.12),
                    anchor: .topLeading
                )
            }
        }
        context.stroke(
            cagePath,
            with: .color(theme.foregroundColor.opacity(0.75)),
            style: StrokeStyle(lineWidth: 1.4, dash: [4, 3])
        )
    }

    private func drawLinks(
        context: inout GraphicsContext,
        links: [InferenceLink],
        cellSide: CGFloat,
        n: Int
    ) {
        for link in links {
            let fromCell = link.from.cell
            let toCell = link.to.cell
            let p1 = CGPoint(
                x: (CGFloat(fromCell % n) + 0.5) * cellSide,
                y: (CGFloat(fromCell / n) + 0.5) * cellSide
            )
            let p2 = CGPoint(
                x: (CGFloat(toCell % n) + 0.5) * cellSide,
                y: (CGFloat(toCell / n) + 0.5) * cellSide
            )
            var path = Path()
            path.move(to: p1)
            path.addLine(to: p2)
            let color = link.kind == .strong ? theme.scheme.primary : theme.errorColor
            let style = link.kind == .strong
                ? StrokeStyle(lineWidth: 2.0)
                : StrokeStyle(lineWidth: 1.8, dash: [5, 4])
            context.stroke(path, with: .color(color.opacity(0.85)), style: style)
        }
    }
}

public extension GameSettings {
    var showNotesInternal: Bool { true }
}
