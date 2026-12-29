// SPDX-License-Identifier: GPL-3.0-only
import Foundation
import Combine

public enum PuzzleShareError: Error, LocalizedError, Equatable, Sendable {
    case checkLimit
    case badLink
    case loadError

    public var errorDescription: String? {
        switch self {
        case .checkLimit: return "Checking this puzzle took too long"
        case .badLink: return "Invalid or unsupported LibreSudoku link"
        case .loadError: return "Couldn't load the game"
        }
    }
}

private let puzzleLinkRegex = try! NSRegularExpression(pattern: #"^libresudoku://p/[a-zA-Z0-9_/-]+$"#)

public func puzzleLinkFromText(_ text: String?) -> String {
    guard let text = text, text.count <= 2048 else { return "invalid" }
    let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
    guard trimmed.count <= PuzzleShareCodec.maxURILength else { return "invalid" }
    let range = NSRange(location: 0, length: (trimmed as NSString).length)
    guard puzzleLinkRegex.firstMatch(in: trimmed, range: range) != nil else { return "invalid" }
    return trimmed
}

public struct PuzzlePreview: Equatable, Sendable {
    public let board: SudokuBoard
    public let cells: [[Cell]]
    public let cages: [Cage]
    public let resumeId: Int64?
    public let foldersWithPuzzle: Set<Int64>

    public init(
        board: SudokuBoard,
        cells: [[Cell]],
        cages: [Cage],
        resumeId: Int64?,
        foldersWithPuzzle: Set<Int64>
    ) {
        self.board = board
        self.cells = cells
        self.cages = cages
        self.resumeId = resumeId
        self.foldersWithPuzzle = foldersWithPuzzle
    }
}

public enum FolderDialog: Equatable, Sendable {
    case choose([Folder])
    case create(String)
}

public enum ImportPuzzleUiEvent: Equatable, Sendable {
    case navigateBack
    case pasteLink(String?)
    case startGame
    case continueGame
    case showFolderDialog
    case dismissFolderDialog
    case showCreateFolder
    case changeFolderName(String)
    case createFolder
    case addToFolder(Int64)
}

public enum ImportPuzzleUiSideEffect: Equatable, Sendable {
    case navigateBack
    case openGame(Int64)
    case openFolder(Int64)
}

public struct ImportPuzzleUiState: Equatable, Sendable {
    public var isChecking: Bool = false
    public var preview: PuzzlePreview?
    public var folderDialog: FolderDialog?
    public var isSaving: Bool = false
    public var error: String?

    public init() {}
}

@MainActor
public final class ImportPuzzleViewModel: ObservableObject {
    private let database: AppDatabase
    private let parser = SudokuParser()

    @Published public var uiState = ImportPuzzleUiState()
    @Published public private(set) var sideEffects: [ImportPuzzleUiSideEffect] = []

    public init(database: AppDatabase, initialLink: String? = nil) {
        self.database = database
        if let link = initialLink {
            checkLink(link)
        }
    }

    public func drainEffects() -> [ImportPuzzleUiSideEffect] {
        let out = sideEffects
        sideEffects.removeAll()
        return out
    }

    public func sendEvent(_ event: ImportPuzzleUiEvent) {
        if uiState.isSaving { return }
        switch event {
        case .navigateBack:
            if uiState.folderDialog != nil {
                setFolderDialog(nil)
            } else {
                sideEffects.append(.navigateBack)
            }
        case .pasteLink(let text):
            if uiState.isChecking || uiState.preview != nil { return }
            checkLink(puzzleLinkFromText(text))
        case .startGame:
            startGame()
        case .continueGame:
            continueGame()
        case .showFolderDialog:
            showFolderDialog()
        case .dismissFolderDialog:
            setFolderDialog(nil)
        case .showCreateFolder:
            if case .choose = uiState.folderDialog {
                setFolderDialog(.create(""))
            }
        case .changeFolderName(let name):
            if case .create = uiState.folderDialog {
                setFolderDialog(.create(name))
            }
        case .createFolder:
            createFolder()
        case .addToFolder(let folderId):
            addToFolder(folderId: folderId)
        }
    }

    private func checkLink(_ link: String) {
        uiState.isChecking = true
        uiState.error = nil
        do {
            let preview = try loadPreview(link: link)
            uiState.isChecking = false
            uiState.preview = preview
        } catch is PuzzleCheckLimitException {
            uiState.isChecking = false
            uiState.error = PuzzleShareError.checkLimit.errorDescription
        } catch is IllegalArgumentException {
            uiState.isChecking = false
            uiState.error = PuzzleShareError.badLink.errorDescription
        } catch {
            uiState.isChecking = false
            uiState.error = PuzzleShareError.loadError.errorDescription
        }
    }

    private func loadPreview(link: String) throws -> PuzzlePreview {
        let board = try PuzzleShareCodec.decode(uri: link)
        let cages = board.killerCages.map(parser.parseKillerSudokuCages) ?? []
        let layout = cages.isEmpty ? nil : cageLayout(cages)
        let rawMatches = try database.findPuzzleMatches(type: board.type, givens: board.initialBoard)
        let matches = rawMatches.filter { match in
            let json = match.killerCages
            if json == board.killerCages { return true }
            guard let json = json, let targetLayout = layout else { return false }
            let parsedCages = parser.parseKillerSudokuCages(json)
            return cageLayout(parsedCages) == targetLayout
        }
        let cells = try parser.parseBoard(board: board.initialBoard, gameType: board.type, locked: true)
        let resumeId = matches.first(where: { $0.status == .inProgress })?.uid
        let foldersWithPuzzle = Set(matches.compactMap(\.folderId))
        return PuzzlePreview(
            board: board,
            cells: cells,
            cages: cages,
            resumeId: resumeId,
            foldersWithPuzzle: foldersWithPuzzle
        )
    }

    private func cageLayout(_ cages: [Cage]) -> Set<[String]> {
        Set(cages.map { cage in
            [String(cage.sum)] + cage.cells.map { "\($0.row):\($0.col)" }.sorted()
        })
    }

    private func startGame() {
        importPuzzle { preview in
            let uid = try self.database.insertBoard(preview.board)
            return .openGame(uid)
        }
    }

    private func continueGame() {
        guard let uid = uiState.preview?.resumeId else { return }
        importPuzzle { _ in .openGame(uid) }
    }

    private func showFolderDialog() {
        guard uiState.preview != nil, uiState.folderDialog == nil else { return }
        let folders = (try? database.getAllFolders()) ?? []
        if folders.isEmpty {
            setFolderDialog(.create(""))
        } else {
            setFolderDialog(.choose(folders))
        }
    }

    private func setFolderDialog(_ dialog: FolderDialog?) {
        uiState.folderDialog = dialog
    }

    private func addToFolder(folderId: Int64) {
        guard case .choose(let folders) = uiState.folderDialog else { return }
        guard folders.contains(where: { $0.uid == folderId }) else { return }
        setFolderDialog(nil)
        if uiState.preview?.foldersWithPuzzle.contains(folderId) == true {
            uiState.error = "This puzzle is already in the folder"
            return
        }
        importPuzzle { preview in
            var board = preview.board
            board.uid = 0
            board.folderId = folderId
            _ = try self.database.insertBoard(board)
            return .openFolder(folderId)
        }
    }

    private func createFolder() {
        guard case .create(let rawName) = uiState.folderDialog else { return }
        let name = rawName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { return }
        setFolderDialog(nil)
        importPuzzle { preview in
            let folder = Folder(uid: 0, name: name, createdAt: Date())
            var board = preview.board
            board.uid = 0
            let folderId = try self.database.insertBoardsInNewFolder(boards: [board], folder: folder)
            return .openFolder(folderId)
        }
    }

    private func importPuzzle(_ action: (PuzzlePreview) throws -> ImportPuzzleUiSideEffect) {
        guard let preview = uiState.preview, uiState.folderDialog == nil else { return }
        uiState.isSaving = true
        uiState.error = nil
        do {
            let effect = try action(preview)
            sideEffects.append(effect)
        } catch {
            uiState.isSaving = false
            uiState.error = "Couldn't save the game"
        }
    }
}

@MainActor
public final class ImportFromFileViewModel: ObservableObject {
    private let database: AppDatabase
    public let folderUid: Int64

    @Published public var isLoading = true
    @Published public var isSaved = false
    @Published public var isSaving = false
    @Published public var sudokuListToImport: [String] = []
    @Published public var difficultyForImport: GameDifficulty = .easy
    @Published public var importError = false

    public init(database: AppDatabase, folderUid: Int64) {
        self.database = database
        self.folderUid = folderUid
    }

    public func readData(_ data: Data) {
        isLoading = true
        importError = false
        sudokuListToImport = []
        let result = readPuzzleFile(data: data)
        switch result {
        case .success(let boards):
            sudokuListToImport = boards
        case .failure:
            importError = true
        }
        isLoading = false
    }

    public func saveImported(folderName: String? = nil) {
        isSaving = true
        let useCase = ImportPuzzlesUseCase(database: database)
        do {
            try useCase(
                puzzles: sudokuListToImport,
                difficulty: difficultyForImport,
                folderUid: folderUid != -1 ? folderUid : nil,
                folderName: folderName
            )
            sudokuListToImport = []
            isSaving = false
            isSaved = true
        } catch {
            isSaving = false
            importError = true
        }
    }

    public func setDifficulty(_ difficulty: GameDifficulty) {
        difficultyForImport = difficulty
    }
}

public enum BackupDialog: Equatable, Sendable {
    case create(includeSettings: Bool = false)
    case restore(restoreSettings: Bool?)
    case restoreError(String)
    case autoBackupInterval
    case autoBackupsNumber
}

public struct BackupUiState: Equatable, Sendable {
    public var backupDirectory: String?
    public var autoBackupInterval: Int64 = EnumConstants.defaultAutoBackupInterval
    public var autoBackupsNumber: Int = EnumConstants.defaultAutoBackupsNumber
    public var lastBackupDate: Date?
    public var dateFormat: String = ""
    public var isBusy: Bool = false
    public var dialog: BackupDialog?

    public init() {}
}

public enum BackupUiEvent: Equatable, Sendable {
    case screenResumed
    case navigateBack
    case dismissDialog
    case showCreateDialog
    case setIncludeSettings(Bool)
    case createBackup
    case saveDestinationSelected(fileURL: URL?)
    case selectBackup
    case backupSelected(fileURL: URL)
    case setRestoreSettings(Bool)
    case restoreBackup
    case copyRestoreError
    case selectDirectory
    case directorySelected(path: String)
    case showAutoBackupInterval
    case setAutoBackupInterval(Int64)
    case showAutoBackupsNumber
    case setAutoBackupsNumber(Int)
}

public enum BackupUiSideEffect: Equatable, Sendable {
    case navigateBack
    case selectSaveDestination
    case selectBackup
    case selectDirectory
    case copyRestoreError(String)
    case showSnackbar(String)
    case scheduleAutoBackup(Int64)
}

public struct BackupFileManager: Sendable {
    public init() {}

    public func readBackup(at url: URL) throws -> BackupData {
        let text = try String(contentsOf: url, encoding: .utf8)
        return try decodeBackup(text)
    }

    public func writeBackup(_ json: String, to url: URL) throws {
        try json.write(to: url, atomically: true, encoding: .utf8)
    }

    public func writeAutoBackup(json: String, directory: URL, maxKeep: Int) throws -> URL {
        let fileName = "\(BackupData.nameAuto).json"
        let destination = directory.appendingPathComponent(fileName)
        try json.write(to: destination, atomically: true, encoding: .utf8)
        pruneAutoBackups(in: directory, maxKeep: maxKeep)
        return destination
    }

    public func pruneAutoBackups(in directory: URL, maxKeep: Int) {
        guard let contents = try? FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil) else {
            return
        }
        let regex = BackupData.regexAuto
        let autoFiles = contents.filter { url in
            let name = url.lastPathComponent
            let range = NSRange(location: 0, length: (name as NSString).length)
            return regex.firstMatch(in: name, range: range) != nil
        }.sorted { $0.lastPathComponent > $1.lastPathComponent }
        for old in autoFiles.dropFirst(max(0, maxKeep)) {
            try? FileManager.default.removeItem(at: old)
        }
    }
}

