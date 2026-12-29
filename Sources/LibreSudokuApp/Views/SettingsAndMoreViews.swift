// SPDX-License-Identifier: GPL-3.0-only
import SwiftUI
import UIKit
import LibreSudokuCore

public struct MoreView: View {
    @EnvironmentObject var settingsVM: SettingsViewModel
    @Environment(\.appTheme) private var theme

    public init() {}

    public var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 12) {
                    NavigationLink {
                        FoldersView(viewModel: FoldersViewModel(database: settingsVM.database))
                    } label: {
                        menuCard(icon: "folder.fill", title: "Folders", subtitle: "Lightweight custom puzzle folders & imports")
                    }
                    .accessibilityIdentifier("more_folders_link")

                    NavigationLink {
                        HistoryView(viewModel: HistoryViewModel(
                            database: settingsVM.database,
                            settingsStore: settingsVM.settingsStore
                        ))
                    } label: {
                        menuCard(icon: "clock.arrow.circlepath", title: "History", subtitle: "All saved and completed games")
                    }
                    .accessibilityIdentifier("more_history_link")

                    NavigationLink {
                        CreateSudokuView(viewModel: CreateSudokuViewModel(
                            database: settingsVM.database,
                            settingsStore: settingsVM.settingsStore
                        ))
                    } label: {
                        menuCard(icon: "square.and.pencil", title: "Custom sudoku", subtitle: "Create a sudoku")
                    }
                    .accessibilityIdentifier("more_create_link")

                    NavigationLink {
                        LearnView()
                    } label: {
                        menuCard(icon: "book.fill", title: "Learn", subtitle: "Sudoku rules, basic techniques, naked and hidden pairs")
                    }
                    .accessibilityIdentifier("more_learn_link")

                    NavigationLink {
                        ImportPuzzleView(viewModel: ImportPuzzleViewModel(database: settingsVM.database))
                    } label: {
                        menuCard(icon: "qrcode.viewfinder", title: "Open puzzle link", subtitle: "Paste a LibreSudoku share link")
                    }
                    .accessibilityIdentifier("more_import_link")

                    NavigationLink {
                        BackupView(viewModel: BackupScreenViewModel(
                            database: settingsVM.database,
                            settingsStore: settingsVM.settingsStore,
                            themeStore: settingsVM.themeStore
                        ))
                    } label: {
                        menuCard(icon: "externaldrive.fill.badge.icloud", title: "Backup & restore", subtitle: "Export or restore JSON backups")
                    }
                    .accessibilityIdentifier("more_backup_link")

                    NavigationLink {
                        SettingsCategoriesView(viewModel: settingsVM)
                    } label: {
                        menuCard(icon: "gearshape.fill", title: "Settings", subtitle: "Appearance, gameplay, assistance, etc.")
                    }
                    .accessibilityIdentifier("more_settings_link")

                    NavigationLink {
                        AboutView()
                    } label: {
                        menuCard(icon: "info.circle.fill", title: "About", subtitle: "Version, GitHub, Telegram, Weblate & donations")
                    }
                    .accessibilityIdentifier("more_about_link")
                }
                .padding(16)
            }
            .background(theme.scheme.background.ignoresSafeArea())
            .navigationTitle("More")
        }
    }

    private func menuCard(icon: String, title: String, subtitle: String) -> some View {
        HStack(spacing: 12) {
            Image(systemName: icon)
                .font(.title3)
                .foregroundColor(theme.scheme.primary)
                .frame(width: 32)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundColor(theme.scheme.onSurface)
                Text(subtitle)
                    .font(.caption)
                    .foregroundColor(theme.scheme.onSurfaceVariant)
            }
            Spacer()
            Image(systemName: "chevron.right")
                .foregroundColor(theme.scheme.onSurfaceVariant)
        }
        .padding(14)
        .background(theme.scheme.surfaceVariant)
        .clipShape(RoundedRectangle(cornerRadius: 16))
    }
}

public struct AboutView: View {
    @Environment(\.appTheme) private var theme

    public init() {}

    public var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                VStack(spacing: 6) {
                    Image(systemName: "square.grid.3x3.fill")
                        .font(.system(size: 48))
                        .foregroundColor(theme.scheme.primary)
                    Text("LibreSudoku")
                        .font(.title2.weight(.bold))
                        .foregroundColor(theme.scheme.onSurface)
                    Text("Version 1.0.0 (1)")
                        .font(.caption)
                        .foregroundColor(theme.scheme.onSurfaceVariant)
                }
                .padding(.vertical, 12)

