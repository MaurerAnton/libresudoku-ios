// SPDX-License-Identifier: GPL-3.0-only
import SwiftUI
import LibreSudokuCore

public struct CreateSudokuView: View {
    @ObservedObject var viewModel: CreateSudokuViewModel
    @Environment(\.appTheme) private var theme
    @Environment(\.dismiss) private var dismiss

    @State private var showImportStringDialog = false
    @State private var puzzleString = ""
    @State private var settings = GameSettings()

    public init(viewModel: CreateSudokuViewModel) {
        self.viewModel = viewModel
    }

    public var body: some View {
        ScrollView {
            VStack(spacing: 12) {
                // Type & difficulty pickers
                HStack {
                    Menu {
                        ForEach([GameType.default6x6, .default9x9, .default12x12], id: \.self) { t in
                            Button(t.displayName) { viewModel.changeGameType(t) }
                        }
                    } label: {
                        HStack(spacing: 4) {
                            Text(viewModel.gameType.displayName).font(.subheadline.weight(.semibold))
                            Image(systemName: "chevron.down").font(.caption)
                        }
                        .padding(.horizontal, 12).padding(.vertical, 8)
                        .background(theme.scheme.surfaceVariant)
                        .clipShape(Capsule())
                    }
                    .accessibilityIdentifier("create_type_picker")

                    Menu {
                        ForEach(GameDifficulty.allCases, id: \.self) { d in
                            Button(d.displayName) { viewModel.changeGameDifficulty(d) }
                        }
                    } label: {
                        HStack(spacing: 4) {
                            Text(viewModel.gameDifficulty.displayName).font(.subheadline.weight(.semibold))
                            Image(systemName: "chevron.down").font(.caption)
                        }
                        .padding(.horizontal, 12).padding(.vertical, 8)
                        .background(theme.scheme.surfaceVariant)
                        .clipShape(Capsule())
                    }
                    .accessibilityIdentifier("create_difficulty_picker")

                    Spacer()

                    Button("Set") {
                        puzzleString = viewModel.importStringValue
                        showImportStringDialog = true
                    }
                    .font(.caption.weight(.semibold))
                    .padding(.horizontal, 10).padding(.vertical, 6)
                    .background(theme.scheme.surfaceVariant)
                    .clipShape(Capsule())
                    .accessibilityIdentifier("create_set_from_string")
                }

                SudokuBoardView(
                    board: viewModel.gameBoard,
                    gameType: viewModel.gameType,
                    selectedCell: viewModel.currCell,
                    settings: GameSettings(),
                    theme: theme,
                    highlightIdentical: viewModel.highlightIdentical,
                    onCellTap: { r, c, _ in
                        _ = viewModel.processInput(cell: viewModel.gameBoard[r][c])
                    }
                )
                .padding(.horizontal, 4)

                // Editor toolbar
                HStack(spacing: 6) {
                    editorButton("arrow.uturn.backward", "Undo") { viewModel.toolbarClick(.undo) }
                    editorButton("arrow.uturn.forward", "Redo") { viewModel.toolbarClick(.redo) }
                    editorButton("eraser", "Erase") { viewModel.toolbarClick(.remove) }
                }

                // Number keyboard
                let cols = viewModel.gameType.size == 12 ? 6 : max(6, viewModel.gameType.size)
                let numbers = Array(1...max(cols, viewModel.gameType.size))
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 4), count: cols), spacing: 4) {
                    ForEach(numbers, id: \.self) { num in
                        Button {
                            viewModel.processInputKeyboard(number: num, longTap: false)
                        } label: {
                            Text(String(num, radix: 16).uppercased())
                                .font(.system(size: 22, weight: .bold, design: .rounded))
                                .frame(maxWidth: .infinity)
                                .frame(height: 44)
                                .background(viewModel.digitFirstNumber == num ? theme.scheme.primary.opacity(0.25) : theme.scheme.surfaceVariant)
                                .foregroundColor(theme.scheme.onSurface)
                                .clipShape(Circle())
                        }
                        .accessibilityIdentifier("create_num_\(num)")
                    }
                }

