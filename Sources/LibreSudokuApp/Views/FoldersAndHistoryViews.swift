// SPDX-License-Identifier: GPL-3.0-only
import SwiftUI
import UniformTypeIdentifiers
import LibreSudokuCore

public struct FoldersView: View {
    @ObservedObject var viewModel: FoldersViewModel
    @EnvironmentObject var settingsVM: SettingsViewModel
    @Environment(\.appTheme) private var theme

    @State private var showCreateFolder = false
    @State private var showRenameFolder = false
    @State private var newFolderName = ""
    @State private var folderToDelete: Folder?

    public init(viewModel: FoldersViewModel) {
        self.viewModel = viewModel
    }

    public var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                // Help card
                VStack(alignment: .leading, spacing: 6) {
                    Text("Folders")
                        .font(.headline)
                        .foregroundColor(theme.scheme.primary)
                    Text("Manage your folders and import Sudoku puzzles from files.")
                        .font(.subheadline)
                        .foregroundColor(theme.scheme.onSurface)
                    Text("Supported file types:\n.sdm (or .txt with the same structure)\n.opensudoku\n.1gsudoku")
                        .font(.caption)
                        .foregroundColor(theme.scheme.onSurfaceVariant)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(14)
                .background(theme.scheme.surfaceVariant)
                .clipShape(RoundedRectangle(cornerRadius: 16))

                // Create folder button
                Button {
                    newFolderName = ""
                    showCreateFolder = true
                } label: {
                    Label("Create a folder", systemImage: "folder.badge.plus")
                        .font(.subheadline.weight(.semibold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                        .background(theme.scheme.primaryContainer)
                        .foregroundColor(theme.scheme.onPrimaryContainer)
                        .clipShape(RoundedRectangle(cornerRadius: 14))
                }
                .accessibilityIdentifier("create_folder_button")

                if !viewModel.lastSavedGames.isEmpty {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Recently played games")
                            .font(.subheadline.weight(.semibold))
                            .foregroundColor(theme.scheme.onSurfaceVariant)
                        ForEach(viewModel.lastSavedGames) { recent in
                            NavigationLink {
                                GameView(viewModel: GameViewModel(
                                    gameUid: recent.uid,
                                    database: viewModel.databaseRef,
                                    settingsStore: settingsVM.settingsStore
                                ))
                            } label: {
                                HStack {
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text("\(recent.difficulty.displayName) \(recent.type.displayName)")
                                            .font(.subheadline.weight(.semibold))
                                            .foregroundColor(theme.scheme.onSurface)
                                        Text("Time: \(recent.timer.formattedDurationString())")
                                            .font(.caption)
                                            .foregroundColor(theme.scheme.onSurfaceVariant)
                                    }
                                    Spacer()
                                    Image(systemName: "chevron.right")
                                        .foregroundColor(theme.scheme.onSurfaceVariant)
                                }
                                .padding(12)
                                .background(theme.scheme.surfaceVariant)
                                .clipShape(RoundedRectangle(cornerRadius: 12))
                            }
                        }
                    }
                }

                if viewModel.folders.isEmpty {
                    Text("No folders yet")
                        .font(.subheadline)
                        .foregroundColor(theme.scheme.onSurfaceVariant)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 24)
                } else {
                    VStack(spacing: 8) {
                        ForEach(viewModel.folders) { item in
                            NavigationLink {
                                ExploreFolderView(viewModel: ExploreFolderViewModel(
                                    folderUid: item.folder.uid,
                                    database: viewModel.databaseRef
                                ))
                            } label: {
                                HStack {
                                    Image(systemName: "folder.fill")
                                        .foregroundColor(theme.scheme.primary)
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(item.folder.name)
                                            .font(.subheadline.weight(.semibold))
                                            .foregroundColor(theme.scheme.onSurface)
                                        Text(item.puzzleCount == 0 ? "Empty" : "\(item.puzzleCount) puzzles")
                                            .font(.caption)
                                            .foregroundColor(theme.scheme.onSurfaceVariant)
                                    }
                                    Spacer()
                                    Image(systemName: "chevron.right")
                                        .foregroundColor(theme.scheme.onSurfaceVariant)
                                }
                                .padding(12)
                                .background(theme.scheme.surfaceVariant)
                                .clipShape(RoundedRectangle(cornerRadius: 14))
                            }
                            .buttonStyle(.plain)
                            .contextMenu {
                                Button {
                                    viewModel.selectedFolder = item.folder
                                    newFolderName = item.folder.name
                                    showRenameFolder = true
                                } label: {
                                    Label("Edit name", systemImage: "pencil")
                                }
                                Button(role: .destructive) {
                                    folderToDelete = item.folder
                                } label: {
                                    Label("Delete a folder", systemImage: "trash")
                                }
                            }
                        }
                    }
                }
            }
            .padding(16)
        }
        .background(theme.scheme.background.ignoresSafeArea())
        .navigationTitle("Folders")
        .onAppear { viewModel.refresh() }
        .alert("Create a folder", isPresented: $showCreateFolder) {
            TextField("Folder name", text: $newFolderName)
            Button("Create") {
                _ = viewModel.createFolder(name: newFolderName)
            }
            Button("Cancel", role: .cancel) {}
        }
        .alert("Edit name", isPresented: $showRenameFolder) {
            TextField("Folder name", text: $newFolderName)
            Button("OK") {
                viewModel.renameFolder(newName: newFolderName)
            }
            Button("Cancel", role: .cancel) {}
        }
        .alert("Delete a folder", isPresented: Binding(
            get: { folderToDelete != nil },
            set: { if !$0 { folderToDelete = nil } }
        )) {
            Button("Delete", role: .destructive) {
                if let f = folderToDelete {
                    viewModel.deleteFolder(uid: f.uid)
                }
                folderToDelete = nil
            }
            Button("Cancel", role: .cancel) { folderToDelete = nil }
        } message: {
            if let f = folderToDelete {
                Text("Delete “\(f.name)” and its unplayed puzzles? Started games and records will stay in your history.")
            }
        }
    }
}