                VStack(spacing: 10) {
                    linkRow("Source code on GitHub", icon: "link", url: SudokuConstants.githubRepository)
                    linkRow("Report issue on GitHub", icon: "exclamationmark.bug", url: SudokuConstants.githubNewIssue)
                    linkRow("Join us on Telegram", icon: "paperplane.fill", url: SudokuConstants.telegramChannel)
                    linkRow("Help translate (Weblate)", icon: "globe", url: SudokuConstants.weblateEngage)
                }
                .padding(14)
                .background(theme.scheme.surfaceVariant)
                .clipShape(RoundedRectangle(cornerRadius: 16))

                VStack(alignment: .leading, spacing: 8) {
                    Text("Donation")
                        .font(.headline)
                        .foregroundColor(theme.scheme.primary)
                    Text("This app is free and ad-free forever. You can support the developer below:")
                        .font(.caption)
                        .foregroundColor(theme.scheme.onSurfaceVariant)
                    donationRow("Bitcoin", SudokuConstants.cryptoBTC)
                    donationRow("TON", SudokuConstants.cryptoTON)
                    donationRow("USDT (TRC20)", SudokuConstants.cryptoUSDTTRC20)
                    donationRow("MIR", SudokuConstants.cardMIR)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(14)
                .background(theme.scheme.surfaceVariant)
                .clipShape(RoundedRectangle(cornerRadius: 16))
            }
            .padding(16)
        }
        .background(theme.scheme.background.ignoresSafeArea())
        .navigationTitle("About")
    }

    private func linkRow(_ title: String, icon: String, url: String) -> some View {
        Link(destination: URL(string: url)!) {
            HStack {
                Image(systemName: icon).foregroundColor(theme.scheme.primary)
                Text(title).font(.subheadline.weight(.medium)).foregroundColor(theme.scheme.onSurface)
                Spacer()
                Image(systemName: "arrow.up.right").font(.caption).foregroundColor(theme.scheme.onSurfaceVariant)
            }
            .padding(.vertical, 6)
        }
    }

    private func donationRow(_ label: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label)
                .font(.caption.weight(.semibold))
                .foregroundColor(theme.scheme.onSurfaceVariant)
            Text(value)
                .font(.caption.monospaced())
                .foregroundColor(theme.scheme.onSurface)
                .textSelection(.enabled)
        }
        .padding(.top, 4)
    }
}

// MARK: - Settings

public struct SettingsCategoriesView: View {
    @ObservedObject var viewModel: SettingsViewModel
    @Environment(\.appTheme) private var theme
    @State private var showClearHistoryConfirm = false
    @State private var clearedMessage = false

    public init(viewModel: SettingsViewModel) {
        self.viewModel = viewModel
    }

    public var body: some View {
        ScrollView {
            VStack(spacing: 12) {
                NavigationLink {
                    SettingsAppearanceView(viewModel: viewModel)
                } label: {
                    categoryCard("Appearance", "Dark theme, color scheme, board theme, date format…")
                }
                .accessibilityIdentifier("settings_appearance_link")

                NavigationLink {
                    SettingsGameplayView(viewModel: viewModel)
                } label: {
                    categoryCard("Gameplay", "Input method, mistake limit, timer…")
                }
                .accessibilityIdentifier("settings_gameplay_link")

                NavigationLink {
                    SettingsAssistanceView(viewModel: viewModel)
                } label: {
                    categoryCard("Assistance", "Mistakes checking, highlight identical values, remaining uses…")
                }
                .accessibilityIdentifier("settings_assistance_link")

                NavigationLink {
                    SettingsAdvancedHintView(viewModel: viewModel)
                } label: {
                    categoryCard("Smart hint", "Step-by-step hints, technique levels, forcing chains…")
                }
                .accessibilityIdentifier("settings_hint_link")

                NavigationLink {
                    SettingsOtherView(viewModel: viewModel) {
                        showClearHistoryConfirm = true
                    }
                } label: {
                    categoryCard("Other", "Remember type and difficulty, keep screen awake, reset stats…")
                }
                .accessibilityIdentifier("settings_other_link")
            }
            .padding(16)
        }
        .background(theme.scheme.background.ignoresSafeArea())
        .navigationTitle("Settings")
        .onAppear { viewModel.notifyChanged() }
        .confirmationDialog(
            "Clear all statistics",
            isPresented: $showClearHistoryConfirm,
            titleVisibility: .visible
        ) {
            Button("Yes", role: .destructive) {
                if viewModel.clearHistory() {
                    clearedMessage = true
                }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("This will delete all progress, game history and records. Your folders and their puzzles will be kept. This cannot be undone.")
        }
        .alert("Deleted", isPresented: $clearedMessage) {
            Button("OK", role: .cancel) {}
        } message: {
            Text("All statistics and game history have been cleared.")
        }
    }

    private func categoryCard(_ title: String, _ subtitle: String) -> some View {
        HStack {
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.headline)
                    .foregroundColor(theme.scheme.onSurface)
                Text(subtitle)
                    .font(.caption)
                    .foregroundColor(theme.scheme.onSurfaceVariant)
            }
            Spacer()
            Image(systemName: "chevron.right")
                .foregroundColor(theme.scheme.onSurfaceVariant)
        }
        .padding(14)
        .background(theme.scheme.surfaceVariant)
        .clipShape(RoundedRectangle(cornerRadius: 16))
    }
}