                if case .failed(let error, _) = viewModel.saveState {
                    VStack(spacing: 6) {
                        Text(error.message)
                            .font(.subheadline)
                            .foregroundColor(theme.errorColor)
                        if error.canRetry {
                            Button("Retry") { viewModel.saveGame() }
                                .buttonStyle(.bordered)
                        }
                    }
                } else if viewModel.saveState == .saved {
                    Text("Puzzle saved!")
                        .font(.subheadline.weight(.semibold))
                        .foregroundColor(theme.scheme.primary)
                        .onAppear {
                            DispatchQueue.main.asyncAfter(deadline: .now() + 0.7) {
                                dismiss()
                            }
                        }
                }
            }
            .padding(16)
        }
        .background(theme.scheme.background.ignoresSafeArea())
        .navigationTitle("Create a sudoku")
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                Button("Save") {
                    viewModel.saveGame()
                }
                .disabled(viewModel.isSaving)
                .accessibilityIdentifier("create_save_button")
            }
        }
        .alert("Set from a string", isPresented: $showImportStringDialog) {
            TextField("Puzzle", text: $puzzleString)
                .autocapitalization(.none)
                .disableAutocorrection(true)
            Button("OK") {
                if viewModel.setFromString(puzzleString) {
                    viewModel.importStringValue = ""
                    viewModel.importTextFieldError = false
                } else {
                    viewModel.importTextFieldError = true
                }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Enter a puzzle in string form. Empty cells are indicated by a \".\" or a \"0\"")
        }
    }

    private func editorButton(_ icon: String, _ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 2) {
                Image(systemName: icon).font(.system(size: 18, weight: .semibold))
                Text(title).font(.caption2)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 8)
            .background(theme.scheme.surfaceVariant)
            .foregroundColor(theme.scheme.onSurface)
            .clipShape(RoundedRectangle(cornerRadius: 12))
        }
    }
}

public struct ImportFromFileView: View {
    @ObservedObject var viewModel: ImportFromFileViewModel
    let fileData: Data
    @Environment(\.appTheme) private var theme
    @Environment(\.dismiss) private var dismiss

    @State private var folderName = ""

    public init(viewModel: ImportFromFileViewModel, fileData: Data) {
        self.viewModel = viewModel
        self.fileData = fileData
    }

    public var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                if viewModel.isLoading {
                    ProgressView("Loading…")
                } else if viewModel.importError {
                    Text("Failed to import")
                        .foregroundColor(theme.errorColor)
                } else {
                    Text("\(viewModel.sudokuListToImport.count) puzzles to import")
                        .font(.headline)
                        .foregroundColor(theme.scheme.onSurface)

                    Picker("Difficulty", selection: Binding(
                        get: { viewModel.difficultyForImport },
                        set: { viewModel.setDifficulty($0) }
                    )) {
                        ForEach(GameDifficulty.gameChoices, id: \.self) { d in
                            Text(d.displayName).tag(d)
                        }
                    }
                    .pickerStyle(.segmented)

                    if viewModel.folderUid == -1 {
                        TextField("Folder name", text: $folderName)
                            .textFieldStyle(.roundedBorder)
                    }

                    ForEach(Array(viewModel.sudokuListToImport.prefix(10).enumerated()), id: \.offset) { _, board in
                        if let cells = try? SudokuParser().parseBoard(board: board, gameType: .default9x9, locked: true) {
                            SudokuBoardView(
                                board: cells,
                                gameType: .default9x9,
                                settings: GameSettings(),
                                theme: theme,
                                locked: true
                            )
                        }
                    }

                    Button {
                        viewModel.saveImported(folderName: folderName.isEmpty ? nil : folderName)
                    } label: {
                        Text(viewModel.isSaved ? "Saved" : "Import")
                            .font(.headline)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 12)
                            .background(theme.scheme.primary)
                            .foregroundColor(theme.scheme.onPrimary)
                            .clipShape(RoundedRectangle(cornerRadius: 12))
                    }
                    .accessibilityIdentifier("import_confirm_button")
                }
            }
            .padding(16)
        }
        .background(theme.scheme.background.ignoresSafeArea())
        .navigationTitle("From a file")
        .onAppear {
            viewModel.readData(fileData)
        }
    }
}

public struct ImportPuzzleView: View {
    @ObservedObject var viewModel: ImportPuzzleViewModel
    @Environment(\.appTheme) private var theme
    @Environment(\.dismiss) private var dismiss

    @State private var linkInput = ""
    public var onOpenGame: ((Int64) -> Void)?
    public var onOpenFolder: ((Int64) -> Void)?