public extension FoldersViewModel {
    var databaseRef: AppDatabase { database }
}

public struct ExploreFolderView: View {
    @ObservedObject var viewModel: ExploreFolderViewModel
    @EnvironmentObject var settingsVM: SettingsViewModel
    @Environment(\.appTheme) private var theme

    @State private var showImportFile = false
    @State private var showGenerateSheet = false
    @State private var showMoveSheet = false
    @State private var showImportPicker = false
    @State private var importedFileData: Data?

    public init(viewModel: ExploreFolderViewModel) {
        self.viewModel = viewModel
    }

    public var body: some View {
        ScrollView {
            VStack(spacing: 12) {
                if viewModel.games.isEmpty {
                    Text("This folder is empty")
                        .font(.subheadline)
                        .foregroundColor(theme.scheme.onSurfaceVariant)
                        .padding(.vertical, 32)
                } else {
                    ForEach(viewModel.games, id: \.0.uid) { pair in
                        gameRow(board: pair.0, saved: pair.1)
                    }
                }
            }
            .padding(16)
        }
        .background(theme.scheme.background.ignoresSafeArea())
        .navigationTitle(viewModel.folder?.name ?? "Folder")
        .toolbar {
            ToolbarItemGroup(placement: .navigationBarTrailing) {
                Button {
                    viewModel.inSelectionMode.toggle()
                    if !viewModel.inSelectionMode { viewModel.selectedBoards = [] }
                } label: {
                    Image(systemName: viewModel.inSelectionMode ? "checkmark.circle.fill" : "checkmark.circle")
                }
                .accessibilityIdentifier("folder_select_toggle")

                Menu {
                    Button {
                        showImportPicker = true
                    } label: {
                        Label("Import from a file", systemImage: "doc.badge.plus")
                    }
                    Button {
                        showGenerateSheet = true
                    } label: {
                        Label("Add sudoku", systemImage: "wand.and.stars")
                    }
                } label: {
                    Image(systemName: "plus.circle")
                }
                .accessibilityIdentifier("folder_add_menu")
            }
        }
        .safeAreaInset(edge: .bottom) {
            if viewModel.inSelectionMode && !viewModel.selectedBoards.isEmpty {
                HStack(spacing: 10) {
                    Button("Move selected") {
                        showMoveSheet = true
                    }
                    .buttonStyle(.bordered)
                    Button("Delete selected", role: .destructive) {
                        viewModel.removeSelectedFromFolder()
                    }
                    .buttonStyle(.borderedProminent)
                }
                .padding(12)
                .frame(maxWidth: .infinity)
                .background(theme.scheme.surfaceVariant)
            } else if let genState = viewModel.generation.state as GenerationState?, case .running(let progress) = genState {
                HStack {
                    ProgressView()
                    Text("Generating \(progress.completed)/\(progress.total)")
                    Spacer()
                    Button("Cancel") { viewModel.generation.cancel() }
                }
                .padding(12)
                .background(theme.scheme.surfaceVariant)
            }
        }
        .fileImporter(
            isPresented: $showImportPicker,
            allowedContentTypes: [.plainText, .xml, .json, .data],
            allowsMultipleSelection: false
        ) { result in
            if case .success(let urls) = result, let url = urls.first {
                let _ = url.startAccessingSecurityScopedResource()
                defer { url.stopAccessingSecurityScopedResource() }
                importedFileData = try? Data(contentsOf: url)
                if importedFileData != nil { showImportFile = true }
            }
        }
        .sheet(isPresented: $showImportFile) {
            if let data = importedFileData {
                NavigationStack {
                    ImportFromFileView(
                        viewModel: ImportFromFileViewModel(database: viewModel.databaseRef, folderUid: viewModel.folderUid),
                        fileData: data
                    )
                }
            }
        }
        .sheet(isPresented: $showGenerateSheet) {
            GeneratePuzzlesSheet { type, difficulty, count in
                viewModel.generatePuzzles(type: type, difficulty: difficulty, count: count)
            }
        }
        .confirmationDialog("Move selected", isPresented: $showMoveSheet, titleVisibility: .visible) {
            ForEach(viewModel.folders.filter { $0.uid != viewModel.folderUid }) { folder in
                Button(folder.name) {
                    viewModel.moveSelected(to: folder.uid)
                }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Select the folder to which you want to move the selected games")
        }
        .onAppear { viewModel.refresh() }
    }

    private func gameRow(board: SudokuBoard, saved: SavedGame?) -> some View {
        let selected = viewModel.selectedBoards.contains { $0.uid == board.uid }
        return HStack(spacing: 10) {
            if viewModel.inSelectionMode {
                Image(systemName: selected ? "checkmark.square.fill" : "square")
                    .foregroundColor(selected ? theme.scheme.primary : theme.scheme.onSurfaceVariant)
            }
            if viewModel.inSelectionMode {
                Button {
                    viewModel.toggleSelection(board)
                } label: {
                    rowContent(board: board, saved: saved)
                }
                .buttonStyle(.plain)
            } else {
                HStack(spacing: 8) {
                    NavigationLink {
                        GameView(viewModel: GameViewModel(
                            gameUid: board.uid,
                            database: viewModel.databaseRef,
                            settingsStore: settingsVM.settingsStore
                        ))
                    } label: {
                        rowContent(board: board, saved: saved)
                    }
                    .buttonStyle(.plain)

                    NavigationLink {
                        CreateSudokuView(viewModel: CreateSudokuViewModel(
                            database: viewModel.databaseRef,
                            settingsStore: settingsVM.settingsStore,
                            gameUid: board.uid,
                            folderUid: viewModel.folderUid
                        ))
                    } label: {
                        Image(systemName: "pencil")
                            .font(.subheadline.weight(.semibold))
                            .padding(10)
                            .background(theme.scheme.surfaceVariant)
                            .foregroundColor(theme.scheme.primary)
                            .clipShape(RoundedRectangle(cornerRadius: 10))
                    }
                    .accessibilityLabel("Edit sudoku")
                }
            }
        }
    }

    private func rowContent(board: SudokuBoard, saved: SavedGame?) -> some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text("\(board.difficulty.displayName) \(board.type.displayName)")
                    .font(.subheadline.weight(.semibold))
                    .foregroundColor(theme.scheme.onSurface)
                Text(saved?.status.message ?? "Not started")
                    .font(.caption)
                    .foregroundColor(theme.scheme.onSurfaceVariant)
            }
            Spacer()
            Image(systemName: "chevron.right")
                .foregroundColor(theme.scheme.onSurfaceVariant)
        }
        .padding(12)
        .background(theme.scheme.surfaceVariant)
        .clipShape(RoundedRectangle(cornerRadius: 12))
    }
}