public struct SettingsAppearanceView: View {
    @ObservedObject var viewModel: SettingsViewModel
    @Environment(\.appTheme) private var theme
    @State private var customSeedHex = ""
    @State private var hexError = false

    public init(viewModel: SettingsViewModel) {
        self.viewModel = viewModel
    }

    public var body: some View {
        let store = viewModel.settingsStore
        let themeStore = viewModel.themeStore
        let _ = viewModel.revision

        Form {
            Section("Dark theme") {
                Picker("Dark theme", selection: Binding(
                    get: { themeStore.darkTheme },
                    set: { themeStore.darkTheme = $0; viewModel.notifyChanged() }
                )) {
                    Text("Follow system").tag(0)
                    Text("Off").tag(1)
                    Text("On").tag(2)
                }
                .pickerStyle(.segmented)

                Toggle("Pure black dark theme", isOn: Binding(
                    get: { themeStore.amoledBlack },
                    set: { themeStore.amoledBlack = $0; viewModel.notifyChanged() }
                ))
            }

            Section("App theme") {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 72), spacing: 10)], spacing: 10) {
                    ForEach(ThemePresets.presets) { preset in
                        Button {
                            if preset.isDynamic {
                                themeStore.dynamicColors = true
                                themeStore.isUserDefinedSeedColor = false
                            } else {
                                themeStore.dynamicColors = false
                                themeStore.isUserDefinedSeedColor = false
                                if let c = preset.color {
                                    themeStore.themeColorSeed = c.argbInt32
                                }
                            }
                            viewModel.notifyChanged()
                        } label: {
                            VStack(spacing: 4) {
                                Circle()
                                    .fill(preset.color ?? theme.scheme.primary)
                                    .frame(width: 34, height: 34)
                                    .overlay(
                                        Circle().stroke(
                                            Color.primary,
                                            lineWidth: (!themeStore.isUserDefinedSeedColor && ((preset.isDynamic && themeStore.dynamicColors) || (!preset.isDynamic && !themeStore.dynamicColors && currentMatches(preset)))) ? 2.5 : 0
                                        )
                                    )
                                Text(preset.name)
                                    .font(.caption2)
                                    .foregroundColor(theme.scheme.onSurface)
                                    .lineLimit(1)
                            }
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.vertical, 4)

                Picker("Monet style", selection: Binding(
                    get: { themeStore.themePaletteStyle },
                    set: { themeStore.themePaletteStyle = $0; viewModel.notifyChanged() }
                )) {
                    ForEach(PaletteStyle.allCases, id: \.rawValue) { style in
                        Text(style.displayName).tag(style.rawValue)
                    }
                }

                HStack {
                    TextField("Custom color (#RRGGBB)", text: $customSeedHex)
                        .autocapitalization(.none)
                        .disableAutocorrection(true)
                    Button("Apply") {
                        if let parsed = parseHexColor(customSeedHex) {
                            themeStore.dynamicColors = false
                            themeStore.isUserDefinedSeedColor = true
                            themeStore.themeColorSeed = parsed.argbInt32
                            hexError = false
                            viewModel.notifyChanged()
                        } else {
                            hexError = true
                        }
                    }
                }
                if hexError {
                    Text("Not a color").font(.caption).foregroundColor(.red)
                }
            }

            Section("Sudoku board theme") {
                Toggle("Apply accent colors", isOn: Binding(
                    get: { themeStore.monetSudokuBoard },
                    set: { themeStore.monetSudokuBoard = $0; viewModel.notifyChanged() }
                ))
                Toggle("Cross highlight", isOn: Binding(
                    get: { themeStore.boardCrossHighlight },
                    set: { themeStore.boardCrossHighlight = $0; viewModel.notifyChanged() }
                ))
                Toggle("Position lines", isOn: Binding(
                    get: { store.positionLines },
                    set: { store.positionLines = $0; viewModel.notifyChanged() }
                ))
                Picker("Board font size", selection: Binding(
                    get: { store.fontSize },
                    set: { store.fontSize = $0; viewModel.notifyChanged() }
                )) {
                    Text("Automatic").tag(0)
                    Text("Small").tag(1)
                    Text("Medium").tag(2)
                    Text("Large").tag(3)
                }
            }

            Section("Date format") {
                TextField("Custom date format", text: Binding(
                    get: { store.dateFormat },
                    set: { store.dateFormat = $0; viewModel.notifyChanged() }
                ))
                .autocapitalization(.none)
                Text("Enter date pattern according to NSDateFormatter")
                    .font(.caption)
                    .foregroundColor(.secondary)
            }
        }
        .navigationTitle("Appearance")
    }

    private func currentMatches(_ preset: ThemePresets.Preset) -> Bool {
        guard let c = preset.color else { return false }
        return viewModel.themeStore.themeColorSeed == c.argbInt32
    }

    private func parseHexColor(_ input: String) -> Color? {
        var hex = input.trimmingCharacters(in: .whitespacesAndNewlines)
        if hex.hasPrefix("#") { hex.removeFirst() }
        guard hex.count == 6, let value = UInt32(hex, radix: 16) else { return nil }
        let r = Double((value >> 16) & 0xff) / 255.0
        let g = Double((value >> 8) & 0xff) / 255.0
        let b = Double(value & 0xff) / 255.0
        return Color(red: r, green: g, blue: b)
    }
}

