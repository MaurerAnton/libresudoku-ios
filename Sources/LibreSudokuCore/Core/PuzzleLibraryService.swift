// SPDX-License-Identifier: GPL-3.0-only
import Foundation

public struct FolderStatisticsSummary: Equatable, Sendable {
    public let folder: Folder
    public let totalPuzzles: Int
    public let unplayedCount: Int
    public let inProgressCount: Int
    public let wonCount: Int
    public let lostCount: Int
    public let difficultyBreakdown: [GameDifficulty: Int]
    public let typeBreakdown: [GameType: Int]

    public init(
        folder: Folder,
        totalPuzzles: Int,
        unplayedCount: Int,
        inProgressCount: Int,
        wonCount: Int,
        lostCount: Int,
        difficultyBreakdown: [GameDifficulty: Int],
        typeBreakdown: [GameType: Int]
    ) {
        self.folder = folder
        self.totalPuzzles = totalPuzzles
        self.unplayedCount = unplayedCount
        self.inProgressCount = inProgressCount
        self.wonCount = wonCount
        self.lostCount = lostCount
        self.difficultyBreakdown = difficultyBreakdown
        self.typeBreakdown = typeBreakdown
    }

    public var completionRatePercent: Int? {
        guard totalPuzzles > 0 else { return nil }
        return Int((Double(wonCount) * 100.0 / Double(totalPuzzles)).rounded())
    }
}

public struct DuplicatePuzzleGroup: Equatable, Identifiable, Sendable {
    public let key: String
    public let type: GameType
    public let givens: String
    public let killerCages: String?
    public let boardUids: [Int64]
    public let folderIds: [Int64]

    public var id: String { key }
    public var count: Int { boardUids.count }

    public init(
        type: GameType,
        givens: String,
        killerCages: String?,
        boardUids: [Int64],
        folderIds: [Int64]
    ) {
        self.type = type
        self.givens = givens
        self.killerCages = killerCages
        self.boardUids = boardUids
        self.folderIds = folderIds
        let normalizedGivens = givens.lowercased()
        let normalizedCages = killerCages ?? "none"
        self.key = "\(type.rawValue)|\(normalizedGivens)|\(normalizedCages)"
    }
}

public struct FolderExportResult: Equatable, Sendable {
    public let format: PuzzleExportFormat
    public let content: String
    public let byteCount: Int
    public let exportedCount: Int

    public init(format: PuzzleExportFormat, content: String, exportedCount: Int) {
        self.format = format
        self.content = content
        self.byteCount = content.utf8.count
        self.exportedCount = exportedCount
    }
}

public enum PuzzleExportFormat: String, CaseIterable, Identifiable, Sendable {
    case sdm = "SDM"
    case openSudokuXml = "OpenSudoku XML"
    case oneGravityXml = "Sudoku 10'000 XML"

    public var id: String { rawValue }

    public var fileExtension: String {
        switch self {
        case .sdm: return "sdm"
        case .openSudokuXml: return "opensudoku"
        case .oneGravityXml: return "1gsudoku"
        }
    }
}

public enum OpenSudokuXmlExporter {
    public static func export(boards: [SudokuBoard], folderName: String = "LibreSudoku") -> String {
        var xml = "<?xml version=\"1.0\" encoding=\"UTF-8\"?>\n"
        xml += "<opensudoku version=\"1\">\n"
        xml += "  <folder name=\"\(escapeXML(folderName))\">\n"
        for board in boards {
            xml += "    <game data=\"\(escapeXML(board.initialBoard))\" created=\"0\" />\n"
        }
        xml += "  </folder>\n"
        xml += "</opensudoku>\n"
        return xml
    }

    private static func escapeXML(_ value: String) -> String {
        value
            .replacingOccurrences(of: "&", with: "&amp;")
            .replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;")
            .replacingOccurrences(of: "\"", with: "&quot;")
            .replacingOccurrences(of: "'", with: "&apos;")
    }
}

public enum GsudokuXmlExporter {
    public static func export(boards: [SudokuBoard]) -> String {
        var xml = "<?xml version=\"1.0\" encoding=\"UTF-8\"?>\n"
        xml += "<onegravitysudoku>\n"
        for board in boards {
            let normalized = board.initialBoard.replacingOccurrences(of: "0", with: ".")
            xml += "  <sudoku data=\"\(normalized)\" />\n"
        }
        xml += "</onegravitysudoku>\n"
        return xml
    }
}

public final class PuzzleLibraryService {
    private let database: AppDatabase

    public init(database: AppDatabase) {
        self.database = database
    }

