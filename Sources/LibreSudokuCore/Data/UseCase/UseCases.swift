// SPDX-License-Identifier: GPL-3.0-only
import Foundation

public struct WinStreak: Equatable, Sendable {
    public let current: Int
    public let best: Int
    public let hasActiveGame: Bool

    public init(current: Int, best: Int, hasActiveGame: Bool) {
        self.current = current
        self.best = best
        self.hasActiveGame = hasActiveGame
    }
}

public func winStreak(_ games: [GameResult]) -> WinStreak {
    var current = 0
    var best = 0
    var active = false
    for game in games {
        if game.streakInterrupted {
            current = 0
        } else if game.status == .inProgress {
            active = true
        } else if game.status == .won {
            current += 1
            best = max(best, current)
        } else {
            current = 0
        }
    }
    return WinStreak(current: current, best: best, hasActiveGame: active)
}

public struct GameStatistics: Equatable, Sendable {
    public let started: Int
    public let finished: Int
    public let won: Int
    public let streak: WinStreak

    public var winRate: Int? {
        guard finished > 0 else { return nil }
        return Int((Double(won) * 100.0 / Double(finished)).rounded())
    }

    public init(started: Int, finished: Int, won: Int, streak: WinStreak) {
        self.started = started
        self.finished = finished
        self.won = won
        self.streak = streak
    }
}

public func gameStatistics(_ results: [GameResult]) -> GameStatistics {
    GameStatistics(
        started: results.count,
        finished: results.filter { $0.status.isFinished }.count,
        won: results.filter { $0.status == .won }.count,
        streak: winStreak(results)
    )
}

public struct GameSnapshot: Equatable, Sendable {
    public let boardUid: Int64
    public let gameBoard: [[Cell]]
    public let notes: [Note]
    public let durationSeconds: Int64
    public let mistakesCount: Int
    public let status: GameStatus

    public init(
        boardUid: Int64,
        gameBoard: [[Cell]],
        notes: [Note],
        durationSeconds: Int64,
        mistakesCount: Int,
        status: GameStatus
    ) {
        self.boardUid = boardUid
        self.gameBoard = gameBoard
        self.notes = notes
        self.durationSeconds = durationSeconds
        self.mistakesCount = mistakesCount
        self.status = status
    }
}

public final class SaveGameUseCase {
    private let database: AppDatabase
    private let parser = SudokuParser()

    public init(database: AppDatabase) {
        self.database = database
    }

    public func callAsFunction(_ snapshot: GameSnapshot) throws {
        let now = Date()
        let saved = SavedGame(
            uid: snapshot.boardUid,
            currentBoard: parser.boardToString(boardList: snapshot.gameBoard),
            notes: parser.notesToString(snapshot.notes),
            timer: snapshot.durationSeconds,
            status: snapshot.status,
            mistakes: snapshot.mistakesCount,
            lastPlayed: now,
            startedAt: now,
            finishedAt: snapshot.status.isFinished ? now : nil
        )
        try database.saveGame(saved)
    }
}

public final class CreateBackupUseCase {
    private let database: AppDatabase
    private let settings: SettingsStore
    private let themeSettings: ThemeSettingsStore

    public init(
        database: AppDatabase,
        settings: SettingsStore,
        themeSettings: ThemeSettingsStore
    ) {
        self.database = database
        self.settings = settings
        self.themeSettings = themeSettings
    }

    public func callAsFunction(includeSettings: Bool, skipIfEmpty: Bool = false) throws -> String? {
        let snapshot = try database.snapshot()
        if skipIfEmpty && snapshot.boards.isEmpty { return nil }
        let settingsBackup = includeSettings
            ? SettingsBackup.getSettings(settings: settings, themeSettings: themeSettings)
            : nil
        let full = BackupData(
            appVersionName: snapshot.appVersionName,
            appVersionCode: snapshot.appVersionCode,
            backupSchemeVersion: backupSchemeVersion,
            createdAt: Int64(snapshot.createdAt.timeIntervalSince1970),
            boards: snapshot.boards,
            folders: snapshot.folders,
            savedGames: snapshot.savedGames,
            settings: settingsBackup
        )
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        let data = try encoder.encode(full)
        return String(data: data, encoding: .utf8)
    }
}

public final class ImportPuzzlesUseCase {
    private let database: AppDatabase

    public init(database: AppDatabase) {
        self.database = database
    }

    public func callAsFunction(
        puzzles: [String],
        difficulty: GameDifficulty,
        folderUid: Int64?,
        folderName: String?,
        createdAt: Date = Date()
    ) throws {
        let boards = puzzles.map { puzzle in
            SudokuBoard(
                uid: 0,
                initialBoard: puzzle,
                solvedBoard: "",
                difficulty: difficulty,
                type: .default9x9,
                folderId: folderUid
            )
        }
        if let folderUid = folderUid {
            for var board in boards {
                board.folderId = folderUid
                _ = try database.insertBoard(board)
            }
        } else {
            let folder = Folder(uid: 0, name: folderName ?? String(puzzles.count), createdAt: createdAt)
            _ = try database.insertBoardsInNewFolder(boards: boards, folder: folder)
        }
    }
}
