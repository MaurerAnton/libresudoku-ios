// SPDX-License-Identifier: GPL-3.0-only
import Foundation
import SQLite3

private let SQLITE_TRANSIENT = unsafeBitCast(-1, to: sqlite3_destructor_type.self)

public final class AppDatabase {
    private var db: OpaquePointer?
    private let queue = DispatchQueue(label: "com.maureranton.libresudoku.database")
    public let path: String

    public init(path: String) throws {
        self.path = path
        var handle: OpaquePointer?
        let flags = SQLITE_OPEN_READWRITE | SQLITE_OPEN_CREATE | SQLITE_OPEN_FULLMUTEX
        let rc = sqlite3_open_v2(path, &handle, flags, nil)
        guard rc == SQLITE_OK, let opened = handle else {
            let msg = handle.flatMap { String(cString: sqlite3_errmsg($0)) } ?? "Failed to open database"
            if let handle = handle { sqlite3_close(handle) }
            throw DatabaseError(message: msg)
        }
        self.db = opened
        try migrateIfNeeded()
    }

    public static func inMemory() throws -> AppDatabase {
        try AppDatabase(path: ":memory:")
    }

    public convenience init() throws {
        let dir = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first!
        let url = dir.appendingPathComponent("libresudoku.sqlite")
        try self.init(path: url.path)
    }

    deinit {
        if let handle = db {
            sqlite3_close(handle)
        }
    }

    // MARK: - Schema & Migration (Versions 1..8)

    private func migrateIfNeeded() throws {
        try sync {
            let version = try self.userVersion()
            if version == 0 {
                try self.createFreshSchema()
                try self.exec("PRAGMA user_version = 8;")
            } else if version < 8 {
                try self.migrateToV8(from: version)
                try self.exec("PRAGMA user_version = 8;")
            }
            try self.exec("PRAGMA foreign_keys = ON;")
        }
    }

    private func userVersion() throws -> Int {
        let stmt = try prepare("PRAGMA user_version;")
        defer { sqlite3_finalize(stmt) }
        if sqlite3_step(stmt) == SQLITE_ROW {
            return Int(sqlite3_column_int(stmt, 0))
        }
        return 0
    }

    private func createFreshSchema() throws {
        try exec("""
            CREATE TABLE IF NOT EXISTS Folder (
                uid INTEGER PRIMARY KEY AUTOINCREMENT NOT NULL,
                name TEXT NOT NULL,
                date_created INTEGER NOT NULL
            );
            """)
        try exec("""
            CREATE TABLE IF NOT EXISTS board (
                uid INTEGER PRIMARY KEY AUTOINCREMENT NOT NULL,
                initial_board TEXT NOT NULL,
                solved_board TEXT NOT NULL,
                difficulty INTEGER NOT NULL,
                type INTEGER NOT NULL,
                folder_id INTEGER DEFAULT NULL REFERENCES Folder(uid) ON DELETE CASCADE,
                killer_cages TEXT DEFAULT NULL,
                rating_metadata TEXT DEFAULT NULL
            );
            """)
        try exec("CREATE INDEX IF NOT EXISTS index_board_folder_id ON board(folder_id);")
        try exec("""
            CREATE TABLE IF NOT EXISTS saved_game (
                board_uid INTEGER PRIMARY KEY NOT NULL REFERENCES board(uid) ON DELETE CASCADE,
                current_board TEXT NOT NULL,
                notes TEXT NOT NULL,
                timer INTEGER NOT NULL,
                status INTEGER NOT NULL,
                mistakes INTEGER NOT NULL DEFAULT 0,
                start_order INTEGER NOT NULL,
                streak_interrupted INTEGER NOT NULL DEFAULT 0,
                last_played INTEGER,
                started_at INTEGER,
                finished_at INTEGER,
                record_hidden INTEGER NOT NULL DEFAULT 0
            );
            """)
        try exec("CREATE INDEX IF NOT EXISTS index_saved_game_start_order ON saved_game(start_order);")
        try exec("CREATE INDEX IF NOT EXISTS index_saved_game_status_last_played_start_order ON saved_game(status, last_played, start_order);")
        try exec("CREATE INDEX IF NOT EXISTS index_saved_game_status_record_hidden_timer_start_order ON saved_game(status, record_hidden, timer, start_order);")
    }

