// SPDX-License-Identifier: GPL-3.0-only
import XCTest
@testable import LibreSudokuCore

final class DatabaseAndBackupTests: XCTestCase {
    func testDirectoryLifecycleAndCascadeProtection() throws {
        let db = try AppDatabase.inMemory()
        let folderId = try db.insertFolder(Folder(uid: 0, name: "Classics", createdAt: Date()))
        XCTAssertEqual(try db.getFoldersWithCounts().first?.puzzleCount, 0)

        let playedId = try db.insertBoard(SudokuBoard(
            uid: 0,
            initialBoard: "530070000600195000098000060800060003400803001700020006060000280000419005000080079",
            solvedBoard: "",
            difficulty: .easy,
            type: .default9x9,
            folderId: folderId
        ))
        let unplayedId = try db.insertBoard(SudokuBoard(
            uid: 0,
            initialBoard: "530070000600195000098000060800060003400803001700020006060000280000419005000080079",
            solvedBoard: "",
            difficulty: .moderate,
            type: .default9x9,
            folderId: folderId
        ))
        XCTAssertEqual(try db.getFoldersWithCounts().first?.puzzleCount, 2)

        // Save played game
        try db.saveGame(SavedGame(
            uid: playedId,
            currentBoard: "530070000600195000098000060800060003400803001700020006060000280000419005000080079",
            notes: "",
            timer: 120,
            status: .inProgress
        ))

        // Deleting folder detaches played board and deletes unplayed one
        try db.deleteFolder(uid: folderId)
        XCTAssertNil(try db.getFolder(uid: folderId))
        XCTAssertNotNil(try db.getBoard(uid: playedId))
        XCTAssertNil(try db.getBoard(uid: unplayedId))
        XCTAssertNil(try db.getBoard(uid: playedId)?.folderId)
    }

    func testBoardOperationsAndMatchSearch() throws {
        let db = try AppDatabase.inMemory()
        let folderA = try db.insertFolder(Folder(uid: 0, name: "A"))
        let folderB = try db.insertFolder(Folder(uid: 0, name: "B"))
        let givens = "530070000600195000098000060800060003400803001700020006060000280000419005000080079"
        let id1 = try db.insertBoard(SudokuBoard(uid: 0, initialBoard: givens, solvedBoard: "", difficulty: .easy, type: .default9x9, folderId: folderA))
        let id2 = try db.insertBoard(SudokuBoard(uid: 0, initialBoard: givens, solvedBoard: "", difficulty: .easy, type: .default9x9, folderId: folderA))

        XCTAssertEqual(try db.getAllBoardsInFolder(folderUid: folderA).count, 2)

        // Move id1 to folderB
        try db.moveBoards(source: folderA, destination: folderB, ids: [id1])
        XCTAssertEqual(try db.getAllBoardsInFolder(folderUid: folderA).map(\.uid), [id2])
        XCTAssertEqual(try db.getAllBoardsInFolder(folderUid: folderB).map(\.uid), [id1])

        // Remove id2 (unplayed -> deleted) and id1 (played -> detached to null folder)
        try db.saveGame(SavedGame(uid: id1, currentBoard: givens, notes: "", timer: 30, status: .inProgress))
        try db.removeBoardsFromFolder(folderUid: folderA, ids: [id2])
        XCTAssertNil(try db.getBoard(uid: id2))
        try db.removeBoardsFromFolder(folderUid: folderB, ids: [id1])
        XCTAssertNotNil(try db.getBoard(uid: id1))
        XCTAssertNil(try db.getBoard(uid: id1)?.folderId)

        let matches = try db.findPuzzleMatches(type: .default9x9, givens: givens)
        XCTAssertEqual(matches.count, 1)
        XCTAssertEqual(matches.first?.status, .inProgress)
    }

    func testSavedGameStreakInterruptionAndRecordsVisibility() throws {
        let db = try AppDatabase.inMemory()
        let givens = "530070000600195000098000060800060003400803001700020006060000280000419005000080079"
        let b1 = try db.insertBoard(SudokuBoard(uid: 0, initialBoard: givens, solvedBoard: "", difficulty: .easy, type: .default9x9))
        let b2 = try db.insertBoard(SudokuBoard(uid: 0, initialBoard: givens, solvedBoard: "", difficulty: .easy, type: .default9x9))
        let b3 = try db.insertBoard(SudokuBoard(uid: 0, initialBoard: givens, solvedBoard: "", difficulty: .easy, type: .default9x9))

        // Start b1, finish won
        try db.saveGame(SavedGame(uid: b1, currentBoard: givens, notes: "", timer: 100, status: .inProgress))
        try db.saveGame(SavedGame(uid: b1, currentBoard: givens, notes: "", timer: 95, status: .won, finishedAt: Date()))

        // Start b2 before finishing -> interrupts b1? Wait b1 was already finished! Actually starting b2 interrupts b1 only if b1 inProgress
        // Start b2 in progress
        try db.saveGame(SavedGame(uid: b2, currentBoard: givens, notes: "", timer: 50, status: .inProgress))
        // Start b3 in progress while b2 is still in progress -> interrupts b2
        try db.saveGame(SavedGame(uid: b3, currentBoard: givens, notes: "", timer: 40, status: .inProgress))

        let results = try db.getGameResults()
        XCTAssertEqual(results.count, 3)
        XCTAssertEqual(results[0].status, .won)
        XCTAssertFalse(results[0].streakInterrupted)
        XCTAssertEqual(results[1].status, .inProgress)
        XCTAssertTrue(results[1].streakInterrupted)
        XCTAssertEqual(results[2].status, .inProgress)
        XCTAssertFalse(results[2].streakInterrupted)

        // Late save on finished game must not reopen it
        try db.saveGame(SavedGame(uid: b1, currentBoard: givens, notes: "", timer: 999, status: .inProgress))
        XCTAssertEqual(try db.getSavedGame(uid: b1)?.status, .won)
        XCTAssertEqual(try db.getSavedGame(uid: b1)?.timer, 95)

        // Records & hideRecord
        let records = try db.getRecords(difficulty: .easy, type: .default9x9, limit: 5)
        XCTAssertEqual(records.count, 1)
        XCTAssertEqual(try db.getRecordTimes(difficulty: .easy, type: .default9x9)?.best, 95)

        try db.hideRecord(uid: b1)
        XCTAssertTrue(try db.getRecords(difficulty: .easy, type: .default9x9, limit: 5).isEmpty)
        XCTAssertNil(try db.getRecordTimes(difficulty: .easy, type: .default9x9))
        // History still preserves the win
        XCTAssertEqual(try db.getSavedGame(uid: b1)?.status, .won)
    }

