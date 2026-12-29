// SPDX-License-Identifier: GPL-3.0-only
import Foundation

public let backupSchemeVersion = 3

public struct SavedGameBackup: Codable, Equatable, Hashable, Sendable {
    public let uid: Int64
    public let currentBoard: String
    public let notes: String
    public let timer: Int64
    public let status: GameStatus
    public let mistakes: Int
    public let startOrder: Int64
    public let streakInterrupted: Bool
    public let lastPlayed: Int64?
    public let startedAt: Int64?
    public let finishedAt: Int64?
    public let recordHidden: Bool

    public init(
        uid: Int64,
        currentBoard: String,
        notes: String,
        timer: Int64,
        status: GameStatus,
        mistakes: Int,
        startOrder: Int64,
        streakInterrupted: Bool,
        lastPlayed: Int64?,
        startedAt: Int64?,
        finishedAt: Int64?,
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

    public func toSavedGame() -> SavedGame {
        SavedGame(
            uid: uid,
            currentBoard: currentBoard,
            notes: notes,
            timer: timer,
            status: status,
            mistakes: mistakes,
            startOrder: startOrder,
            streakInterrupted: streakInterrupted,
            lastPlayed: lastPlayed.map { Date(timeIntervalSince1970: TimeInterval($0)) },
            startedAt: startedAt.map { Date(timeIntervalSince1970: TimeInterval($0)) },
            finishedAt: finishedAt.map { Date(timeIntervalSince1970: TimeInterval($0)) },
            recordHidden: recordHidden
        )
    }
}

public extension SavedGame {
    func toBackup() -> SavedGameBackup {
        SavedGameBackup(
            uid: uid,
            currentBoard: currentBoard,
            notes: notes,
            timer: timer,
            status: status,
            mistakes: mistakes,
            startOrder: startOrder,
            streakInterrupted: streakInterrupted,
            lastPlayed: lastPlayed.map { Int64($0.timeIntervalSince1970) },
            startedAt: startedAt.map { Int64($0.timeIntervalSince1970) },
            finishedAt: finishedAt.map { Int64($0.timeIntervalSince1970) },
            recordHidden: recordHidden
        )
    }
}

public struct LegacySavedGame: Codable, Equatable, Sendable {
    public let uid: Int64
    public let currentBoard: String
    public let notes: String
    public let timer: Int64
    public let mistakes: Int
    public let completed: Bool
    public let giveUp: Bool
    public let canContinue: Bool
    public let lastPlayed: Int64?
    public let startedAt: Int64?
    public let finishedAt: Int64?

    public init(
        uid: Int64,
        currentBoard: String,
        notes: String,
        timer: Int64,
        mistakes: Int = 0,
        completed: Bool = false,
        giveUp: Bool = false,
        canContinue: Bool = true,
        lastPlayed: Int64? = nil,
        startedAt: Int64? = nil,
        finishedAt: Int64? = nil
    ) {
        self.uid = uid
        self.currentBoard = currentBoard
        self.notes = notes
        self.timer = timer
        self.mistakes = mistakes
        self.completed = completed
        self.giveUp = giveUp
        self.canContinue = canContinue
        self.lastPlayed = lastPlayed
        self.startedAt = startedAt
        self.finishedAt = finishedAt
    }