@MainActor
public final class BackupScreenViewModel: ObservableObject {
    private let database: AppDatabase
    private let settingsStore: SettingsStore
    private let themeStore: ThemeSettingsStore
    private let fileManager = BackupFileManager()

    @Published public var uiState = BackupUiState()
    @Published public private(set) var sideEffects: [BackupUiSideEffect] = []

    private var backupJson: String?
    private var pendingRestore: BackupData?

    public init(database: AppDatabase, settingsStore: SettingsStore, themeStore: ThemeSettingsStore) {
        self.database = database
        self.settingsStore = settingsStore
        self.themeStore = themeStore
        refreshSettings()
    }

    public func drainEffects() -> [BackupUiSideEffect] {
        let out = sideEffects
        sideEffects.removeAll()
        return out
    }

    private func refreshSettings() {
        uiState.backupDirectory = settingsStore.backupUri.isEmpty ? nil : settingsStore.backupUri
        uiState.autoBackupInterval = settingsStore.autoBackupInterval
        uiState.autoBackupsNumber = settingsStore.autoBackupsNumber
        uiState.lastBackupDate = settingsStore.lastBackupDate
        uiState.dateFormat = settingsStore.dateFormat
    }

    public func sendEvent(_ event: BackupUiEvent) {
        if uiState.isBusy && event != .screenResumed && event != .navigateBack { return }
        switch event {
        case .screenResumed:
            refreshSettings()
        case .navigateBack:
            sideEffects.append(.navigateBack)
        case .dismissDialog:
            pendingRestore = nil
            uiState.dialog = nil
        case .showCreateDialog:
            uiState.dialog = .create(includeSettings: false)
        case .setIncludeSettings(let enabled):
            if case .create = uiState.dialog { uiState.dialog = .create(includeSettings: enabled) }
        case .createBackup:
            guard case .create(let includeSettings) = uiState.dialog else { return }
            uiState.isBusy = true
            uiState.dialog = nil
            do {
                let useCase = CreateBackupUseCase(database: database, settings: settingsStore, themeSettings: themeStore)
                backupJson = try useCase(includeSettings: includeSettings)
                sideEffects.append(.selectSaveDestination)
            } catch {
                sideEffects.append(.showSnackbar("Backup failed"))
            }
            uiState.isBusy = false
        case .saveDestinationSelected(let fileURL):
            guard let json = backupJson else { return }
            backupJson = nil
            guard let url = fileURL else { return }
            uiState.isBusy = true
            do {
                try fileManager.writeBackup(json, to: url)
                settingsStore.lastBackupDate = Date()
                refreshSettings()
                sideEffects.append(.showSnackbar("Backup saved"))
            } catch {
                sideEffects.append(.showSnackbar("Failed to save backup file"))
            }
            uiState.isBusy = false
        case .selectBackup:
            sideEffects.append(.selectBackup)
        case .backupSelected(let fileURL):
            uiState.isBusy = true
            do {
                let backup = try fileManager.readBackup(at: fileURL)
                pendingRestore = backup
                uiState.dialog = .restore(restoreSettings: backup.settings != nil ? true : nil)
            } catch {
                uiState.dialog = .restoreError(error.localizedDescription)
            }
            uiState.isBusy = false
        case .setRestoreSettings(let enabled):
            if case .restore = uiState.dialog {
                uiState.dialog = .restore(restoreSettings: enabled)
            }
        case .restoreBackup:
            guard case .restore(let restoreSettings) = uiState.dialog, let backup = pendingRestore else { return }
            pendingRestore = nil
            uiState.dialog = nil
            uiState.isBusy = true
            do {
                try database.restore(backup)
                if restoreSettings == true, let settings = backup.settings {
                    settings.apply(to: settingsStore, themeSettings: themeStore)
                    refreshSettings()
                }
                sideEffects.append(.showSnackbar("Backup restored"))
            } catch {
                uiState.dialog = .restoreError(error.localizedDescription)
            }
            uiState.isBusy = false
        case .copyRestoreError:
            if case .restoreError(let message) = uiState.dialog {
                sideEffects.append(.copyRestoreError(message))
            }
        case .selectDirectory:
            sideEffects.append(.selectDirectory)
        case .directorySelected(let path):
            settingsStore.backupUri = path
            refreshSettings()
        case .showAutoBackupInterval:
            uiState.dialog = .autoBackupInterval
        case .setAutoBackupInterval(let hours):
            uiState.dialog = nil
            settingsStore.autoBackupInterval = hours
            refreshSettings()
            sideEffects.append(.scheduleAutoBackup(hours))
        case .showAutoBackupsNumber:
            uiState.dialog = .autoBackupsNumber
        case .setAutoBackupsNumber(let number):
            uiState.dialog = nil
            settingsStore.autoBackupsNumber = number
            refreshSettings()
        }
    }
}

@MainActor
public final class SettingsViewModel: ObservableObject {
    public let database: AppDatabase
    public let settingsStore: SettingsStore
    public let themeStore: ThemeSettingsStore
    public let tipCardsStore: TipCardsStore

    @Published public var revision: Int = 0

    public init(
        database: AppDatabase,
        settingsStore: SettingsStore,
        themeStore: ThemeSettingsStore,
        tipCardsStore: TipCardsStore
    ) {
        self.database = database
        self.settingsStore = settingsStore
        self.themeStore = themeStore
        self.tipCardsStore = tipCardsStore
    }

    public func notifyChanged() {
        revision &+= 1
    }

    public func resetTipCards() {
        tipCardsStore.recordCard = true
        tipCardsStore.streakCard = true
        notifyChanged()
    }

    @discardableResult
    public func clearHistory() -> Bool {
        do {
            try database.clearHistory()
            notifyChanged()
            return true
        } catch {
            return false
        }
    }
}