    func testBackupCreateRestoreAndLegacyV1V2Decode() throws {
        let db = try AppDatabase.inMemory()
        let settings = SettingsStore(suiteName: "test-backup-settings-\(UUID().uuidString)")
        let theme = ThemeSettingsStore(suiteName: "test-backup-theme-\(UUID().uuidString)")
        settings.fontSize = 2
        theme.darkTheme = 2
        theme.themePaletteStyle = 3

        let folderId = try db.insertFolder(Folder(uid: 0, name: "MyPuzzles", createdAt: Date(timeIntervalSince1970: 1700000000)))
        let givens = "530070000600195000098000060800060003400803001700020006060000280000419005000080079"
        let boardId = try db.insertBoard(SudokuBoard(
            uid: 0,
            initialBoard: givens,
            solvedBoard: "",
            difficulty: .easy,
            type: .default9x9,
            folderId: folderId
        ))
        try db.saveGame(SavedGame(uid: boardId, currentBoard: givens, notes: "0,1,3;", timer: 88, status: .won, finishedAt: Date()))

        let create = CreateBackupUseCase(database: db, settings: settings, themeSettings: theme)
        let json = try create(includeSettings: true, skipIfEmpty: true)
        XCTAssertNotNil(json)

        let decoded = try decodeBackup(json!)
        XCTAssertEqual(decoded.backupSchemeVersion, backupSchemeVersion)
        XCTAssertEqual(decoded.boards.count, 1)
        XCTAssertEqual(decoded.folders.count, 1)
        XCTAssertEqual(decoded.savedGames.count, 1)
        XCTAssertEqual(decoded.settings?.fontSize, 2)

        // Restore into fresh DB
        let db2 = try AppDatabase.inMemory()
        try db2.restore(decoded)
        XCTAssertEqual(try db2.getAllBoards().count, 1)
        XCTAssertEqual(try db2.getAllFolders().count, 1)
        XCTAssertEqual(try db2.getSavedGame(uid: boardId)?.status, .won)

        // Legacy v1 with legacy records merged
        let legacyV1 = """
        {
          "appVersionName": "0.8.0",
          "appVersionCode": 8,
          "backupSchemeVersion": 1,
          "createdAt": 1700000000,
          "boards": [
            {"uid": 1, "initialBoard": "\(givens)", "solvedBoard": "534678912672195348198342567859761423426853791713924856961537284287419635345286179", "difficulty": "Easy", "type": "Default9x9", "folderId": null, "killerCages": null, "ratingMetadata": null}
          ],
          "folders": [],
          "savedGames": [
            {"uid": 1, "currentBoard": "534678912672195348198342567859761423426853791713924856961537284287419635345286179", "notes": "", "timer": 120, "mistakes": 0, "completed": true, "giveUp": false, "canContinue": false, "lastPlayed": 1700000000, "startedAt": 1699999900, "finishedAt": 1700000000}
          ],
          "records": [
            {"board_uid": 1, "time": 111, "date": 1700000050}
          ]
        }
        """
        let migrated = try decodeBackup(legacyV1)
        XCTAssertEqual(migrated.backupSchemeVersion, backupSchemeVersion)
        XCTAssertEqual(migrated.savedGames.first?.status, .won)
        XCTAssertEqual(migrated.savedGames.first?.timer, 111)
        XCTAssertEqual(migrated.savedGames.first?.recordHidden, false)

        XCTAssertThrowsError(try decodeBackup("{\"backupSchemeVersion\": 99, \"boards\": [], \"savedGames\": []}"))
    }

    func testBackupFileManagerAutoBackupPruning() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("ls-backup-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }

        let manager = BackupFileManager()
        for _ in 0..<3 {
            _ = try manager.writeAutoBackup(json: "{}", directory: dir, maxKeep: 5)
            Thread.sleep(forTimeInterval: 1.05)
        }
        let filesBefore = try FileManager.default.contentsOfDirectory(atPath: dir.path)
        XCTAssertGreaterThanOrEqual(filesBefore.count, 3)
        manager.pruneAutoBackups(in: dir, maxKeep: 1)
        let filesAfter = try FileManager.default.contentsOfDirectory(atPath: dir.path)
        XCTAssertEqual(filesAfter.count, 1)
    }
}