    public func migrate(
        solution: String,
        hasRecord: Bool,
        startOrder: Int64,
        latest: Bool
    ) -> SavedGameBackup {
        let incomplete = currentBoard.contains { SudokuParser.emptySeparators.contains($0) } ||
            (!solution.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
             !solution.contains("0") &&
             solution.lowercased() != currentBoard.lowercased())
        let status: GameStatus
        if giveUp {
            status = .lost
        } else if canContinue || !completed {
            status = .inProgress
        } else if incomplete && !hasRecord {
            status = .inProgress
        } else {
            status = .won
        }
        return SavedGameBackup(
            uid: uid,
            currentBoard: currentBoard,
            notes: notes,
            timer: timer,
            status: status,
            mistakes: mistakes,
            startOrder: startOrder,
            streakInterrupted: status == .inProgress && (completed || !latest),
            lastPlayed: lastPlayed,
            startedAt: startedAt,
            finishedAt: status.isFinished ? finishedAt : nil
        )
    }
}

public struct BackupFile<T: Codable & Sendable>: Codable, Sendable {
    public let appVersionName: String
    public let appVersionCode: Int
    public let backupSchemeVersion: Int
    public let createdAt: Int64
    public let boards: [SudokuBoard]
    public let folders: [Folder]
    public let savedGames: [T]
    public let settings: SettingsBackup?

    public init(
        appVersionName: String,
        appVersionCode: Int,
        backupSchemeVersion: Int = backupSchemeVersion,
        createdAt: Int64,
        boards: [SudokuBoard],
        folders: [Folder] = [],
        savedGames: [T],
        settings: SettingsBackup? = nil
    ) {
        self.appVersionName = appVersionName
        self.appVersionCode = appVersionCode
        self.backupSchemeVersion = backupSchemeVersion
        self.createdAt = createdAt
        self.boards = boards
        self.folders = folders
        self.savedGames = savedGames
        self.settings = settings
    }

    enum CodingKeys: String, CodingKey {
        case appVersionName, appVersionCode, backupSchemeVersion, createdAt, boards, folders, savedGames, settings
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        appVersionName = try c.decodeIfPresent(String.self, forKey: .appVersionName) ?? "1.0.0"
        appVersionCode = try c.decodeIfPresent(Int.self, forKey: .appVersionCode) ?? 1
        backupSchemeVersion = try c.decodeIfPresent(Int.self, forKey: .backupSchemeVersion) ?? 1
        createdAt = try c.decodeIfPresent(Int64.self, forKey: .createdAt) ?? 0
        boards = try c.decode([SudokuBoard].self, forKey: .boards)
        folders = try c.decodeIfPresent([Folder].self, forKey: .folders) ?? []
        savedGames = try c.decode([T].self, forKey: .savedGames)
        settings = try c.decodeIfPresent(SettingsBackup.self, forKey: .settings)
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(appVersionName, forKey: .appVersionName)
        try c.encode(appVersionCode, forKey: .appVersionCode)
        try c.encode(backupSchemeVersion, forKey: .backupSchemeVersion)
        try c.encode(createdAt, forKey: .createdAt)
        try c.encode(boards, forKey: .boards)
        try c.encode(folders, forKey: .folders)
        try c.encode(savedGames, forKey: .savedGames)
        try c.encodeIfPresent(settings, forKey: .settings)
    }

    public static var regexAuto: NSRegularExpression {
        try! NSRegularExpression(pattern: #"LibreSudoku-AutoBackup-\d+-\d+-\d+--\d+-\d+-\d+.json"#)
    }

    public static var nameManual: String {
        "LibreSudoku-Backup-\(Self.timestampString())"
    }

    public static var nameAuto: String {
        "LibreSudoku-AutoBackup-\(Self.timestampString())"
    }

    private static func timestampString() -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd--HH-mm-ss"
        return formatter.string(from: Date())
    }
}

public typealias BackupData = BackupFile<SavedGameBackup>

private struct LegacyRecord: Codable {
    let boardUid: Int64
    let time: Int64
    let date: Int64

    enum CodingKeys: String, CodingKey {
        case boardUid = "board_uid"
        case time
        case date
    }
}

public func decodeBackup(_ source: String) throws -> BackupData {
    guard let data = source.data(using: .utf8) else {
        throw IllegalArgumentException("Invalid UTF-8 backup data")
    }
    guard let root = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
        throw IllegalArgumentException("Invalid backup JSON object")
    }
    let version = (root["backupSchemeVersion"] as? Int) ?? 1
    let decoder = JSONDecoder()