public struct SettingsGameplayView: View {
    @ObservedObject var viewModel: SettingsViewModel

    public init(viewModel: SettingsViewModel) {
        self.viewModel = viewModel
    }

    public var body: some View {
        let store = viewModel.settingsStore
        let _ = viewModel.revision
        Form {
            Section("Input method") {
                Picker("Input method", selection: Binding(
                    get: { store.inputMethod },
                    set: { store.inputMethod = $0; viewModel.notifyChanged() }
                )) {
                    Text("Cell first").tag(0)
                    Text("Value first").tag(1)
                }
                .pickerStyle(.segmented)
            }

            Section("Gameplay") {
                Toggle("Mistakes limit", isOn: Binding(
                    get: { store.mistakesLimit },
                    set: { store.mistakesLimit = $0; viewModel.notifyChanged() }
                ))
                Text("Game over after 3 mistakes").font(.caption).foregroundColor(.secondary)

                Toggle("Disable hints", isOn: Binding(
                    get: { store.hintsDisabled },
                    set: { store.hintsDisabled = $0; viewModel.notifyChanged() }
                ))

                Toggle("Show timer", isOn: Binding(
                    get: { store.timerEnabled },
                    set: { store.timerEnabled = $0; viewModel.notifyChanged() }
                ))

                Toggle("Reset the timer on game reset", isOn: Binding(
                    get: { store.resetTimerEnabled },
                    set: { store.resetTimerEnabled = $0; viewModel.notifyChanged() }
                ))

                Toggle("Function panel above numbers", isOn: Binding(
                    get: { store.funKeyboardOverNumbers },
                    set: { store.funKeyboardOverNumbers = $0; viewModel.notifyChanged() }
                ))
            }
        }
        .navigationTitle("Gameplay")
    }
}

public struct SettingsAssistanceView: View {
    @ObservedObject var viewModel: SettingsViewModel

    public init(viewModel: SettingsViewModel) {
        self.viewModel = viewModel
    }

    public var body: some View {
        let store = viewModel.settingsStore
        let _ = viewModel.revision
        Form {
            Section("Assistance") {
                Picker("Mistakes checking", selection: Binding(
                    get: { store.highlightMistakes },
                    set: { store.highlightMistakes = $0; viewModel.notifyChanged() }
                )) {
                    Text("Off").tag(0)
                    Text("Rule violations").tag(1)
                    Text("Compare with solution").tag(2)
                }

                Toggle("Highlight identical values", isOn: Binding(
                    get: { store.highlightIdentical },
                    set: { store.highlightIdentical = $0; viewModel.notifyChanged() }
                ))

                Toggle("Remaining uses", isOn: Binding(
                    get: { store.remainingUse },
                    set: { store.remainingUse = $0; viewModel.notifyChanged() }
                ))

                Toggle("Auto erase notes", isOn: Binding(
                    get: { store.autoEraseNotes },
                    set: { store.autoEraseNotes = $0; viewModel.notifyChanged() }
                ))
            }
        }
        .navigationTitle("Assistance")
    }
}