    public init(
        viewModel: ImportPuzzleViewModel,
        onOpenGame: ((Int64) -> Void)? = nil,
        onOpenFolder: ((Int64) -> Void)? = nil
    ) {
        self.viewModel = viewModel
        self.onOpenGame = onOpenGame
        self.onOpenFolder = onOpenFolder
    }

    public var body: some View {
        ScrollView {
            VStack(spacing: 14) {
                Text("Paste the LibreSudoku link from a message or QR scanner.")
                    .font(.subheadline)
                    .foregroundColor(theme.scheme.onSurfaceVariant)

                HStack {
                    TextField("libresudoku://p/...", text: $linkInput)
                        .autocapitalization(.none)
                        .disableAutocorrection(true)
                        .textFieldStyle(.roundedBorder)
                        .accessibilityIdentifier("import_link_field")
                    Button("Paste link") {
                        viewModel.sendEvent(.pasteLink(linkInput))
                    }
                    .buttonStyle(.borderedProminent)
                    .accessibilityIdentifier("import_paste_button")
                }

                if viewModel.uiState.isChecking {
                    HStack(spacing: 8) {
                        ProgressView()
                        Text("Checking puzzle…")
                    }
                }

                if let error = viewModel.uiState.error {
                    Text(error)
                        .font(.subheadline)
                        .foregroundColor(theme.errorColor)
                        .multilineTextAlignment(.center)
                }

                if let preview = viewModel.uiState.preview {
                    VStack(spacing: 12) {
                        Text("Shared puzzle")
                            .font(.headline)
                            .foregroundColor(theme.scheme.primary)

                        SudokuBoardView(
                            board: preview.cells,
                            gameType: preview.board.type,
                            cages: preview.cages,
                            settings: GameSettings(),
                            theme: theme,
                            locked: true
                        )

                        if preview.resumeId != nil {
                            Text("You have an unfinished game with this puzzle.")
                                .font(.caption)
                                .foregroundColor(theme.scheme.onSurfaceVariant)
                        }

                        Button("Play") {
                            viewModel.sendEvent(.startGame)
                            drainAndNavigate()
                        }
                        .buttonStyle(.borderedProminent)
                        .frame(maxWidth: .infinity)
                        .accessibilityIdentifier("import_play_button")

                        if preview.resumeId != nil {
                            Button("Continue") {
                                viewModel.sendEvent(.continueGame)
                                drainAndNavigate()
                            }
                            .buttonStyle(.bordered)
                            .frame(maxWidth: .infinity)
                            .accessibilityIdentifier("import_continue_button")
                        }

                        Button("Add to folder") {
                            viewModel.sendEvent(.showFolderDialog)
                        }
                        .buttonStyle(.bordered)
                        .frame(maxWidth: .infinity)
                        .accessibilityIdentifier("import_add_folder_button")

                        if case .choose(let folders) = viewModel.uiState.folderDialog {
                            VStack(spacing: 6) {
                                ForEach(folders) { folder in
                                    Button(folder.name) {
                                        viewModel.sendEvent(.addToFolder(folder.uid))
                                        drainAndNavigate()
                                    }
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 8)
                                    .background(theme.scheme.surfaceVariant)
                                    .clipShape(RoundedRectangle(cornerRadius: 10))
                                }
                                Button("Create new") {
                                    viewModel.sendEvent(.showCreateFolder)
                                }
                                .font(.caption.weight(.semibold))
                            }
                        } else if case .create(let draft) = viewModel.uiState.folderDialog {
                            HStack {
                                TextField("Folder name", text: Binding(
                                    get: { draft },
                                    set: { viewModel.sendEvent(.changeFolderName($0)) }
                                ))
                                .textFieldStyle(.roundedBorder)
                                Button("Create") {
                                    viewModel.sendEvent(.createFolder)
                                    drainAndNavigate()
                                }
                                .buttonStyle(.borderedProminent)
                            }
                        }
                    }
                }
            }
            .padding(16)
        }
        .background(theme.scheme.background.ignoresSafeArea())
        .navigationTitle("Open puzzle link")
    }

    private func drainAndNavigate() {
        for effect in viewModel.drainEffects() {
            switch effect {
            case .navigateBack: dismiss()
            case .openGame(let uid): onOpenGame?(uid)
            case .openFolder(let fid): onOpenFolder?(fid)
            }
        }
    }
}

private extension ExploreFolderViewModel {
    var databaseRef: AppDatabase { database }
}