    if version == backupSchemeVersion {
        return try decoder.decode(BackupData.self, from: data)
    }
    guard version == 1 || version == 2 else {
        throw IllegalArgumentException("Unsupported backup version \(version)")
    }

    var recordsByBoard: [Int64: LegacyRecord] = [:]
    if let recordsRaw = root["records"],
       let recordsData = try? JSONSerialization.data(withJSONObject: recordsRaw),
       let decodedRecords = try? decoder.decode([LegacyRecord].self, from: recordsData) {
        for r in decodedRecords {
            recordsByBoard[r.boardUid] = r
        }
    }

    let decoded: BackupData
    if version == 1 {
        let legacy = try decoder.decode(BackupFile<LegacySavedGame>.self, from: data)
        decoded = legacy.migrate(wins: Set(recordsByBoard.keys))
    } else {
        decoded = try decoder.decode(BackupData.self, from: data)
    }
    return decoded.mergeRecords(recordsByBoard)
}

private extension BackupFile where T == LegacySavedGame {
    func migrate(wins: Set<Int64>) -> BackupData {
        var solutions = [Int64: String]()
        for board in boards {
            solutions[board.uid] = board.solvedBoard
        }
        let ordered = savedGames.sorted { lhs, rhs in
            let l = lhs.startedAt ?? lhs.finishedAt ?? lhs.lastPlayed ?? 0
            let r = rhs.startedAt ?? rhs.finishedAt ?? rhs.lastPlayed ?? 0
            if l != r { return l < r }
            return lhs.uid < rhs.uid
        }
        let migratedGames = ordered.enumerated().map { index, game in
            game.migrate(
                solution: solutions[game.uid] ?? "",
                hasRecord: wins.contains(game.uid),
                startOrder: Int64(index + 1),
                latest: index == ordered.count - 1
            )
        }
        return BackupData(
            appVersionName: appVersionName,
            appVersionCode: appVersionCode,
            backupSchemeVersion: backupSchemeVersion,
            createdAt: createdAt,
            boards: boards,
            folders: folders,
            savedGames: migratedGames,
            settings: settings
        )
    }
}

private extension BackupData {
    func mergeRecords(_ records: [Int64: LegacyRecord]) -> BackupData {
        let games = savedGames.map { game -> SavedGameBackup in
            guard game.status == .won else { return game }
            guard let record = records[game.uid] else {
                return SavedGameBackup(
                    uid: game.uid,
                    currentBoard: game.currentBoard,
                    notes: game.notes,
                    timer: game.timer,
                    status: game.status,
                    mistakes: game.mistakes,
                    startOrder: game.startOrder,
                    streakInterrupted: game.streakInterrupted,
                    lastPlayed: game.lastPlayed,
                    startedAt: game.startedAt,
                    finishedAt: game.finishedAt,
                    recordHidden: true
                )
            }
            return SavedGameBackup(
                uid: game.uid,
                currentBoard: game.currentBoard,
                notes: game.notes,
                timer: record.time,
                status: game.status,
                mistakes: game.mistakes,
                startOrder: game.startOrder,
                streakInterrupted: game.streakInterrupted,
                lastPlayed: game.lastPlayed,
                startedAt: game.startedAt,
                finishedAt: record.date,
                recordHidden: game.recordHidden
            )
        }
        let savedIds = Set(savedGames.map(\.uid))
        var missing = [SavedGameBackup]()
        for board in boards {
            guard let record = records[board.uid], !savedIds.contains(board.uid) else { continue }
            missing.append(
                SavedGameBackup(
                    uid: board.uid,
                    currentBoard: board.solvedBoard.isEmpty ? board.initialBoard : board.solvedBoard,
                    notes: "",
                    timer: record.time,
                    status: .won,
                    mistakes: 0,
                    startOrder: -board.uid,
                    streakInterrupted: false,
                    lastPlayed: record.date,
                    startedAt: nil,
                    finishedAt: record.date,
                    recordHidden: false
                )
            )
        }
        return BackupData(
            appVersionName: appVersionName,
            appVersionCode: appVersionCode,
            backupSchemeVersion: backupSchemeVersion,
            createdAt: createdAt,
            boards: boards,
            folders: folders,
            savedGames: games + missing,
            settings: settings
        )
    }
}

