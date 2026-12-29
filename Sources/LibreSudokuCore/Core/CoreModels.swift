// SPDX-License-Identifier: GPL-3.0-only
import Foundation

public struct Cage: Codable, Hashable, Identifiable, Sendable {
    public var id: Int
    public var sum: Int
    public var cells: [Cell]

    public init(id: Int = 0, sum: Int = 0, cells: [Cell] = []) {
        self.id = id
        self.sum = sum
        self.cells = cells
    }

    public var size: Int { cells.count }
}

public struct Cell: Codable, Hashable, Sendable {
    public var row: Int
    public var col: Int
    public var value: Int
    public var error: Bool
    public var locked: Bool

    public init(
        _ row: Int,
        _ col: Int,
        value: Int = 0,
        error: Bool = false,
        locked: Bool = false
    ) {
        self.row = row
        self.col = col
        self.value = value
        self.error = error
        self.locked = locked
    }
}

public struct Note: Codable, Hashable, Sendable {
    public let row: Int
    public let col: Int
    public let value: Int

    public init(row: Int, col: Int, value: Int) {
        self.row = row
        self.col = col
        self.value = value
    }

    public var cellIndex: Int {
        row * 25 + col
    }
}

public enum SudokuConstants {
    public static let githubRepository = "https://github.com/kaajjo/Libre-Sudoku"
    public static let githubNewIssue = "https://github.com/kaajjo/Libre-Sudoku/issues/new"
    public static let weblateEngage = "https://hosted.weblate.org/engage/libresudoku/"
    public static let telegramChannel = "https://t.me/libresudoku"
    public static let cryptoBTC = "bc1qhpx222kmk5v6tqrra524fezwjqr0lhjq77ee8q"
    public static let cryptoTON = "EQCKG3oMsmOlsLrskCKl_xOF1DZezscfEp4QCOlS62H59AH7"
    public static let cryptoUSDTTRC20 = "TDLEHdTVrWGU36h1q742AorJxUA6qyMUzV"
    public static let cardMIR = "2202 2080 8068 0045"
}

public enum GameDifficulty: String, Codable, CaseIterable, Hashable, Sendable {
    case unspecified = "Unspecified"
    case simple = "Simple"
    case easy = "Easy"
    case moderate = "Moderate"
    case hard = "Hard"
    case challenge = "Challenge"
    case custom = "Custom"

    public var displayName: String {
        switch self {
        case .unspecified: return "Unspecified"
        case .simple: return "Simple"
        case .easy: return "Easy"
        case .moderate: return "Moderate"
        case .hard: return "Hard"
        case .challenge: return "Extreme"
        case .custom: return "Custom"
        }
    }

    public var databaseCode: Int {
        switch self {
        case .unspecified: return 0
        case .simple: return 1
        case .easy: return 2
        case .moderate: return 3
        case .hard: return 4
        case .challenge: return 5
        case .custom: return 6
        }
    }

    public static func fromDatabaseCode(_ value: Int) -> GameDifficulty {
        switch value {
        case 0: return .unspecified
        case 1: return .simple
        case 2: return .easy
        case 3: return .moderate
        case 4: return .hard
        case 5: return .challenge
        case 6: return .custom
        default: return .unspecified
        }
    }

    public static let gameChoices: [GameDifficulty] = [.easy, .moderate, .hard, .challenge]
}

public enum GameStatus: String, Codable, Hashable, Sendable {
    case inProgress = "IN_PROGRESS"
    case won = "WON"
    case givenUp = "GIVEN_UP"
    case mistakesLimitReached = "MISTAKES_LIMIT_REACHED"
    case lost = "LOST"

    public var isFinished: Bool {
        self != .inProgress
    }

    public var databaseCode: Int {
        switch self {
        case .inProgress: return 0
        case .won: return 1
        case .givenUp: return 2
        case .mistakesLimitReached: return 3
        case .lost: return 4
        }
    }

    public static func fromDatabaseCode(_ code: Int) -> GameStatus? {
        switch code {
        case 0: return .inProgress
        case 1: return .won
        case 2: return .givenUp
        case 3: return .mistakesLimitReached
        case 4: return .lost
        default: return nil
        }
    }

    public var message: String {
        switch self {
        case .inProgress: return "In progress"
        case .won: return "Game completed"
        case .givenUp: return "You gave up"
        case .mistakesLimitReached: return "Mistakes limit exceeded"
        case .lost: return "Game lost"
        }
    }
}

public enum GameType: String, Codable, CaseIterable, Hashable, Sendable {
    case unspecified = "Unspecified"
    case default9x9 = "Default9x9"
    case default12x12 = "Default12x12"
    case default6x6 = "Default6x6"
    case killer9x9 = "Killer9x9"
    case killer12x12 = "Killer12x12"
    case killer6x6 = "Killer6x6"

    public var size: Int {
        switch self {
        case .unspecified: return 1
        case .default9x9, .killer9x9: return 9
        case .default12x12, .killer12x12: return 12
        case .default6x6, .killer6x6: return 6
        }
    }