public struct SettingsAdvancedHintView: View {
    @ObservedObject var viewModel: SettingsViewModel

    public init(viewModel: SettingsViewModel) {
        self.viewModel = viewModel
    }

    public var body: some View {
        let store = viewModel.settingsStore
        let _ = viewModel.revision
        let hint = store.advancedHintSettings

        Form {
            Section("Smart hint") {
                Toggle("Use hints", isOn: Binding(
                    get: { !store.hintsDisabled },
                    set: { store.hintsDisabled = !$0; viewModel.notifyChanged() }
                ))

                Toggle("Step-by-step hints", isOn: Binding(
                    get: { store.advancedHintEnabled },
                    set: { store.advancedHintEnabled = $0; viewModel.notifyChanged() }
                ))

                Text("Explains a move step by step. To reveal a selected cell, use the hint menu (+30 s).")
                    .font(.caption)
                    .foregroundColor(.secondary)
            }

            Section("Hint level") {
                ForEach(HintLevel.allCases, id: \.self) { level in
                    Button {
                        var updated = hint
                        updated.level = level
                        store.advancedHintSettings = updated
                        viewModel.notifyChanged()
                    } label: {
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(level.displayName)
                                    .foregroundColor(themeTextColor)
                                Text(level.detailText)
                                    .font(.caption)
                                    .foregroundColor(.secondary)
                            }
                            Spacer()
                            if hint.level == level {
                                Image(systemName: "checkmark").foregroundColor(.accentColor)
                            }
                        }
                    }
                }
            }

            Section("Singles to use") {
                Toggle("Last empty cell", isOn: Binding(
                    get: { hint.fullHouse },
                    set: { var u = hint; u.fullHouse = $0; store.advancedHintSettings = u; viewModel.notifyChanged() }
                ))
                Toggle("Naked single", isOn: Binding(
                    get: { hint.nakedSingle },
                    set: { var u = hint; u.nakedSingle = $0; store.advancedHintSettings = u; viewModel.notifyChanged() }
                ))
                Toggle("Hidden single", isOn: Binding(
                    get: { hint.hiddenSingle },
                    set: { var u = hint; u.hiddenSingle = $0; store.advancedHintSettings = u; viewModel.notifyChanged() }
                ))
                if !hint.allowForcingChains && hint.level == .chains {
                    Text("Forcing chains require all three singles techniques")
                        .font(.caption)
                        .foregroundColor(.orange)
                }
            }

            Section("Mistakes") {
                Toggle("Check for mistakes", isOn: Binding(
                    get: { hint.checkWrongValue },
                    set: { var u = hint; u.checkWrongValue = $0; store.advancedHintSettings = u; viewModel.notifyChanged() }
                ))
                Text("Find incorrect entries before suggesting a move")
                    .font(.caption)
                    .foregroundColor(.secondary)
            }
        }
        .navigationTitle("Smart hint")
    }

    private var themeTextColor: Color { .primary }
}

public struct SettingsOtherView: View {
    @ObservedObject var viewModel: SettingsViewModel
    let onRequestClearHistory: () -> Void
    @State private var tipsResetAlert = false

    public init(viewModel: SettingsViewModel, onRequestClearHistory: @escaping () -> Void) {
        self.viewModel = viewModel
        self.onRequestClearHistory = onRequestClearHistory
    }

    public var body: some View {
        let store = viewModel.settingsStore
        let _ = viewModel.revision
        Form {
            Section("Other") {
                Toggle("Remember type and difficulty", isOn: Binding(
                    get: { store.saveSelectedGameDifficultyType },
                    set: { store.saveSelectedGameDifficultyType = $0; viewModel.notifyChanged() }
                ))

                Toggle("Keep screen awake", isOn: Binding(
                    get: { store.keepScreenOn },
                    set: { store.keepScreenOn = $0; viewModel.notifyChanged() }
                ))

                Button("Reset all tutorial tips") {
                    viewModel.resetTipCards()
                    tipsResetAlert = true
                }
            }

            Section("Statistics") {
                Button("Clear all statistics", role: .destructive) {
                    onRequestClearHistory()
                }
                Text("This will delete all progress, game history and records. Your folders and their puzzles will be kept. This cannot be undone.")
                    .font(.caption)
                    .foregroundColor(.secondary)
            }
        }
        .navigationTitle("Other")
        .alert("Tutorial tips reset!", isPresented: $tipsResetAlert) {
            Button("OK", role: .cancel) {}
        }
    }
}