private extension ExploreFolderViewModel {
    var databaseRef: AppDatabase { database }
}

public struct GeneratePuzzlesSheet: View {
    @Environment(\.dismiss) private var dismiss
    @State private var type: GameType = .default9x9
    @State private var difficulty: GameDifficulty = .easy
    @State private var count: Int = 1
    let onStart: (GameType, GameDifficulty, Int) -> Void

    public var body: some View {
        NavigationStack {
            Form {
                Picker("Type", selection: $type) {
                    ForEach(GameType.homeChoices, id: \.self) { t in
                        Text(t.displayName).tag(t)
                    }
                }
                Picker("Difficulty", selection: $difficulty) {
                    ForEach(GameDifficulty.gameChoices, id: \.self) { d in
                        Text(d.displayName).tag(d)
                    }
                }
                Stepper("Count: \(count)", value: $count, in: 1...25)
            }
            .navigationTitle("Generate")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Generate") {
                        onStart(type, difficulty, count)
                        dismiss()
                    }
                    .accessibilityIdentifier("generate_confirm_button")
                }
            }
        }
    }
}

public struct HistoryView: View {
    @ObservedObject var viewModel: HistoryViewModel
    @EnvironmentObject var settingsVM: SettingsViewModel
    @Environment(\.appTheme) private var theme
    @State private var showFilters = false

