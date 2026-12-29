// SPDX-License-Identifier: GPL-3.0-only
import Foundation

public enum PaletteStyle: Int, Codable, CaseIterable, Hashable, Sendable {
    case tonalSpot = 0
    case neutral = 1
    case vibrant = 2
    case expressive = 3
    case rainbow = 4
    case fruitSalad = 5
    case monochrome = 6
    case fidelity = 7
    case content = 8

    public var displayName: String {
        switch self {
        case .tonalSpot: return "Tonal Spot"
        case .neutral: return "Neutral"
        case .vibrant: return "Vibrant"
        case .expressive: return "Expressive"
        case .rainbow: return "Rainbow"
        case .fruitSalad: return "Fruit Salad"
        case .monochrome: return "Monochrome"
        case .fidelity: return "Fidelity"
        case .content: return "Content"
        }
    }
}

public final class SettingsStore {
    private let defaults: UserDefaults
    private let lock = NSLock()

    public init(suiteName: String? = nil) {
        if let suite = suiteName, let custom = UserDefaults(suiteName: suite) {
            self.defaults = custom
        } else {
            self.defaults = UserDefaults.standard
        }
    }

    private func get<T>(_ key: String, default def: T) -> T {
        lock.lock()
        defer { lock.unlock() }
        return (defaults.object(forKey: key) as? T) ?? def
    }

    private func set<T>(_ key: String, _ value: T) {
        lock.lock()
        defaults.set(value, forKey: key)
        lock.unlock()
    }

    public var firstLaunch: Bool {
        get { get("first_launch", default: true) }
        set { set("first_launch", newValue) }
    }

    public var inputMethod: Int {
        get { get("input_method", default: EnumConstants.defaultInputMethod) }
        set { set("input_method", newValue) }
    }

    public var mistakesLimit: Bool {
        get { get("mistakes_limit", default: EnumConstants.defaultMistakesLimit) }
        set { set("mistakes_limit", newValue) }
    }

    public var hintsDisabled: Bool {
        get { get("hints_disabled", default: EnumConstants.defaultHintsDisabled) }
        set { set("hints_disabled", newValue) }
    }

    public var timerEnabled: Bool {
        get { get("timer", default: EnumConstants.defaultShowTimer) }
        set { set("timer", newValue) }
    }

    public var resetTimerEnabled: Bool {
        get { get("timer_reset", default: EnumConstants.defaultGameResetTimer) }
        set { set("timer_reset", newValue) }
    }

    public var highlightMistakes: Int {
        get { get("mistakes_highlight", default: EnumConstants.defaultHighlightMistakes) }
        set { set("mistakes_highlight", newValue) }
    }

    public var highlightIdentical: Bool {
        get { get("same_values_highlight", default: EnumConstants.defaultHighlightIdentical) }
        set { set("same_values_highlight", newValue) }
    }

    public var remainingUse: Bool {
        get { get("remaining_use", default: EnumConstants.defaultRemainingUses) }
        set { set("remaining_use", newValue) }
    }

    public var positionLines: Bool {
        get { get("position_lines", default: EnumConstants.defaultPositionLines) }
        set { set("position_lines", newValue) }
    }

    public var autoEraseNotes: Bool {
        get { get("notes_auto_erase", default: EnumConstants.defaultAutoEraseNotes) }
        set { set("notes_auto_erase", newValue) }
    }

    public var fontSize: Int {
        get { get("board_font_size", default: EnumConstants.defaultFontSizeFactor) }
        set { set("board_font_size", newValue) }
    }

    public var keepScreenOn: Bool {
        get { get("keep_screen_on", default: EnumConstants.defaultKeepScreenOn) }
        set { set("keep_screen_on", newValue) }
    }

    public var firstGame: Bool {
        get { get("first_game", default: true) }
        set { set("first_game", newValue) }
    }

    public var funKeyboardOverNumbers: Bool {
        get { get("fun_keyboard_over_numbers", default: EnumConstants.defaultFunKeyboardOverNum) }
        set { set("fun_keyboard_over_numbers", newValue) }
    }

    public var dateFormat: String {
        get { get("date_format", default: "") }
        set { set("date_format", newValue) }
    }

    public var saveSelectedGameDifficultyType: Bool {
        get { get("save_last_selected_difficulty_type", default: EnumConstants.defaultSaveLastSelectedDiffType) }
        set { set("save_last_selected_difficulty_type", newValue) }
    }

    public var lastSelectedGameDifficultyType: (difficulty: GameDifficulty, type: GameType) {
        get {
            let raw = get("last_selected_difficulty_type", default: "")
            guard raw.contains(";") else {
                return (.easy, .default9x9)
            }
            let parts = raw.split(separator: ";", maxSplits: 1).map(String.init)
            let diff: GameDifficulty
            switch parts[0] {
            case "0": diff = .unspecified
            case "1": diff = .simple
            case "2": diff = .easy
            case "3": diff = .moderate
            case "4": diff = .hard
            case "5": diff = .challenge
            case "6": diff = .custom
            default: diff = .easy
            }
            let type: GameType
            switch parts[1] {
            case "0": type = .unspecified
            case "1": type = .default9x9
            case "2": type = .default12x12
            case "3": type = .default6x6
            case "4": type = .killer9x9
            case "5": type = .killer12x12
            case "6": type = .killer6x6
            default: type = .default9x9
            }
            return (diff, type)
        }
        set {
            let dCode: String
            switch newValue.difficulty {
            case .unspecified: dCode = "0"
            case .simple: dCode = "1"
            case .easy: dCode = "2"
            case .moderate: dCode = "3"
            case .hard: dCode = "4"
            case .challenge: dCode = "5"
            case .custom: dCode = "6"
            }
            let tCode = String(newValue.type.databaseCode)
            set("last_selected_difficulty_type", "\(dCode);\(tCode)")
        }
    }