    private func migrateToV8(from oldVersion: Int) throws {
        try exec("BEGIN IMMEDIATE TRANSACTION;")
        do {
            if oldVersion < 7, try !tableExists("record") {
                try createFreshSchema()
                try exec("COMMIT;")
                return
            }
            // Ensure board and Folder tables exist before migration
            let hasFolder = try tableExists("Folder")
            let hasBoard = try tableExists("board")
            let hasSavedGame = try tableExists("saved_game")
            if !hasFolder || !hasBoard || !hasSavedGame {
                try createFreshSchema()
                try exec("COMMIT;")
                return
            }
            try exec("""
                CREATE TABLE saved_game_new (
                    board_uid INTEGER PRIMARY KEY NOT NULL REFERENCES board(uid) ON DELETE CASCADE,
                    current_board TEXT NOT NULL, notes TEXT NOT NULL, timer INTEGER NOT NULL,
                    status INTEGER NOT NULL, mistakes INTEGER NOT NULL DEFAULT 0,
                    start_order INTEGER NOT NULL, streak_interrupted INTEGER NOT NULL DEFAULT 0,
                    last_played INTEGER, started_at INTEGER, finished_at INTEGER,
                    record_hidden INTEGER NOT NULL DEFAULT 0
                );
                """)
            let hasRecordTable = try tableExists("record")
            let sql: String
            if hasRecordTable {
                sql = """
                    SELECT s.*, b.solved_board, r.time AS record_time, r.date AS record_date
                    FROM saved_game s JOIN board b ON b.uid = s.board_uid
                    LEFT JOIN record r ON r.board_uid = s.board_uid
                    ORDER BY COALESCE(s.started_at, s.finished_at, s.last_played) DESC, s.board_uid DESC
                    """
            } else {
                sql = """
                    SELECT s.*, b.solved_board, NULL AS record_time, NULL AS record_date
                    FROM saved_game s JOIN board b ON b.uid = s.board_uid
                    ORDER BY COALESCE(s.started_at, s.finished_at, s.last_played) DESC, s.board_uid DESC
                    """
            }
            let stmt = try prepare(sql)
            var rows = [(LegacySavedGame, String, Int64?, Int64?)]()
            while sqlite3_step(stmt) == SQLITE_ROW {
                let uid = sqlite3_column_int64(stmt, col(stmt, "board_uid"))
                let currentBoard = str(stmt, col(stmt, "current_board"))
                let notes = str(stmt, col(stmt, "notes"))
                let timer = sqlite3_column_int64(stmt, col(stmt, "timer"))
                let completed = sqlite3_column_int(stmt, col(stmt, "completed")) != 0
                let giveUp = sqlite3_column_int(stmt, col(stmt, "give_up")) != 0
                let canContinue = sqlite3_column_int(stmt, col(stmt, "can_continue")) != 0
                let mistakes = Int(sqlite3_column_int(stmt, col(stmt, "mistakes")))
                let lastPlayed = optInt64(stmt, col(stmt, "last_played"))
                let startedAt = optInt64(stmt, col(stmt, "started_at"))
                let finishedAt = optInt64(stmt, col(stmt, "finished_at"))
                let legacy = LegacySavedGame(
                    uid: uid,
                    currentBoard: currentBoard,
                    notes: notes,
                    timer: timer,
                    mistakes: mistakes,
                    completed: completed,
                    giveUp: giveUp,
                    canContinue: canContinue,
                    lastPlayed: lastPlayed,
                    startedAt: startedAt,
                    finishedAt: finishedAt
                )
                let solvedBoard = str(stmt, col(stmt, "solved_board"))
                let recordTime = optInt64(stmt, col(stmt, "record_time"))
                let recordDate = optInt64(stmt, col(stmt, "record_date"))
                rows.append((legacy, solvedBoard, recordTime, recordDate))
            }
            sqlite3_finalize(stmt)

            let count = rows.count
            for (index, item) in rows.enumerated() {
                let startOrder = Int64(count - index)
                let latest = index == 0
                let migrated = item.0.migrate(
                    solution: item.1,
                    hasRecord: item.2 != nil,
                    startOrder: startOrder,
                    latest: latest
                )
                let isWin = migrated.status == .won
                let effectiveTimer = isWin ? (item.2 ?? migrated.timer) : migrated.timer
                let effectiveFinishedAt: Int64? = isWin ? (item.3 ?? migrated.finishedAt) : (migrated.status.isFinished ? migrated.finishedAt : nil)
                let recordHidden: Int64 = (isWin && item.2 == nil) ? 1 : 0
                try insertMigratedSavedGame(
                    migrated,
                    timer: effectiveTimer,
                    finishedAt: effectiveFinishedAt,
                    recordHidden: recordHidden
                )
            }
            if hasRecordTable {
                let wonCode = GameStatus.won.databaseCode
                try exec("""
                    INSERT INTO saved_game_new
                        (board_uid, current_board, notes, timer, status, mistakes, start_order, streak_interrupted, last_played, started_at, finished_at, record_hidden)
                    SELECT b.uid, COALESCE(NULLIF(b.solved_board, ''), b.initial_board), '', r.time, \(wonCode), 0, -b.uid, 0, r.date, NULL, r.date, 0
                    FROM record r JOIN board b ON b.uid = r.board_uid
                    WHERE NOT EXISTS (SELECT 1 FROM saved_game s WHERE s.board_uid = b.uid);
                    """)
                try exec("DROP TABLE record;")
            }
            try exec("DROP TABLE saved_game;")
            try exec("ALTER TABLE saved_game_new RENAME TO saved_game;")
            try exec("CREATE INDEX IF NOT EXISTS index_board_folder_id ON board(folder_id);")
            try exec("CREATE INDEX IF NOT EXISTS index_saved_game_start_order ON saved_game(start_order);")
            try exec("CREATE INDEX IF NOT EXISTS index_saved_game_status_last_played_start_order ON saved_game(status, last_played, start_order);")
            try exec("CREATE INDEX IF NOT EXISTS index_saved_game_status_record_hidden_timer_start_order ON saved_game(status, record_hidden, timer, start_order);")
            try exec("COMMIT;")
        } catch {
            try? exec("ROLLBACK;")
            throw error
        }
    }

    private func insertMigratedSavedGame(
        _ game: SavedGameBackup,
        timer: Int64,
        finishedAt: Int64?,
        recordHidden: Int64
    ) throws {
        let stmt = try prepare("""
            INSERT INTO saved_game_new VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
            """)
        defer { sqlite3_finalize(stmt) }
        bindInt64(stmt, 1, game.uid)
        bindText(stmt, 2, game.currentBoard)
        bindText(stmt, 3, game.notes)
        bindInt64(stmt, 4, timer)
        bindInt64(stmt, 5, Int64(game.status.databaseCode))
        bindInt64(stmt, 6, Int64(game.mistakes))
        bindInt64(stmt, 7, game.startOrder)
        bindInt64(stmt, 8, game.streakInterrupted ? 1 : 0)
        bindOptInt64(stmt, 9, game.lastPlayed)
        bindOptInt64(stmt, 10, game.startedAt)
        bindOptInt64(stmt, 11, finishedAt)
        bindInt64(stmt, 12, recordHidden)
        try stepDone(stmt)
    }

    // MARK: - Folder DAO