public struct SettingsBackup: Codable, Equatable, Sendable {
    public var inputMethod: Int
    public var mistakesLimit: Bool
    public var hintDisabled: Bool
    public var timer: Bool
    public var resetTimer: Bool
    public var highlightMistakes: Int
    public var highlightIdentical: Bool
    public var remainingUses: Bool
    public var positionLines: Bool
    public var autoEraseNotes: Bool
    public var fontSize: Int
    public var keepScreenOn: Bool
    public var funKeyboardOverNum: Bool
    public var dateFormat: String
    public var saveSelectedGameDifficulty: Bool
    public var autoBackupInterval: Int64
    public var maxAutoBackups: Int
    public var dynamicColors: Bool
    public var darkTheme: Int
    public var monetSudokuBoard: Bool
    public var boardCrossHighlight: Bool
    public var currentThemeSeedColor: Int32
    public var paletteStyle: Int
    public var isUserDefinedSeedColor: Bool
    public var advancedHint: Bool
    public var hintSettings: HintSettings?

    public init(
        inputMethod: Int = EnumConstants.defaultInputMethod,
        mistakesLimit: Bool = EnumConstants.defaultMistakesLimit,
        hintDisabled: Bool = EnumConstants.defaultHintsDisabled,
        timer: Bool = EnumConstants.defaultShowTimer,
        resetTimer: Bool = EnumConstants.defaultGameResetTimer,
        highlightMistakes: Int = EnumConstants.defaultHighlightMistakes,
        highlightIdentical: Bool = EnumConstants.defaultHighlightIdentical,
        remainingUses: Bool = EnumConstants.defaultRemainingUses,
        positionLines: Bool = EnumConstants.defaultPositionLines,
        autoEraseNotes: Bool = EnumConstants.defaultAutoEraseNotes,
        fontSize: Int = EnumConstants.defaultFontSizeFactor,
        keepScreenOn: Bool = EnumConstants.defaultKeepScreenOn,
        funKeyboardOverNum: Bool = EnumConstants.defaultFunKeyboardOverNum,
        dateFormat: String = "",
        saveSelectedGameDifficulty: Bool = EnumConstants.defaultSaveLastSelectedDiffType,
        autoBackupInterval: Int64 = EnumConstants.defaultAutoBackupInterval,
        maxAutoBackups: Int = EnumConstants.defaultAutoBackupsNumber,
        dynamicColors: Bool = EnumConstants.defaultDynamicColors,
        darkTheme: Int = EnumConstants.defaultDarkTheme,
        monetSudokuBoard: Bool = EnumConstants.defaultMonetSudokuBoard,
        boardCrossHighlight: Bool = EnumConstants.defaultBoardCrossHighlight,
        currentThemeSeedColor: Int32 = EnumConstants.defaultThemeSeedColor,
        paletteStyle: Int = EnumConstants.defaultPaletteStyle,
        isUserDefinedSeedColor: Bool = false,
        advancedHint: Bool = EnumConstants.defaultAdvancedHint,
        hintSettings: HintSettings? = nil
    ) {
        self.inputMethod = inputMethod
        self.mistakesLimit = mistakesLimit
        self.hintDisabled = hintDisabled
        self.timer = timer
        self.resetTimer = resetTimer
        self.highlightMistakes = highlightMistakes
        self.highlightIdentical = highlightIdentical
        self.remainingUses = remainingUses
        self.positionLines = positionLines
        self.autoEraseNotes = autoEraseNotes
        self.fontSize = fontSize
        self.keepScreenOn = keepScreenOn
        self.funKeyboardOverNum = funKeyboardOverNum
        self.dateFormat = dateFormat
        self.saveSelectedGameDifficulty = saveSelectedGameDifficulty
        self.autoBackupInterval = autoBackupInterval
        self.maxAutoBackups = maxAutoBackups
        self.dynamicColors = dynamicColors
        self.darkTheme = darkTheme
        self.monetSudokuBoard = monetSudokuBoard
        self.boardCrossHighlight = boardCrossHighlight
        self.currentThemeSeedColor = currentThemeSeedColor
        self.paletteStyle = paletteStyle
        self.isUserDefinedSeedColor = isUserDefinedSeedColor
        self.advancedHint = advancedHint
        self.hintSettings = hintSettings
    }