    public init(viewModel: HistoryViewModel) {
        self.viewModel = viewModel
    }

    public var body: some View {
        let items = viewModel.filteredGames
        ScrollView {
            VStack(spacing: 10) {
                HStack {
                    Menu {
                        ForEach(SortEntry.allCases) { entry in
                            Button(entry.rawValue) {
                                viewModel.selectSortEntry(entry)
                            }
                        }
                        Divider()
                        Button(viewModel.sortType == .ascending ? "Ascending" : "Descending") {
                            viewModel.switchSortType()
                        }
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: "arrow.up.arrow.down")
                            Text("Sort: \(viewModel.sortEntry.rawValue)")
                                .font(.caption.weight(.semibold))
                        }
                        .padding(.horizontal, 10).padding(.vertical, 6)
                        .background(theme.scheme.surfaceVariant)
                        .clipShape(Capsule())
                    }

                    Spacer()

                    Button {
                        showFilters = true
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: "line.3.horizontal.decrease.circle")
                            Text(viewModel.filterByGameState.rawValue)
                                .font(.caption.weight(.semibold))
                        }
                        .padding(.horizontal, 10).padding(.vertical, 6)
                        .background(theme.scheme.surfaceVariant)
                        .clipShape(Capsule())
                    }
                    .accessibilityIdentifier("history_filter_button")
                }

                if items.isEmpty {
                    Text("You haven't played yet")
                        .font(.subheadline)
                        .foregroundColor(theme.scheme.onSurfaceVariant)
                        .padding(.vertical, 32)
                } else {
                    ForEach(items, id: \.0.uid) { pair in
                        NavigationLink {
                            SavedGameDetailView(viewModel: SavedGameViewModel(
                                boardUid: pair.0.uid,
                                database: viewModel.databaseRef,
                                settingsStore: settingsVM.settingsStore
                            ))
                        } label: {
                            HStack {
                                VStack(alignment: .leading, spacing: 3) {
                                    Text("\(pair.1.difficulty.displayName) \(pair.1.type.displayName)")
                                        .font(.subheadline.weight(.semibold))
                                        .foregroundColor(theme.scheme.onSurface)
                                    Text("Game #\(pair.0.uid) · \(pair.0.status.message)")
                                        .font(.caption)
                                        .foregroundColor(theme.scheme.onSurfaceVariant)
                                    Text("Time: \(pair.0.timer.formattedDurationString())")
                                        .font(.caption)
                                        .foregroundColor(theme.scheme.onSurfaceVariant)
                                    if !pair.0.status.isFinished {
                                        Text("You can continue this game")
                                            .font(.caption2.weight(.medium))
                                            .foregroundColor(theme.scheme.primary)
                                    }
                                }
                                Spacer()
                                Image(systemName: "chevron.right")
                                    .foregroundColor(theme.scheme.onSurfaceVariant)
                            }
                            .padding(12)
                            .background(theme.scheme.surfaceVariant)
                            .clipShape(RoundedRectangle(cornerRadius: 12))
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .padding(16)
        }
        .background(theme.scheme.background.ignoresSafeArea())
        .navigationTitle("History")
        .onAppear { viewModel.refresh() }
        .sheet(isPresented: $showFilters) {
            NavigationStack {
                Form {
                    Section("State") {
                        ForEach(GameStateFilter.allCases) { f in
                            Button {
                                viewModel.selectFilter(f)
                            } label: {
                                HStack {
                                    Text(f.rawValue)
                                    Spacer()
                                    if viewModel.filterByGameState == f {
                                        Image(systemName: "checkmark").foregroundColor(theme.scheme.primary)
                                    }
                                }
                            }
                        }
                    }
                    Section("Difficulty") {
                        ForEach(GameDifficulty.allCases, id: \.self) { d in
                            Button {
                                viewModel.selectFilter(d)
                            } label: {
                                HStack {
                                    Text(d.displayName)
                                    Spacer()
                                    if viewModel.filterDifficulties.contains(d) {
                                        Image(systemName: "checkmark").foregroundColor(theme.scheme.primary)
                                    }
                                }
                            }
                        }
                    }
                    Section("Type") {
                        ForEach(GameType.homeChoices, id: \.self) { t in
                            Button {
                                viewModel.selectFilter(t)
                            } label: {
                                HStack {
                                    Text(t.displayName)
                                    Spacer()
                                    if viewModel.filterGameTypes.contains(t) {
                                        Image(systemName: "checkmark").foregroundColor(theme.scheme.primary)
                                    }
                                }
                            }
                        }
                    }
                }
                .navigationTitle("Filter")
                .toolbar {
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Done") { showFilters = false }
                    }
                }
            }
        }
    }
}