    public func insertFolder(_ folder: Folder) throws -> Int64 {
        try sync {
            let stmt = try self.prepare("INSERT INTO Folder (name, date_created) VALUES (?, ?);")
            defer { sqlite3_finalize(stmt) }
            self.bindText(stmt, 1, folder.name)
            self.bindInt64(stmt, 2, Int64(folder.createdAt.timeIntervalSince1970))
            try self.stepDone(stmt)
            return sqlite3_last_insert_rowid(self.db)
        }
    }

    public func insertFolders(_ folders: [Folder]) throws {
        try sync {
            for folder in folders {
                let stmt = try self.prepare("INSERT INTO Folder (uid, name, date_created) VALUES (?, ?, ?);")
                defer { sqlite3_finalize(stmt) }
                self.bindInt64(stmt, 1, folder.uid)
                self.bindText(stmt, 2, folder.name)
                self.bindInt64(stmt, 3, Int64(folder.createdAt.timeIntervalSince1970))
                try self.stepDone(stmt)
            }
        }
    }

    public func getAllFolders() throws -> [Folder] {
        try sync {
            let stmt = try self.prepare("SELECT * FROM Folder ORDER BY uid;")
            defer { sqlite3_finalize(stmt) }
            var result = [Folder]()
            while sqlite3_step(stmt) == SQLITE_ROW {
                result.append(self.readFolder(stmt))
            }
            return result
        }
    }

    public func getFoldersWithCounts() throws -> [FolderWithCount] {
        try sync {
            let stmt = try self.prepare("""
                SELECT f.uid, f.name, f.date_created, COUNT(b.uid) AS puzzleCount
                FROM Folder f LEFT JOIN board b ON b.folder_id = f.uid
                GROUP BY f.uid ORDER BY f.uid;
                """)
            defer { sqlite3_finalize(stmt) }
            var result = [FolderWithCount]()
            while sqlite3_step(stmt) == SQLITE_ROW {
                let uid = sqlite3_column_int64(stmt, 0)
                let name = self.str(stmt, 1)
                let created = Date(timeIntervalSince1970: TimeInterval(sqlite3_column_int64(stmt, 2)))
                let count = Int(sqlite3_column_int(stmt, 3))
                result.append(
                    FolderWithCount(
                        folder: Folder(uid: uid, name: name, createdAt: created),
                        puzzleCount: count
                    )
                )
            }
            return result
        }
    }

    public func getFolder(uid: Int64) throws -> Folder? {
        try sync {
            let stmt = try self.prepare("SELECT * FROM Folder WHERE uid = ?;")
            defer { sqlite3_finalize(stmt) }
            self.bindInt64(stmt, 1, uid)
            if sqlite3_step(stmt) == SQLITE_ROW {
                return self.readFolder(stmt)
            }
            return nil
        }
    }

    public func updateFolder(_ folder: Folder) throws {
        try sync {
            let stmt = try self.prepare("UPDATE Folder SET name = ?, date_created = ? WHERE uid = ?;")
            defer { sqlite3_finalize(stmt) }
            self.bindText(stmt, 1, folder.name)
            self.bindInt64(stmt, 2, Int64(folder.createdAt.timeIntervalSince1970))
            self.bindInt64(stmt, 3, folder.uid)
            try self.stepDone(stmt)
        }
    }

    public func deleteFolder(uid: Int64) throws {
        try sync {
            try self.inTransaction {
                // Detach played puzzles before cascade deletes unused ones
                let detach = try self.prepare("""
                    UPDATE board SET folder_id = NULL WHERE folder_id = ?
                    AND EXISTS (SELECT 1 FROM saved_game WHERE board_uid = board.uid);
                    """)
                defer { sqlite3_finalize(detach) }
                self.bindInt64(detach, 1, uid)
                try self.stepDone(detach)

                let del = try self.prepare("DELETE FROM Folder WHERE uid = ?;")
                defer { sqlite3_finalize(del) }
                self.bindInt64(del, 1, uid)
                try self.stepDone(del)
            }
        }
    }

    // MARK: - Board DAO

    public func insertBoard(_ board: SudokuBoard) throws -> Int64 {
        try sync {
            let stmt = try self.prepare("""
                INSERT INTO board (initial_board, solved_board, difficulty, type, folder_id, killer_cages, rating_metadata)
                VALUES (?, ?, ?, ?, ?, ?, ?);
                """)
            defer { sqlite3_finalize(stmt) }
            try self.bindBoard(stmt, board: board)
            try self.stepDone(stmt)
            return sqlite3_last_insert_rowid(self.db)
        }
    }

    public func insertBoards(_ boards: [SudokuBoard]) throws -> [Int64] {
        try sync {
            var ids = [Int64]()
            for board in boards {
                if board.uid != 0 {
                    let stmt = try self.prepare("""
                        INSERT INTO board (uid, initial_board, solved_board, difficulty, type, folder_id, killer_cages, rating_metadata)
                        VALUES (?, ?, ?, ?, ?, ?, ?, ?);
                        """)
                    defer { sqlite3_finalize(stmt) }
                    self.bindInt64(stmt, 1, board.uid)
                    self.bindText(stmt, 2, board.initialBoard)
                    self.bindText(stmt, 3, board.solvedBoard)
                    self.bindInt64(stmt, 4, Int64(board.difficulty.databaseCode))
                    self.bindInt64(stmt, 5, Int64(board.type.databaseCode))
                    self.bindOptInt64(stmt, 6, board.folderId)
                    self.bindOptText(stmt, 7, board.killerCages)
                    self.bindOptText(stmt, 8, board.ratingMetadata.flatMap(RatingMetadata.serialize))
                    try self.stepDone(stmt)
                    ids.append(board.uid)
                } else {
                    ids.append(try self.insertBoard(board))
                }
            }
            return ids
        }
    }