    public var sectionHeight: Int {
        switch self {
        case .unspecified: return 1
        case .default9x9, .killer9x9: return 3
        case .default12x12, .killer12x12: return 3
        case .default6x6, .killer6x6: return 2
        }
    }

    public var sectionWidth: Int {
        switch self {
        case .unspecified: return 1
        case .default9x9, .killer9x9: return 3
        case .default12x12, .killer12x12: return 4
        case .default6x6, .killer6x6: return 3
        }
    }

    public var isKiller: Bool {
        self == .killer6x6 || self == .killer9x9 || self == .killer12x12
    }

    public var isClassical: Bool {
        self == .default6x6 || self == .default9x9 || self == .default12x12
    }

    public var displayName: String {
        switch self {
        case .unspecified: return "Unspecified"
        case .default6x6: return "6x6"
        case .default9x9: return "9x9"
        case .default12x12: return "12x12"
        case .killer9x9: return "Killer 9x9"
        case .killer6x6: return "Killer 6x6"
        case .killer12x12: return "Killer 12x12"
        }
    }

    public var databaseCode: Int {
        switch self {
        case .unspecified: return 0
        case .default9x9: return 1
        case .default12x12: return 2
        case .default6x6: return 3
        case .killer9x9: return 4
        case .killer12x12: return 5
        case .killer6x6: return 6
        }
    }

    public static func fromDatabaseCode(_ value: Int) -> GameType {
        switch value {
        case 0: return .unspecified
        case 1: return .default9x9
        case 2: return .default12x12
        case 3: return .default6x6
        case 4: return .killer9x9
        case 5: return .killer12x12
        case 6: return .killer6x6
        default: return .unspecified
        }
    }

    public static let homeChoices: [GameType] = [
        .default9x9,
        .default6x6,
        .default12x12,
        .killer9x9,
        .killer12x12,
        .killer6x6,
    ]
}

public enum ClassicGameTypes {
    public static func baseType(_ type: GameType) throws -> GameType {
        switch type {
        case .killer6x6: return .default6x6
        case .killer9x9: return .default9x9
        case .killer12x12: return .default12x12
        case .default6x6, .default9x9, .default12x12: return type
        case .unspecified:
            throw IllegalArgumentException("Concrete game type required")
        }
    }

    public static func isSupported(_ type: GameType) -> Bool {
        switch type {
        case .default6x6, .default9x9, .default12x12: return true
        default: return false
        }
    }

    public static func geometryOf(_ type: GameType) throws -> SudokuGeometry {
        guard isSupported(type) else {
            throw IllegalArgumentException("No classical rules registered for \(type); Killer requires cage rules")
        }
        return SudokuGeometry(size: type.size, boxHeight: type.sectionHeight, boxWidth: type.sectionWidth)
    }
}

public struct IllegalArgumentException: Error, LocalizedError, CustomStringConvertible {
    public let message: String
    public init(_ message: String) {
        self.message = message
    }
    public var errorDescription: String? { message }
    public var description: String { "IllegalArgumentException: \(message)" }
}

public struct EnumConstants {
    public static let mistakesLimit = 3

    public static let defaultMistakesLimit = false
    public static let defaultHintsDisabled = false
    public static let defaultShowTimer = true
    public static let defaultGameResetTimer = true
    public static let defaultHighlightMistakes = 1
    public static let defaultHighlightIdentical = true
    public static let defaultRemainingUses = true
    public static let defaultPositionLines = true
    public static let defaultAutoEraseNotes = true
    public static let defaultFontSizeFactor = 0
    public static let defaultKeepScreenOn = true
    public static let defaultInputMethod = 1
    public static let defaultFunKeyboardOverNum = false
    public static let defaultSaveLastSelectedDiffType = true
    public static let defaultAutoBackupInterval: Int64 = 24
    public static let defaultAutoBackupsNumber = 3
    public static let defaultAdvancedHint = true

    public static let defaultDynamicColors = true
    public static let defaultDarkTheme = 0
    public static let defaultAmoledBlack = false
    public static let defaultMonetSudokuBoard = true
    public static let defaultBoardCrossHighlight = false
    public static let defaultThemeSeedColor: Int32 = -16711936
    public static let defaultPaletteStyle = 0
}

public enum PuzzleError: Error, Equatable, Hashable, Sendable {
    case noSolution
    case multipleSolutions
    case checkLimit
    case loadFailed
    case saveFailed

    public var message: String {
        switch self {
        case .noSolution: return "This puzzle has no solution"
        case .multipleSolutions:
            return "This puzzle has multiple solutions. Valid Sudoku puzzles must have a unique solution."
        case .checkLimit: return "Checking this puzzle took too long"
        case .loadFailed: return "Couldn't load the game"
        case .saveFailed: return "Couldn’t save the puzzle"
        }
    }

    public var canRetry: Bool {
        switch self {
        case .checkLimit, .loadFailed, .saveFailed: return true
        case .noSolution, .multipleSolutions: return false
        }
    }
}