    public var backupUri: String {
        get { get("backup_persistent_uri", default: "") }
        set { set("backup_persistent_uri", newValue) }
    }

    public var autoBackupInterval: Int64 {
        get { get("auto_backup_interval", default: EnumConstants.defaultAutoBackupInterval) }
        set { set("auto_backup_interval", newValue) }
    }

    public var autoBackupsNumber: Int {
        get { get("auto_backups_max_number", default: EnumConstants.defaultAutoBackupsNumber) }
        set { set("auto_backups_max_number", newValue) }
    }

    public var lastBackupDate: Date? {
        get {
            let seconds = get("last_backup_date", default: Int64(-1))
            return seconds >= 0 ? Date(timeIntervalSince1970: TimeInterval(seconds)) : nil
        }
        set {
            if let date = newValue {
                set("last_backup_date", Int64(date.timeIntervalSince1970))
            } else {
                set("last_backup_date", Int64(-1))
            }
        }
    }

    public var advancedHintEnabled: Bool {
        get { get("advanced_hint", default: EnumConstants.defaultAdvancedHint) }
        set { set("advanced_hint", newValue) }
    }

    public var advancedHintSettings: HintSettings {
        get {
            let fullHouse = get("ah_full_house", default: true)
            let nakedSingle = get("ah_naked_single", default: true)
            let hiddenSingle = get("ah_hidden_single", default: true)
            let checkWrong = get("ah_check_wrong_value", default: true)
            let levelRaw = get("hint_level", default: HintLevel.chains.rawValue)
            let level = HintLevel(rawValue: levelRaw) ?? .chains
            return HintSettings(
                fullHouse: fullHouse,
                nakedSingle: nakedSingle,
                hiddenSingle: hiddenSingle,
                checkWrongValue: checkWrong,
                level: level
            )
        }
        set {
            set("hint_level", newValue.level.rawValue)
            set("ah_full_house", newValue.fullHouse)
            set("ah_naked_single", newValue.nakedSingle)
            set("ah_hidden_single", newValue.hiddenSingle)
            set("ah_check_wrong_value", newValue.checkWrongValue)
        }
    }

    public func formattedDate(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale.current
        if dateFormat.isEmpty {
            formatter.dateStyle = .short
            formatter.timeStyle = .short
        } else {
            formatter.dateFormat = dateFormat
        }
        return formatter.string(from: date)
    }

    public func checkCustomDateFormat(_ pattern: String) -> Bool {
        let formatter = DateFormatter()
        formatter.dateFormat = pattern
        let check = formatter.date(from: "2025-01-01 12:00:00")
        return check != nil || !pattern.isEmpty
    }
}

public final class ThemeSettingsStore {
    private let defaults: UserDefaults
    private let lock = NSLock()

    public init(suiteName: String? = nil) {
        if let suite = suiteName, let custom = UserDefaults(suiteName: suite) {
            self.defaults = custom
        } else {
            self.defaults = UserDefaults.standard
        }
    }

    private func get<T>(_ key: String, default def: T) -> T {
        lock.lock()
        defer { lock.unlock() }
        return (defaults.object(forKey: key) as? T) ?? def
    }

    private func set<T>(_ key: String, _ value: T) {
        lock.lock()
        defaults.set(value, forKey: key)
        lock.unlock()
    }

    public var dynamicColors: Bool {
        get { get("dynamic_colors", default: EnumConstants.defaultDynamicColors) }
        set { set("dynamic_colors", newValue) }
    }

    public var darkTheme: Int {
        get { get("dark_theme", default: EnumConstants.defaultDarkTheme) }
        set { set("dark_theme", newValue) }
    }

    public var amoledBlack: Bool {
        get { get("amoled_black", default: EnumConstants.defaultAmoledBlack) }
        set { set("amoled_black", newValue) }
    }

    public var monetSudokuBoard: Bool {
        get { get("monet_sudoku_board", default: EnumConstants.defaultMonetSudokuBoard) }
        set { set("monet_sudoku_board", newValue) }
    }

    public var boardCrossHighlight: Bool {
        get { get("board_cross_highlight", default: EnumConstants.defaultBoardCrossHighlight) }
        set { set("board_cross_highlight", newValue) }
    }

    public var themeColorSeed: Int32 {
        get { get("theme_seed_color", default: EnumConstants.defaultThemeSeedColor) }
        set { set("theme_seed_color", newValue) }
    }

    public var themePaletteStyle: Int {
        get { get("palette_style", default: EnumConstants.defaultPaletteStyle) }
        set { set("palette_style", newValue) }
    }

    public var isUserDefinedSeedColor: Bool {
        get { get("is_user_defined_seed_color", default: false) }
        set { set("is_user_defined_seed_color", newValue) }
    }

    public static func getPaletteStyle(index: Int) -> Int {
        (index >= 0 && index < PaletteStyle.allCases.count) ? index : 0
    }

    public static func getPaletteIndex(_ style: PaletteStyle) -> Int {
        style.rawValue
    }
}

public final class TipCardsStore {
    private let defaults: UserDefaults

    public init(suiteName: String? = nil) {
        if let suite = suiteName, let custom = UserDefaults(suiteName: suite) {
            self.defaults = custom
        } else {
            self.defaults = UserDefaults.standard
        }
    }

    public var recordCard: Bool {
        get { (defaults.object(forKey: "record") as? Bool) ?? true }
        set { defaults.set(newValue, forKey: "record") }
    }

    public var streakCard: Bool {
        get { (defaults.object(forKey: "streak") as? Bool) ?? true }
        set { defaults.set(newValue, forKey: "streak") }
    }
}