    public func insertBoardsInNewFolder(boards: [SudokuBoard], folder: Folder) throws -> Int64 {
        try sync {
            var folderId: Int64 = 0
            try self.inTransaction {
                folderId = try self.insertFolder(folder)
                for board in boards {
                    var bound = board
                    bound.folderId = folderId
                    _ = try self.insertBoard(bound)
                }
            }
            return folderId
        }
    }

    public func getBoard(uid: Int64) throws -> SudokuBoard? {
        try sync {
            let stmt = try self.prepare("SELECT * FROM board WHERE uid = ?;")
            defer { sqlite3_finalize(stmt) }
            self.bindInt64(stmt, 1, uid)
            if sqlite3_step(stmt) == SQLITE_ROW {
                return try self.readBoard(stmt)
            }
            return nil
        }
    }

    public func getAllBoards() throws -> [SudokuBoard] {
        try sync {
            let stmt = try self.prepare("SELECT * FROM board;")
            defer { sqlite3_finalize(stmt) }
            var result = [SudokuBoard]()
            while sqlite3_step(stmt) == SQLITE_ROW {
                result.append(try self.readBoard(stmt))
            }
            return result
        }
    }

    public func getAllBoardsInFolder(folderUid: Int64) throws -> [SudokuBoard] {
        try sync {
            let stmt = try self.prepare("SELECT * FROM board WHERE folder_id = ? ORDER BY uid;")
            defer { sqlite3_finalize(stmt) }
            self.bindInt64(stmt, 1, folderUid)
            var result = [SudokuBoard]()
            while sqlite3_step(stmt) == SQLITE_ROW {
                result.append(try self.readBoard(stmt))
            }
            return result
        }
    }

    public func getBoardsInFolderWithSaved(folderUid: Int64) throws -> [(SudokuBoard, SavedGame?)] {
        try sync {
            let stmt = try self.prepare("""
                SELECT b.*, s.board_uid AS s_uid, s.current_board AS s_current_board, s.notes AS s_notes,
                       s.timer AS s_timer, s.status AS s_status, s.mistakes AS s_mistakes,
                       s.start_order AS s_start_order, s.streak_interrupted AS s_streak_interrupted,
                       s.last_played AS s_last_played, s.started_at AS s_started_at,
                       s.finished_at AS s_finished_at, s.record_hidden AS s_record_hidden
                FROM board b LEFT JOIN saved_game s ON b.uid = s.board_uid
                WHERE b.folder_id = ? ORDER BY b.uid DESC;
                """)
            defer { sqlite3_finalize(stmt) }
            self.bindInt64(stmt, 1, folderUid)
            var result = [(SudokuBoard, SavedGame?)]()
            while sqlite3_step(stmt) == SQLITE_ROW {
                let board = try self.readBoard(stmt)
                let saved = self.readJoinedSavedGame(stmt)
                result.append((board, saved))
            }
            return result
        }
    }

    public func updateBoard(_ board: SudokuBoard) throws {
        try sync {
            let stmt = try self.prepare("""
                UPDATE board SET initial_board = ?, solved_board = ?, difficulty = ?, type = ?,
                folder_id = ?, killer_cages = ?, rating_metadata = ? WHERE uid = ?;
                """)
            defer { sqlite3_finalize(stmt) }
            try self.bindBoard(stmt, board: board)
            self.bindInt64(stmt, 8, board.uid)
            try self.stepDone(stmt)
        }
    }

    public func findPuzzleMatches(type: GameType, givens: String) throws -> [PuzzleMatch] {
        try sync {
            let stmt = try self.prepare("""
                SELECT b.uid, b.folder_id, b.killer_cages, s.status
                FROM board b LEFT JOIN saved_game s ON b.uid = s.board_uid
                WHERE b.type = ? AND b.initial_board = ? COLLATE NOCASE
                ORDER BY s.last_played DESC, s.start_order DESC, b.uid DESC;
                """)
            defer { sqlite3_finalize(stmt) }
            self.bindInt64(stmt, 1, Int64(type.databaseCode))
            self.bindText(stmt, 2, givens)
            var result = [PuzzleMatch]()
            while sqlite3_step(stmt) == SQLITE_ROW {
                let uid = sqlite3_column_int64(stmt, 0)
                let folderId = self.optInt64(stmt, 1)
                let cages = self.optText(stmt, 2)
                let status: GameStatus? = self.optInt64(stmt, 3).flatMap { GameStatus.fromDatabaseCode(Int($0)) }
                result.append(PuzzleMatch(uid: uid, folderId: folderId, killerCages: cages, status: status))
            }
            return result
        }
    }

    public func removeBoardsFromFolder(folderUid: Int64, ids: [Int64]) throws {
        guard !ids.isEmpty else { return }
        try sync {
            try self.inTransaction {
                for id in ids {
                    let del = try self.prepare("""
                        DELETE FROM board WHERE folder_id = ? AND uid = ?
                        AND NOT EXISTS (SELECT 1 FROM saved_game WHERE board_uid = board.uid);
                        """)
                    defer { sqlite3_finalize(del) }
                    self.bindInt64(del, 1, folderUid)
                    self.bindInt64(del, 2, id)
                    try self.stepDone(del)

                    let move = try self.prepare("UPDATE board SET folder_id = NULL WHERE folder_id = ? AND uid = ?;")
                    defer { sqlite3_finalize(move) }
                    self.bindInt64(move, 1, folderUid)
                    self.bindInt64(move, 2, id)
                    try self.stepDone(move)
                }
            }
        }
    }

    public func moveBoards(source: Int64, destination: Int64?, ids: [Int64]) throws {
        guard !ids.isEmpty else { return }
        try sync {
            try self.inTransaction {
                for id in ids {
                    let stmt = try self.prepare("UPDATE board SET folder_id = ? WHERE folder_id = ? AND uid = ?;")
                    defer { sqlite3_finalize(stmt) }
                    self.bindOptInt64(stmt, 1, destination)
                    self.bindInt64(stmt, 2, source)
                    self.bindInt64(stmt, 3, id)
                    try self.stepDone(stmt)
                }
            }
        }
    }