private extension HistoryViewModel {
    var databaseRef: AppDatabase { database }
}

public struct SavedGameDetailView: View {
    @ObservedObject var viewModel: SavedGameViewModel
    @EnvironmentObject var settingsVM: SettingsViewModel
    @Environment(\.appTheme) private var theme

    public init(viewModel: SavedGameViewModel) {
        self.viewModel = viewModel
    }

    public var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                if let saved = viewModel.savedGame, let board = viewModel.boardEntity {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Difficulty: \(board.difficulty.displayName)")
                        Text("Type: \(board.type.displayName)")
                        Text("Time: \(saved.timer.formattedDurationString())")
                        Text("Progress \(viewModel.gameProgressPercentage)%")
                            .accessibilityIdentifier("saved_game_progress")
                        Text(saved.status.message)
                            .font(.headline)
                            .foregroundColor(saved.status == .won ? theme.scheme.primary : theme.scheme.onSurface)
                    }
                    .font(.subheadline)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(14)
                    .background(theme.scheme.surfaceVariant)
                    .clipShape(RoundedRectangle(cornerRadius: 16))

                    SudokuBoardView(
                        board: viewModel.parsedCurrentBoard,
                        gameType: board.type,
                        notes: viewModel.notes,
                        cages: viewModel.killerCages,
                        settings: GameSettings(),
                        theme: theme,
                        locked: true
                    )

                    if !saved.status.isFinished {
                        NavigationLink {
                            GameView(viewModel: GameViewModel(
                                gameUid: board.uid,
                                database: viewModel.databaseRef,
                                settingsStore: settingsVM.settingsStore
                            ))
                        } label: {
                            Text("Continue")
                                .font(.headline)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 14)
                                .background(theme.scheme.primary)
                                .foregroundColor(theme.scheme.onPrimary)
                                .clipShape(RoundedRectangle(cornerRadius: 14))
                        }
                    }
                }
            }
            .padding(16)
        }
        .background(theme.scheme.background.ignoresSafeArea())
        .navigationTitle("Game #\(viewModel.boardUid)")
    }
}

private extension SavedGameViewModel {
    var databaseRef: AppDatabase { database }
}
