// SPDX-License-Identifier: GPL-3.0-only
import Foundation

public struct Folder: Codable, Hashable, Identifiable, Sendable {
    public var uid: Int64
    public var name: String
    public var createdAt: Date

    public init(uid: Int64 = 0, name: String, createdAt: Date = Date()) {
        self.uid = uid
        self.name = name
        self.createdAt = createdAt
    }

    public var id: Int64 { uid }

    enum CodingKeys: String, CodingKey {
        case uid
        case name
        case createdAt = "date_created"
    }
}

public struct FolderWithCount: Hashable, Identifiable, Sendable {
    public let folder: Folder
    public let puzzleCount: Int

    public var id: Int64 { folder.uid }

    public init(folder: Folder, puzzleCount: Int) {
        self.folder = folder
        self.puzzleCount = puzzleCount
    }
}

public struct SudokuBoard: Codable, Hashable, Identifiable, Sendable {
    public var uid: Int64
    public var initialBoard: String
    public var solvedBoard: String
    public var difficulty: GameDifficulty
    public var type: GameType
    public var folderId: Int64?
    public var killerCages: String?
    public var ratingMetadata: RatingMetadata?

    public var id: Int64 { uid }

    public init(
        uid: Int64 = 0,
        initialBoard: String,
        solvedBoard: String,
        difficulty: GameDifficulty,
        type: GameType,
        folderId: Int64? = nil,
        killerCages: String? = nil,
        ratingMetadata: RatingMetadata? = nil
    ) {
        self.uid = uid
        self.initialBoard = initialBoard
        self.solvedBoard = solvedBoard
        self.difficulty = difficulty
        self.type = type
        self.folderId = folderId
        self.killerCages = killerCages
        self.ratingMetadata = ratingMetadata
    }
}

public struct SavedGame: Codable, Hashable, Identifiable, Sendable {
    public var uid: Int64
    public var currentBoard: String
    public var notes: String
    public var timer: Int64
    public var status: GameStatus
    public var mistakes: Int
    public var startOrder: Int64
    public var streakInterrupted: Bool
    public var lastPlayed: Date?
    public var startedAt: Date?
    public var finishedAt: Date?
    public var recordHidden: Bool

    public var id: Int64 { uid }

    public init(
        uid: Int64,
        currentBoard: String,
        notes: String,
        timer: Int64,
        status: GameStatus = .inProgress,
        mistakes: Int = 0,
        startOrder: Int64 = 0,
        streakInterrupted: Bool = false,
        lastPlayed: Date? = nil,
        startedAt: Date? = nil,
        finishedAt: Date? = nil,
        recordHidden: Bool = false
    ) {
        self.uid = uid
        self.currentBoard = currentBoard
        self.notes = notes
        self.timer = timer
        self.status = status
        self.mistakes = mistakes
        self.startOrder = startOrder
        self.streakInterrupted = streakInterrupted
        self.lastPlayed = lastPlayed
        self.startedAt = startedAt
        self.finishedAt = finishedAt
        self.recordHidden = recordHidden
    }
}

public struct GameResult: Equatable, Sendable {
    public let status: GameStatus
    public let streakInterrupted: Bool

    public init(status: GameStatus, streakInterrupted: Bool) {
        self.status = status
        self.streakInterrupted = streakInterrupted
    }
}

public struct PuzzleMatch: Equatable, Sendable {
    public let uid: Int64
    public let folderId: Int64?
    public let killerCages: String?
    public let status: GameStatus?

    public init(uid: Int64, folderId: Int64?, killerCages: String?, status: GameStatus?) {
        self.uid = uid
        self.folderId = folderId
        self.killerCages = killerCages
        self.status = status
    }
}

public struct RecentGame: Hashable, Identifiable, Sendable {
    public let uid: Int64
    public let currentBoard: String
    public let type: GameType
    public let difficulty: GameDifficulty
    public let timer: Int64
    public let lastPlayed: Date?

    public var id: Int64 { uid }

    public init(
        uid: Int64,
        currentBoard: String,
        type: GameType,
        difficulty: GameDifficulty,
        timer: Int64,
        lastPlayed: Date?
    ) {
        self.uid = uid
        self.currentBoard = currentBoard
        self.type = type
        self.difficulty = difficulty
        self.timer = timer
        self.lastPlayed = lastPlayed
    }
}

public struct Record: Hashable, Identifiable, Sendable {
    public let boardUid: Int64
    public let type: GameType
    public let difficulty: GameDifficulty
    public let date: Date?
    public let time: Int64

    public var id: Int64 { boardUid }

    public init(
        boardUid: Int64,
        type: GameType,
        difficulty: GameDifficulty,
        date: Date?,
        time: Int64
    ) {
        self.boardUid = boardUid
        self.type = type
        self.difficulty = difficulty
        self.date = date
        self.time = time
    }
}

public struct RecordTimes: Equatable, Sendable {
    public let best: Int64
    public let average: Int64

    public init(best: Int64, average: Int64) {
        self.best = best
        self.average = average
    }
}