    public func folderStatistics(folderUid: Int64) throws -> FolderStatisticsSummary? {
        guard let folder = try database.getFolder(uid: folderUid) else { return nil }
        let pairs = try database.getBoardsInFolderWithSaved(folderUid: folderUid)
        var unplayed = 0
        var inProgress = 0
        var won = 0
        var lost = 0
        var byDiff: [GameDifficulty: Int] = [:]
        var byType: [GameType: Int] = [:]
        for (board, saved) in pairs {
            byDiff[board.difficulty, default: 0] += 1
            byType[board.type, default: 0] += 1
            if let saved = saved {
                switch saved.status {
                case .inProgress: inProgress += 1
                case .won: won += 1
                case .givenUp, .mistakesLimitReached, .lost: lost += 1
                }
            } else {
                unplayed += 1
            }
        }
        return FolderStatisticsSummary(
            folder: folder,
            totalPuzzles: pairs.count,
            unplayedCount: unplayed,
            inProgressCount: inProgress,
            wonCount: won,
            lostCount: lost,
            difficultyBreakdown: byDiff,
            typeBreakdown: byType
        )
    }

    public func findDuplicatePuzzles() throws -> [DuplicatePuzzleGroup] {
        let allBoards = try database.getAllBoards()
        var grouped: [String: (GameType, String, String?, [Int64], [Int64])] = [:]
        var order = [String]()
        for board in allBoards {
            let key = "\(board.type.rawValue)|\(board.initialBoard.lowercased())|\(board.killerCages ?? "none")"
            if var existing = grouped[key] {
                existing.3.append(board.uid)
                if let fid = board.folderId, !existing.4.contains(fid) {
                    existing.4.append(fid)
                }
                grouped[key] = existing
            } else {
                order.append(key)
                var fids = [Int64]()
                if let fid = board.folderId { fids.append(fid) }
                grouped[key] = (board.type, board.initialBoard, board.killerCages, [board.uid], fids)
            }
        }
        return order.compactMap { key in
            guard let entry = grouped[key], entry.3.count > 1 else { return nil }
            return DuplicatePuzzleGroup(
                type: entry.0,
                givens: entry.1,
                killerCages: entry.2,
                boardUids: entry.3,
                folderIds: entry.4
            )
        }
    }

    public func searchBoards(
        query: String = "",
        difficulty: GameDifficulty? = nil,
        type: GameType? = nil,
        folderUid: Int64? = nil,
        status: GameStatus? = nil
    ) throws -> [(SudokuBoard, SavedGame?)] {
        let allBoards = try database.getAllBoards()
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        var results = [(SudokuBoard, SavedGame?)]()
        for board in allBoards {
            if let fid = folderUid, board.folderId != fid { continue }
            if let diff = difficulty, board.difficulty != diff { continue }
            if let t = type, board.type != t { continue }
            let saved = try database.getSavedGame(uid: board.uid)
            if let st = status {
                if st == .inProgress && saved != nil && saved!.status != .inProgress { continue }
                if st != .inProgress && saved?.status != st { continue }
            }
            if !trimmed.isEmpty {
                let haystack = "\(board.uid) \(board.difficulty.displayName) \(board.type.displayName) \(board.initialBoard)".lowercased()
                if !haystack.contains(trimmed) { continue }
            }
            results.append((board, saved))
        }
        return results
    }

    public func exportFolder(folderUid: Int64, format: PuzzleExportFormat) throws -> FolderExportResult {
        let boards = try database.getAllBoardsInFolder(folderUid: folderUid)
        let content: String
        switch format {
        case .sdm:
            content = boards.isEmpty ? "" : SdmParser().boardsToSdm(boards: boards)
        case .openSudokuXml:
            let name = (try database.getFolder(uid: folderUid))?.name ?? "Folder"
            content = OpenSudokuXmlExporter.export(boards: boards, folderName: name)
        case .oneGravityXml:
            content = GsudokuXmlExporter.export(boards: boards)
        }
        return FolderExportResult(format: format, content: content, exportedCount: boards.count)
    }

    public func organizeUnratedBoards(name: String = "Unrated Puzzles") throws -> Int64? {
        let all = try database.getAllBoards().filter { board in
            board.solvedBoard.isEmpty || board.difficulty == .unspecified
        }
        guard !all.isEmpty else { return nil }
        let folder = Folder(uid: 0, name: name, createdAt: Date())
        return try database.insertBoardsInNewFolder(boards: all, folder: folder)
    }

    public func bulkDeleteUnplayed(inFolder folderUid: Int64) throws -> Int {
        let pairs = try database.getBoardsInFolderWithSaved(folderUid: folderUid)
        let unplayedIds = pairs.compactMap { pair -> Int64? in
            pair.1 == nil ? pair.0.uid : nil
        }
        guard !unplayedIds.isEmpty else { return 0 }
        let before = pairs.count
        try database.removeBoardsFromFolder(folderUid: folderUid, ids: unplayedIds)
        let after = try database.getAllBoardsInFolder(folderUid: folderUid).count
        return before - after
    }

    public func generateBatch(type: GameType, difficulty: GameDifficulty, count: Int) async throws -> [GeneratedPuzzle] {
        let generator = GamePuzzleGenerator()
        var out = [GeneratedPuzzle]()
        out.reserveCapacity(count)
        for _ in 0..<count {
            try Task.checkCancellation()
            let puzzle = try await generator.generate(type: type, targetDifficulty: difficulty)
            out.append(puzzle)
        }
        return out
    }
}