    // MARK: - SavedGame DAO

    public func getSavedGame(uid: Int64) throws -> SavedGame? {
        try sync {
            let stmt = try self.prepare("SELECT * FROM saved_game WHERE board_uid = ?;")
            defer { sqlite3_finalize(stmt) }
            self.bindInt64(stmt, 1, uid)
            if sqlite3_step(stmt) == SQLITE_ROW {
                return self.readSavedGame(stmt)
            }
            return nil
        }
    }

    public func getAllSavedGames() throws -> [SavedGame] {
        try sync {
            let stmt = try self.prepare("SELECT * FROM saved_game ORDER BY start_order;")
            defer { sqlite3_finalize(stmt) }
            var result = [SavedGame]()
            while sqlite3_step(stmt) == SQLITE_ROW {
                result.append(self.readSavedGame(stmt))
            }
            return result
        }
    }

    public func getSavedWithBoards() throws -> [(SavedGame, SudokuBoard)] {
        try sync {
            let stmt = try self.prepare("""
                SELECT s.*, b.uid AS b_uid, b.initial_board, b.solved_board, b.difficulty AS b_difficulty,
                       b.type AS b_type, b.folder_id, b.killer_cages, b.rating_metadata
                FROM saved_game s JOIN board b ON s.board_uid = b.uid
                ORDER BY s.start_order DESC;
                """)
            defer { sqlite3_finalize(stmt) }
            var result = [(SavedGame, SudokuBoard)]()
            while sqlite3_step(stmt) == SQLITE_ROW {
                let saved = self.readSavedGame(stmt)
                let board = try self.readBoard(stmt, offset: 12)
                result.append((saved, board))
            }
            return result
        }
    }

    public func getGameResults() throws -> [GameResult] {
        try sync {
            let stmt = try self.prepare("SELECT status, streak_interrupted FROM saved_game ORDER BY start_order;")
            defer { sqlite3_finalize(stmt) }
            var result = [GameResult]()
            while sqlite3_step(stmt) == SQLITE_ROW {
                let code = Int(sqlite3_column_int(stmt, 0))
                let status = GameStatus.fromDatabaseCode(code) ?? .inProgress
                let interrupted = sqlite3_column_int(stmt, 1) != 0
                result.append(GameResult(status: status, streakInterrupted: interrupted))
            }
            return result
        }
    }

    public func getLastPlayable(
        limit: Int,
        inFoldersOnly: Bool = false,
        status: GameStatus = .inProgress
    ) throws -> [RecentGame] {
        try sync {
            let sql = """
                SELECT b.uid, s.current_board, b.type, b.difficulty, s.timer, s.last_played
                FROM saved_game s JOIN board b ON s.board_uid = b.uid
                WHERE s.status = ? AND (? = 0 OR b.folder_id IS NOT NULL)
                ORDER BY s.last_played DESC, s.start_order DESC LIMIT ?;
                """
            let stmt = try self.prepare(sql)
            defer { sqlite3_finalize(stmt) }
            self.bindInt64(stmt, 1, Int64(status.databaseCode))
            self.bindInt64(stmt, 2, inFoldersOnly ? 1 : 0)
            self.bindInt64(stmt, 3, Int64(limit))
            var result = [RecentGame]()
            while sqlite3_step(stmt) == SQLITE_ROW {
                let uid = sqlite3_column_int64(stmt, 0)
                let board = self.str(stmt, 1)
                let type = GameType.fromDatabaseCode(Int(sqlite3_column_int(stmt, 2)))
                let diff = GameDifficulty.fromDatabaseCode(Int(sqlite3_column_int(stmt, 3)))
                let timer = sqlite3_column_int64(stmt, 4)
                let lastPlayed = self.optInt64(stmt, 5).map { Date(timeIntervalSince1970: TimeInterval($0)) }
                result.append(
                    RecentGame(uid: uid, currentBoard: board, type: type, difficulty: diff, timer: timer, lastPlayed: lastPlayed)
                )
            }
            return result
        }
    }

    public func getRecords(
        difficulty: GameDifficulty?,
        type: GameType?,
        limit: Int
    ) throws -> [Record] {
        try sync {
            let diffCode = difficulty?.databaseCode
            let typeCode = type?.databaseCode
            let stmt = try self.prepare("""
                SELECT s.board_uid, b.type, b.difficulty, s.finished_at, s.timer
                FROM saved_game s JOIN board b ON b.uid = s.board_uid
                WHERE s.status = ? AND s.record_hidden = 0
                  AND (? IS NULL OR b.difficulty = ?)
                  AND (? IS NULL OR b.type = ?)
                ORDER BY s.timer, s.start_order LIMIT ?;
                """)
            defer { sqlite3_finalize(stmt) }
            self.bindInt64(stmt, 1, Int64(GameStatus.won.databaseCode))
            self.bindOptInt64(stmt, 2, diffCode.map(Int64.init))
            self.bindOptInt64(stmt, 3, diffCode.map(Int64.init))
            self.bindOptInt64(stmt, 4, typeCode.map(Int64.init))
            self.bindOptInt64(stmt, 5, typeCode.map(Int64.init))
            self.bindInt64(stmt, 6, Int64(limit))
            var result = [Record]()
            while sqlite3_step(stmt) == SQLITE_ROW {
                let boardUid = sqlite3_column_int64(stmt, 0)
                let gType = GameType.fromDatabaseCode(Int(sqlite3_column_int(stmt, 1)))
                let gDiff = GameDifficulty.fromDatabaseCode(Int(sqlite3_column_int(stmt, 2)))
                let date = self.optInt64(stmt, 3).map { Date(timeIntervalSince1970: TimeInterval($0)) }
                let time = sqlite3_column_int64(stmt, 4)
                result.append(Record(boardUid: boardUid, type: gType, difficulty: gDiff, date: date, time: time))
            }
            return result
        }
    }

