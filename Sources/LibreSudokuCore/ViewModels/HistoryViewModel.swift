// SPDX-License-Identifier: GPL-3.0-only
import Foundation
import Combine

public enum SortType: String, CaseIterable, Identifiable, Sendable {
    case ascending = "Ascending"
    case descending = "Descending"

    public var id: String { rawValue }
}

public enum SortEntry: String, CaseIterable, Identifiable, Sendable {
    case dateStarted = "Date started"
    case datePlayed = "Date last played"
    case timer = "Timer"
    case gameId = "ID"

    public var id: String { rawValue }
}

public enum GameStateFilter: String, CaseIterable, Identifiable, Sendable {
    case all = "All"
    case completed = "Completed"
    case inProgress = "In progress"
    case notStarted = "Not started"

    public var id: String { rawValue }
}

@MainActor
public final class HistoryViewModel: ObservableObject {
    public let database: AppDatabase
    private let settingsStore: SettingsStore

    @Published public var games: [(SavedGame, SudokuBoard)] = []
    @Published public var sortType: SortType = .descending
    @Published public var sortEntry: SortEntry = .dateStarted
    @Published public var filterDifficulties: [GameDifficulty] = []
    @Published public var filterGameTypes: [GameType] = []
    @Published public var filterByGameState: GameStateFilter = .all

    public var dateFormat: String { settingsStore.dateFormat }

    public init(database: AppDatabase, settingsStore: SettingsStore) {
        self.database = database
        self.settingsStore = settingsStore
        refresh()
    }

    public func refresh() {
        games = (try? database.getSavedWithBoards()) ?? []
    }

    public func selectFilter(_ filter: GameDifficulty) {
        if let idx = filterDifficulties.firstIndex(of: filter) {
            filterDifficulties.remove(at: idx)
        } else {
            filterDifficulties.append(filter)
        }
    }

    public func selectFilter(_ filter: GameType) {
        if let idx = filterGameTypes.firstIndex(of: filter) {
            filterGameTypes.remove(at: idx)
        } else {
            filterGameTypes.append(filter)
        }
    }

    public func selectFilter(_ filter: GameStateFilter) {
        filterByGameState = filter
    }

    public func switchSortType() {
        sortType = sortType == .ascending ? .descending : .ascending
    }

    public func selectSortEntry(_ entry: SortEntry) {
        sortEntry = entry
    }

    public func applySortAndFilter(
        _ input: [(SavedGame, SudokuBoard)]
    ) -> [(SavedGame, SudokuBoard)] {
        var result = input
        if !filterDifficulties.isEmpty {
            result = result.filter { filterDifficulties.contains($0.1.difficulty) }
        }
        if !filterGameTypes.isEmpty {
            result = result.filter { filterGameTypes.contains($0.1.type) }
        }
        if filterByGameState != .all {
            result = result.filter { pair in
                switch filterByGameState {
                case .completed: return pair.0.status.isFinished
                case .inProgress: return !pair.0.status.isFinished
                default: return false
                }
            }
        }
        let desc = sortType == .descending
        return result.sorted { lhs, rhs in
            switch sortEntry {
            case .gameId:
                return desc ? lhs.0.uid > rhs.0.uid : lhs.0.uid < rhs.0.uid
            case .timer:
                return desc ? lhs.0.timer > rhs.0.timer : lhs.0.timer < rhs.0.timer
            case .dateStarted:
                let l = lhs.0.startedAt ?? .distantPast
                let r = rhs.0.startedAt ?? .distantPast
                return desc ? l > r : l < r
            case .datePlayed:
                let l = lhs.0.lastPlayed ?? .distantPast
                let r = rhs.0.lastPlayed ?? .distantPast
                return desc ? l > r : l < r
            }
        }
    }

    public var filteredGames: [(SavedGame, SudokuBoard)] {
        applySortAndFilter(games)
    }
}

@MainActor
public final class SavedGameViewModel: ObservableObject {
    public let boardUid: Int64
    public let database: AppDatabase
    private let settingsStore: SettingsStore

    @Published public var savedGame: SavedGame?
    @Published public var boardEntity: SudokuBoard?
    @Published public var parsedInitialBoard: [[Cell]] = []
    @Published public var parsedCurrentBoard: [[Cell]] = []
    @Published public var killerCages: [Cage] = []
    @Published public var notes: [Note] = []
    @Published public var gameFolder: Folder?
    @Published public var gameProgressPercentage: Int = 0
    @Published public var exportDialog: Bool = false

    public var dateFormat: String { settingsStore.dateFormat }

    public init(boardUid: Int64, database: AppDatabase, settingsStore: SettingsStore) {
        self.boardUid = boardUid
        self.database = database
        self.settingsStore = settingsStore
        updateGameDetails()
    }

    public func updateGameDetails() {
        let parser = SudokuParser()
        boardEntity = try? database.getBoard(uid: boardUid)
        savedGame = try? database.getSavedGame(uid: boardUid)
        guard let board = boardEntity else { return }
        if let folderId = board.folderId {
            gameFolder = try? database.getFolder(uid: folderId)
        }
        let initial = (try? parser.parseBoard(board: board.initialBoard, gameType: board.type, locked: true)) ?? []
        parsedInitialBoard = initial
        let currentStr = savedGame?.currentBoard ?? board.initialBoard
        var current = (try? parser.parseBoard(board: currentStr, gameType: board.type)) ?? []
        for r in 0..<current.count {
            for c in 0..<current[r].count {
                if r < initial.count && c < initial[r].count {
                    current[r][c].locked = initial[r][c].value != 0
                }
            }
        }
        parsedCurrentBoard = current
        notes = savedGame.map { parser.parseNotes($0.notes) } ?? []
        if let cageStr = board.killerCages {
            killerCages = parser.parseKillerSudokuCages(cageStr)
        }
        countProgressFilled()
    }

    public func countProgressFilled() {
        guard let board = boardEntity else {
            gameProgressPercentage = 0
            return
        }
        let totalCells = max(1, board.type.sectionWidth * board.type.sectionHeight * board.type.sectionWidth * board.type.sectionHeight)
        let filled = parsedCurrentBoard.reduce(0) { acc, row in
            acc + row.filter { $0.value != 0 }.count
        }
        gameProgressPercentage = Int((Float(filled) / Float(totalCells)) * 100.0)
    }
}