    public static func getSettings(
        settings: SettingsStore,
        themeSettings: ThemeSettingsStore
    ) -> SettingsBackup {
        SettingsBackup(
            inputMethod: settings.inputMethod,
            mistakesLimit: settings.mistakesLimit,
            hintDisabled: settings.hintsDisabled,
            timer: settings.timerEnabled,
            resetTimer: settings.resetTimerEnabled,
            highlightMistakes: settings.highlightMistakes,
            highlightIdentical: settings.highlightIdentical,
            remainingUses: settings.remainingUse,
            positionLines: settings.positionLines,
            autoEraseNotes: settings.autoEraseNotes,
            fontSize: settings.fontSize,
            keepScreenOn: settings.keepScreenOn,
            funKeyboardOverNum: settings.funKeyboardOverNumbers,
            dateFormat: settings.dateFormat,
            saveSelectedGameDifficulty: settings.saveSelectedGameDifficultyType,
            autoBackupInterval: settings.autoBackupInterval,
            maxAutoBackups: settings.autoBackupsNumber,
            dynamicColors: themeSettings.dynamicColors,
            darkTheme: themeSettings.darkTheme,
            monetSudokuBoard: themeSettings.monetSudokuBoard,
            boardCrossHighlight: themeSettings.boardCrossHighlight,
            currentThemeSeedColor: themeSettings.themeColorSeed,
            paletteStyle: themeSettings.themePaletteStyle,
            isUserDefinedSeedColor: themeSettings.isUserDefinedSeedColor,
            advancedHint: settings.advancedHintEnabled,
            hintSettings: settings.advancedHintSettings
        )
    }

    public func apply(
        to settings: SettingsStore,
        themeSettings: ThemeSettingsStore
    ) {
        settings.inputMethod = inputMethod
        settings.mistakesLimit = mistakesLimit
        settings.hintsDisabled = hintDisabled
        settings.timerEnabled = timer
        settings.resetTimerEnabled = resetTimer
        settings.highlightMistakes = highlightMistakes
        settings.highlightIdentical = highlightIdentical
        settings.remainingUse = remainingUses
        settings.positionLines = positionLines
        settings.autoEraseNotes = autoEraseNotes
        settings.fontSize = fontSize
        settings.keepScreenOn = keepScreenOn
        settings.funKeyboardOverNumbers = funKeyboardOverNum
        settings.dateFormat = dateFormat
        settings.saveSelectedGameDifficultyType = saveSelectedGameDifficulty
        settings.autoBackupInterval = autoBackupInterval
        settings.autoBackupsNumber = maxAutoBackups
        settings.advancedHintEnabled = advancedHint
        if let hintSettings = hintSettings {
            settings.advancedHintSettings = hintSettings
        }

        themeSettings.dynamicColors = dynamicColors
        themeSettings.darkTheme = darkTheme
        themeSettings.monetSudokuBoard = monetSudokuBoard
        themeSettings.boardCrossHighlight = boardCrossHighlight
        themeSettings.themeColorSeed = currentThemeSeedColor
        themeSettings.themePaletteStyle = ThemeSettingsStore.getPaletteStyle(index: paletteStyle)
        themeSettings.isUserDefinedSeedColor = isUserDefinedSeedColor
    }
}