    public func getRecordTimes(
        difficulty: GameDifficulty?,
        type: GameType?
    ) throws -> RecordTimes? {
        try sync {
            let diffCode = difficulty?.databaseCode
            let typeCode = type?.databaseCode
            let stmt = try self.prepare("""
                SELECT MIN(s.timer), CAST(AVG(s.timer) AS INTEGER)
                FROM saved_game s JOIN board b ON b.uid = s.board_uid
                WHERE s.status = ? AND s.record_hidden = 0
                  AND (? IS NULL OR b.difficulty = ?)
                  AND (? IS NULL OR b.type = ?)
                GROUP BY s.status;
                """)
            defer { sqlite3_finalize(stmt) }
            self.bindInt64(stmt, 1, Int64(GameStatus.won.databaseCode))
            self.bindOptInt64(stmt, 2, diffCode.map(Int64.init))
            self.bindOptInt64(stmt, 3, diffCode.map(Int64.init))
            self.bindOptInt64(stmt, 4, typeCode.map(Int64.init))
            self.bindOptInt64(stmt, 5, typeCode.map(Int64.init))
            if sqlite3_step(stmt) == SQLITE_ROW, self.optInt64(stmt, 0) != nil {
                let best = sqlite3_column_int64(stmt, 0)
                let avg = sqlite3_column_int64(stmt, 1)
                return RecordTimes(best: best, average: avg)
            }
            return nil
        }
    }

    public func hideRecord(uid: Int64) throws {
        try sync {
            let stmt = try self.prepare("UPDATE saved_game SET record_hidden = 1 WHERE board_uid = ? AND status = ?;")
            defer { sqlite3_finalize(stmt) }
            self.bindInt64(stmt, 1, uid)
            self.bindInt64(stmt, 2, Int64(GameStatus.won.databaseCode))
            try self.stepDone(stmt)
        }
    }

    public func saveGame(_ game: SavedGame) throws {
        try sync {
            try self.inTransaction {
                if let previous = try self.getSavedGame(uid: game.uid) {
                    if !previous.status.isFinished {
                        var updated = game
                        updated.startedAt = previous.startedAt
                        updated.startOrder = previous.startOrder
                        updated.streakInterrupted = previous.streakInterrupted
                        try self.updateSavedGame(updated)
                    }
                } else {
                    // Interrupt existing in-progress streaks
                    let interrupt = try self.prepare(
                        "UPDATE saved_game SET streak_interrupted = 1 WHERE status = ? AND streak_interrupted = 0;"
                    )
                    defer { sqlite3_finalize(interrupt) }
                    self.bindInt64(interrupt, 1, Int64(GameStatus.inProgress.databaseCode))
                    try self.stepDone(interrupt)

                    let nextOrder = try self.nextStartOrder()
                    var inserted = game
                    inserted.startOrder = nextOrder
                    try self.insertSavedGame(inserted)
                }
            }
        }
    }

    public func restoreSavedGames(_ games: [SavedGame]) throws {
        try sync {
            for game in games {
                try self.insertSavedGame(game)
            }
        }
    }

    private func insertSavedGame(_ game: SavedGame) throws {
        let stmt = try self.prepare("""
            INSERT INTO saved_game
                (board_uid, current_board, notes, timer, status, mistakes, start_order,
                 streak_interrupted, last_played, started_at, finished_at, record_hidden)
            VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?);
            """)
        defer { sqlite3_finalize(stmt) }
        try bindSavedGame(stmt, game: game)
        try stepDone(stmt)
    }

    private func updateSavedGame(_ game: SavedGame) throws {
        let stmt = try self.prepare("""
            UPDATE saved_game SET
                current_board = ?, notes = ?, timer = ?, status = ?, mistakes = ?,
                start_order = ?, streak_interrupted = ?, last_played = ?, started_at = ?,
                finished_at = ?, record_hidden = ?
            WHERE board_uid = ?;
            """)
        defer { sqlite3_finalize(stmt) }
        bindText(stmt, 1, game.currentBoard)
        bindText(stmt, 2, game.notes)
        bindInt64(stmt, 3, game.timer)
        bindInt64(stmt, 4, Int64(game.status.databaseCode))
        bindInt64(stmt, 5, Int64(game.mistakes))
        bindInt64(stmt, 6, game.startOrder)
        bindInt64(stmt, 7, game.streakInterrupted ? 1 : 0)
        bindOptInt64(stmt, 8, game.lastPlayed.map { Int64($0.timeIntervalSince1970) })
        bindOptInt64(stmt, 9, game.startedAt.map { Int64($0.timeIntervalSince1970) })
        bindOptInt64(stmt, 10, game.finishedAt.map { Int64($0.timeIntervalSince1970) })
        bindInt64(stmt, 11, game.recordHidden ? 1 : 0)
        bindInt64(stmt, 12, game.uid)
        try stepDone(stmt)
    }

    private func nextStartOrder() throws -> Int64 {
        let stmt = try prepare("SELECT COALESCE(MAX(start_order), 0) + 1 FROM saved_game WHERE start_order > 0;")
        defer { sqlite3_finalize(stmt) }
        if sqlite3_step(stmt) == SQLITE_ROW {
            return sqlite3_column_int64(stmt, 0)
        }
        return 1
    }

    // MARK: - DatabaseRepository snapshot / restore / clear

    public func snapshot() throws -> BackupData {
        try sync {
            var backup: BackupData!
            try self.inTransaction {
                backup = BackupData(
                    appVersionName: "1.0.0",
                    appVersionCode: 1,
                    backupSchemeVersion: backupSchemeVersion,
                    createdAt: Int64(Date().timeIntervalSince1970),
                    boards: try self.getAllBoards(),
                    folders: try self.getAllFolders(),
                    savedGames: try self.getAllSavedGames().map { $0.toBackup() },
                    settings: nil
                )
            }
            return backup
        }
    }

