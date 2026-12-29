// SPDX-License-Identifier: GPL-3.0-only
import Foundation
import Combine

@MainActor
public final class FoldersViewModel: ObservableObject {
    public let database: AppDatabase
    @Published public var folders: [FolderWithCount] = []
    @Published public var lastSavedGames: [RecentGame] = []
    @Published public var selectedFolder: Folder?

    public init(database: AppDatabase) {
        self.database = database
        refresh()
    }

    public func refresh() {
        folders = (try? database.getFoldersWithCounts()) ?? []
        lastSavedGames = (try? database.getLastPlayable(limit: 10, inFoldersOnly: true)) ?? []
    }

    public func createFolder(name: String) -> Int64? {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        let id = try? database.insertFolder(Folder(uid: 0, name: trimmed, createdAt: Date()))
        refresh()
        return id
    }

    public func renameFolder(newName: String) {
        guard var folder = selectedFolder else { return }
        folder.name = newName.trimmingCharacters(in: .whitespacesAndNewlines)
        try? database.updateFolder(folder)
        selectedFolder = folder
        refresh()
    }

    public func deleteFolder(uid: Int64) {
        try? database.deleteFolder(uid: uid)
        refresh()
    }

    public func generateFolderExportData(folderUid: Int64) -> Data? {
        guard let games = try? database.getAllBoardsInFolder(folderUid: folderUid) else { return nil }
        let sdm = SdmParser().boardsToSdm(boards: games)
        return sdm.data(using: .utf8)
    }
}

@MainActor
public final class ExploreFolderViewModel: ObservableObject {
    public let folderUid: Int64
    public let database: AppDatabase

    @Published public var folder: Folder?
    @Published public var games: [(SudokuBoard, SavedGame?)] = []
    @Published public var folders: [Folder] = []
    @Published public var winStreak: WinStreak = WinStreak(current: 0, best: 0, hasActiveGame: false)
    @Published public var inSelectionMode = false
    @Published public var selectedBoards: [SudokuBoard] = []
    public let generation: GenerationSession

    public init(folderUid: Int64, database: AppDatabase) {
        self.folderUid = folderUid
        self.database = database
        self.generation = GenerationSession()
        refresh()
    }

    public func refresh() {
        folder = try? database.getFolder(uid: folderUid)
        games = (try? database.getBoardsInFolderWithSaved(folderUid: folderUid)) ?? []
        folders = (try? database.getAllFolders()) ?? []
        if let results = try? database.getGameResults() {
            winStreak = LibreSudokuCore.winStreak(results)
        }
    }

    public func toggleSelection(_ board: SudokuBoard) {
        if let idx = selectedBoards.firstIndex(where: { $0.uid == board.uid }) {
            selectedBoards.remove(at: idx)
        } else {
            selectedBoards.append(board)
        }
    }

    public func selectAll(_ boards: [SudokuBoard]) {
        selectedBoards = boards
    }

    public func removeSelectedFromFolder() {
        let ids = selectedBoards.map(\.uid)
        try? database.removeBoardsFromFolder(folderUid: folderUid, ids: ids)
        selectedBoards = []
        inSelectionMode = false
        refresh()
    }

    public func moveSelected(to destination: Int64) {
        let ids = selectedBoards.map(\.uid)
        try? database.moveBoards(source: folderUid, destination: destination, ids: ids)
        selectedBoards = []
        refresh()
    }

    public func generatePuzzles(type: GameType, difficulty: GameDifficulty, count: Int) {
        generation.start(type: type, difficulty: difficulty, count: count) { [weak self] result in
            guard let self = self else { return }
            let parser = SudokuParser()
            let board = SudokuBoard(
                uid: 0,
                initialBoard: parser.boardToString(board: result.puzzle),
                solvedBoard: parser.boardToString(board: result.solution),
                difficulty: result.difficulty,
                type: type,
                folderId: self.folderUid,
                killerCages: result.killerCages.map { parser.killerSudokuCagesToString($0) },
                ratingMetadata: result.ratingMetadata
            )
            _ = try self.database.insertBoard(board)
            self.refresh()
        }
    }
}