    public func clearHistory() throws {
        try sync {
            try self.inTransaction {
                // Run before clearSavedGames so standalone boards can still be identified by their saves
                try self.exec("DELETE FROM board WHERE folder_id IS NULL AND uid IN (SELECT board_uid FROM saved_game);")
                try self.exec("DELETE FROM saved_game;")
            }
        }
    }

    public func restore(_ backup: BackupData) throws {
        try sync {
            try self.inTransaction {
                try self.exec("DELETE FROM saved_game;")
                try self.exec("DELETE FROM board;")
                try self.exec("DELETE FROM Folder;")
                try self.exec("DELETE FROM sqlite_sequence WHERE name IN ('board', 'Folder');")
                try self.insertFolders(backup.folders)
                _ = try self.insertBoards(backup.boards)
                try self.restoreSavedGames(backup.savedGames.map { $0.toSavedGame() })
            }
        }
    }

    // MARK: - Low-level SQLite helpers

    private func sync<T>(_ body: () throws -> T) rethrows -> T {
        try queue.sync {
            try body()
        }
    }

    private func inTransaction(_ body: () throws -> Void) throws {
        try exec("BEGIN IMMEDIATE TRANSACTION;")
        do {
            try body()
            try exec("COMMIT;")
        } catch {
            try? exec("ROLLBACK;")
            throw error
        }
    }

    private func exec(_ sql: String) throws {
        var errMsg: UnsafeMutablePointer<CChar>?
        let rc = sqlite3_exec(db, sql, nil, nil, &errMsg)
        if rc != SQLITE_OK {
            let msg = errMsg.map { String(cString: $0) } ?? "SQLite error \(rc)"
            if let errMsg = errMsg { sqlite3_free(errMsg) }
            throw DatabaseError(message: msg)
        }
    }

    private func prepare(_ sql: String) throws -> OpaquePointer {
        var stmt: OpaquePointer?
        let rc = sqlite3_prepare_v2(db, sql, -1, &stmt, nil)
        guard rc == SQLITE_OK, let prepared = stmt else {
            let msg = db.map { String(cString: sqlite3_errmsg($0)) } ?? "Prepare failed"
            throw DatabaseError(message: msg)
        }
        return prepared
    }

    private func stepDone(_ stmt: OpaquePointer) throws {
        let rc = sqlite3_step(stmt)
        if rc != SQLITE_DONE && rc != SQLITE_ROW {
            let msg = db.map { String(cString: sqlite3_errmsg($0)) } ?? "Step failed"
            throw DatabaseError(message: msg)
        }
    }

    private func tableExists(_ name: String) throws -> Bool {
        let stmt = try prepare("SELECT 1 FROM sqlite_master WHERE type='table' AND name=?;")
        defer { sqlite3_finalize(stmt) }
        bindText(stmt, 1, name)
        return sqlite3_step(stmt) == SQLITE_ROW
    }

    private func bindText(_ stmt: OpaquePointer, _ idx: Int32, _ value: String) {
        sqlite3_bind_text(stmt, idx, value, -1, SQLITE_TRANSIENT)
    }

    private func bindOptText(_ stmt: OpaquePointer, _ idx: Int32, _ value: String?) {
        if let value = value {
            bindText(stmt, idx, value)
        } else {
            sqlite3_bind_null(stmt, idx)
        }
    }

    private func bindInt64(_ stmt: OpaquePointer, _ idx: Int32, _ value: Int64) {
        sqlite3_bind_int64(stmt, idx, value)
    }

    private func bindOptInt64(_ stmt: OpaquePointer, _ idx: Int32, _ value: Int64?) {
        if let value = value {
            sqlite3_bind_int64(stmt, idx, value)
        } else {
            sqlite3_bind_null(stmt, idx)
        }
    }

    private func bindBoard(_ stmt: OpaquePointer, board: SudokuBoard) throws {
        bindText(stmt, 1, board.initialBoard)
        bindText(stmt, 2, board.solvedBoard)
        bindInt64(stmt, 3, Int64(board.difficulty.databaseCode))
        bindInt64(stmt, 4, Int64(board.type.databaseCode))
        bindOptInt64(stmt, 5, board.folderId)
        bindOptText(stmt, 6, board.killerCages)
        bindOptText(stmt, 7, board.ratingMetadata.flatMap(RatingMetadata.serialize))
    }

    private func bindSavedGame(_ stmt: OpaquePointer, game: SavedGame) throws {
        bindInt64(stmt, 1, game.uid)
        bindText(stmt, 2, game.currentBoard)
        bindText(stmt, 3, game.notes)
        bindInt64(stmt, 4, game.timer)
        bindInt64(stmt, 5, Int64(game.status.databaseCode))
        bindInt64(stmt, 6, Int64(game.mistakes))
        bindInt64(stmt, 7, game.startOrder)
        bindInt64(stmt, 8, game.streakInterrupted ? 1 : 0)
        bindOptInt64(stmt, 9, game.lastPlayed.map { Int64($0.timeIntervalSince1970) })
        bindOptInt64(stmt, 10, game.startedAt.map { Int64($0.timeIntervalSince1970) })
        bindOptInt64(stmt, 11, game.finishedAt.map { Int64($0.timeIntervalSince1970) })
        bindInt64(stmt, 12, game.recordHidden ? 1 : 0)
    }

    private func col(_ stmt: OpaquePointer, _ name: String) -> Int32 {
        let count = sqlite3_column_count(stmt)
        for i in 0..<count {
            if let cName = sqlite3_column_name(stmt, i), String(cString: cName) == name {
                return i
            }
        }
        return -1
    }

    private func str(_ stmt: OpaquePointer, _ index: Int32) -> String {
        guard index >= 0, let cStr = sqlite3_column_text(stmt, index) else { return "" }
        return String(cString: cStr)
    }

    private func optText(_ stmt: OpaquePointer, _ index: Int32) -> String? {
        guard index >= 0, sqlite3_column_type(stmt, index) != SQLITE_NULL else { return nil }
        return str(stmt, index)
    }

    private func optInt64(_ stmt: OpaquePointer, _ index: Int32) -> Int64? {
        guard index >= 0, sqlite3_column_type(stmt, index) != SQLITE_NULL else { return nil }
        return sqlite3_column_int64(stmt, index)
    }

    private func readFolder(_ stmt: OpaquePointer) -> Folder {
        Folder(
            uid: sqlite3_column_int64(stmt, col(stmt, "uid")),
            name: str(stmt, col(stmt, "name")),
            createdAt: Date(timeIntervalSince1970: TimeInterval(sqlite3_column_int64(stmt, col(stmt, "date_created"))))
        )
    }

    private func readBoard(_ stmt: OpaquePointer, offset: Int32 = 0) throws -> SudokuBoard {
        let uid = sqlite3_column_int64(stmt, offset + col(stmt, "uid"))
        let initial = str(stmt, offset + col(stmt, "initial_board"))
        let solved = str(stmt, offset + col(stmt, "solved_board"))
        let difficulty = GameDifficulty.fromDatabaseCode(Int(sqlite3_column_int(stmt, offset + col(stmt, "difficulty"))))
        let type = GameType.fromDatabaseCode(Int(sqlite3_column_int(stmt, offset + col(stmt, "type"))))
        let folderId = optInt64(stmt, offset + col(stmt, "folder_id"))
        let cages = optText(stmt, offset + col(stmt, "killer_cages"))
        let ratingJSON = optText(stmt, offset + col(stmt, "rating_metadata"))
        let metadata: RatingMetadata?
        if let json = ratingJSON {
            metadata = try? RatingMetadata.deserialize(json)
        } else {
            metadata = nil
        }
        return SudokuBoard(
            uid: uid,
            initialBoard: initial,
            solvedBoard: solved,
            difficulty: difficulty,
            type: type,
            folderId: folderId,
            killerCages: cages,
            ratingMetadata: metadata
        )
    }

    private func readSavedGame(_ stmt: OpaquePointer, offset: Int32 = 0) -> SavedGame {
        let uid = sqlite3_column_int64(stmt, offset + col(stmt, "board_uid"))
        let current = str(stmt, offset + col(stmt, "current_board"))
        let notes = str(stmt, offset + col(stmt, "notes"))
        let timer = sqlite3_column_int64(stmt, offset + col(stmt, "timer"))
        let statusCode = Int(sqlite3_column_int(stmt, offset + col(stmt, "status")))
        let status = GameStatus.fromDatabaseCode(statusCode) ?? .inProgress
        let mistakes = Int(sqlite3_column_int(stmt, offset + col(stmt, "mistakes")))
        let startOrder = sqlite3_column_int64(stmt, offset + col(stmt, "start_order"))
        let interrupted = sqlite3_column_int(stmt, offset + col(stmt, "streak_interrupted")) != 0
        let lastPlayed = optInt64(stmt, offset + col(stmt, "last_played")).map { Date(timeIntervalSince1970: TimeInterval($0)) }
        let startedAt = optInt64(stmt, offset + col(stmt, "started_at")).map { Date(timeIntervalSince1970: TimeInterval($0)) }
        let finishedAt = optInt64(stmt, offset + col(stmt, "finished_at")).map { Date(timeIntervalSince1970: TimeInterval($0)) }
        let recordHidden = sqlite3_column_int(stmt, offset + col(stmt, "record_hidden")) != 0
        return SavedGame(
            uid: uid,
            currentBoard: current,
            notes: notes,
            timer: timer,
            status: status,
            mistakes: mistakes,
            startOrder: startOrder,
            streakInterrupted: interrupted,
            lastPlayed: lastPlayed,
            startedAt: startedAt,
            finishedAt: finishedAt,
            recordHidden: recordHidden
        )
    }

    private func readJoinedSavedGame(_ stmt: OpaquePointer) -> SavedGame? {
        guard sqlite3_column_type(stmt, col(stmt, "s_uid")) != SQLITE_NULL else { return nil }
        return SavedGame(
            uid: sqlite3_column_int64(stmt, col(stmt, "s_uid")),
            currentBoard: str(stmt, col(stmt, "s_current_board")),
            notes: str(stmt, col(stmt, "s_notes")),
            timer: sqlite3_column_int64(stmt, col(stmt, "s_timer")),
            status: GameStatus.fromDatabaseCode(Int(sqlite3_column_int(stmt, col(stmt, "s_status")))) ?? .inProgress,
            mistakes: Int(sqlite3_column_int(stmt, col(stmt, "s_mistakes"))),
            startOrder: sqlite3_column_int64(stmt, col(stmt, "s_start_order")),
            streakInterrupted: sqlite3_column_int(stmt, col(stmt, "s_streak_interrupted")) != 0,
            lastPlayed: optInt64(stmt, col(stmt, "s_last_played")).map { Date(timeIntervalSince1970: TimeInterval($0)) },
            startedAt: optInt64(stmt, col(stmt, "s_started_at")).map { Date(timeIntervalSince1970: TimeInterval($0)) },
            finishedAt: optInt64(stmt, col(stmt, "s_finished_at")).map { Date(timeIntervalSince1970: TimeInterval($0)) },
            recordHidden: sqlite3_column_int(stmt, col(stmt, "s_record_hidden")) != 0
        )
    }
}

public struct DatabaseError: Error, LocalizedError, CustomStringConvertible {
    public let message: String
    public init(message: String) {
        self.message = message
    }
    public var errorDescription: String? { message }
    public var description: String { "DatabaseError: \(message)" }
}
