// SPDX-License-Identifier: GPL-3.0-only
import SwiftUI
import UniformTypeIdentifiers
import LibreSudokuCore

public struct BackupView: View {
    @ObservedObject var viewModel: BackupScreenViewModel
    @EnvironmentObject var settingsVM: SettingsViewModel
    @Environment(\.appTheme) private var theme

    @State private var showSavePicker = false
    @State private var showOpenPicker = false
    @State private var showErrorAlert = false
    @State private var snackbarText: String?

    public init(viewModel: BackupScreenViewModel) {
        self.viewModel = viewModel
    }

    public var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                // Manual Backup & Restore
                VStack(spacing: 10) {
                    Button {
                        viewModel.sendEvent(.showCreateDialog)
                    } label: {
                        HStack {
                            Image(systemName: "square.and.arrow.up")
                            VStack(alignment: .leading) {
                                Text("Backup").font(.headline)
                                Text("Create backup file").font(.caption).opacity(0.85)
                            }
                            Spacer()
                        }
                        .padding(14)
                        .frame(maxWidth: .infinity)
                        .background(theme.scheme.primaryContainer)
                        .foregroundColor(theme.scheme.onPrimaryContainer)
                        .clipShape(RoundedRectangle(cornerRadius: 14))
                    }
                    .accessibilityIdentifier("backup_create_button")

                    Button {
                        viewModel.sendEvent(.selectBackup)
                    } label: {
                        HStack {
                            Image(systemName: "square.and.arrow.down")
                            VStack(alignment: .leading) {
                                Text("Restore").font(.headline)
                                Text("Restore your backup from file").font(.caption).opacity(0.85)
                            }
                            Spacer()
                        }
                        .padding(14)
                        .frame(maxWidth: .infinity)
                        .background(theme.scheme.surfaceVariant)
                        .foregroundColor(theme.scheme.onSurface)
                        .clipShape(RoundedRectangle(cornerRadius: 14))
                    }
                    .accessibilityIdentifier("backup_restore_button")
                }

                // Automatic backups section
                VStack(alignment: .leading, spacing: 10) {
                    Text("Automatic backups")
                        .font(.headline)
                        .foregroundColor(theme.scheme.primary)

                    Button {
                        viewModel.sendEvent(.showAutoBackupInterval)
                    } label: {
                        HStack {
                            Text("Backup frequency")
                            Spacer()
                            Text(intervalLabel(viewModel.uiState.autoBackupInterval))
                                .foregroundColor(theme.scheme.primary)
                        }
                        .padding(12)
                        .background(theme.scheme.surface)
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                    }
                    .foregroundColor(theme.scheme.onSurface)

                    Button {
                        viewModel.sendEvent(.showAutoBackupsNumber)
                    } label: {
                        HStack {
                            Text("Max automatic backups")
                            Spacer()
                            Text("\(viewModel.uiState.autoBackupsNumber)")
                                .foregroundColor(theme.scheme.primary)
                        }
                        .padding(12)
                        .background(theme.scheme.surface)
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                    }
                    .foregroundColor(theme.scheme.onSurface)

                    if let last = viewModel.uiState.lastBackupDate {
                        Text("Most recent backup: \(settingsVM.settingsStore.formattedDate(last))")
                            .font(.caption)
                            .foregroundColor(theme.scheme.onSurfaceVariant)
                    }
                }
                .padding(14)
                .background(theme.scheme.surfaceVariant)
                .clipShape(RoundedRectangle(cornerRadius: 16))
            }
            .padding(16)
        }
        .background(theme.scheme.background.ignoresSafeArea())
        .navigationTitle("Backup & restore")
        .onAppear { viewModel.sendEvent(.screenResumed) }
        .fileExporter(
            isPresented: $showSavePicker,
            document: BackupTextDocument(text: ""),
            contentType: .json,
            defaultFilename: BackupData.nameManual
        ) { result in
            if case .success(let url) = result {
                viewModel.sendEvent(.saveDestinationSelected(fileURL: url))
                handleEffects()
            } else {
                viewModel.sendEvent(.saveDestinationSelected(fileURL: nil))
            }
        }
        .fileImporter(
            isPresented: $showOpenPicker,
            allowedContentTypes: [.json],
            allowsMultipleSelection: false
        ) { result in
            if case .success(let urls) = result, let url = urls.first {
                let _ = url.startAccessingSecurityScopedResource()
                defer { url.stopAccessingSecurityScopedResource() }
                viewModel.sendEvent(.backupSelected(fileURL: url))
            }
        }
        .sheet(isPresented: Binding(
            get: { viewModel.uiState.dialog != nil },
            set: { if !$0 { viewModel.sendEvent(.dismissDialog) } }
        )) {
            backupDialogView
        }
    }

    private func intervalLabel(_ hours: Int64) -> String {
        switch hours {
        case 0: return "Never"
        case 24: return "Daily"
        case 48: return "Every 2 days"
        case 120: return "Every 5 days"
        case 168: return "Weekly"
        default: return "Every \(hours) hours"
        }
    }

    @ViewBuilder
    private var backupDialogView: some View {
        if let dialog = viewModel.uiState.dialog {
            VStack(spacing: 16) {
                switch dialog {
                case .create(let includeSettings):
                    Text("Backup").font(.title3.weight(.bold))
                    Toggle("Settings", isOn: Binding(
                        get: { includeSettings },
                        set: { viewModel.sendEvent(.setIncludeSettings($0)) }
                    ))
                    HStack {
                        Button("Cancel") { viewModel.sendEvent(.dismissDialog) }
                            .buttonStyle(.bordered)
                        Button("Create") {
                            viewModel.sendEvent(.createBackup)
                            handleEffects()
                        }
                        .buttonStyle(.borderedProminent)
                        .accessibilityIdentifier("backup_confirm_create")
                    }
                case .restore(let restoreSettings):
                    Text("Restore").font(.title3.weight(.bold))
                    Text("Existing data will be deleted!")
                        .foregroundColor(.red)
                        .font(.subheadline.weight(.semibold))
                    if let restoreSettings = restoreSettings {
                        Toggle("Restore settings", isOn: Binding(
                            get: { restoreSettings },
                            set: { viewModel.sendEvent(.setRestoreSettings($0)) }
                        ))
                    }
                    HStack {
                        Button("Cancel") { viewModel.sendEvent(.dismissDialog) }
                            .buttonStyle(.bordered)
                        Button("Restore", role: .destructive) {
                            viewModel.sendEvent(.restoreBackup)
                            handleEffects()
                        }
                        .buttonStyle(.borderedProminent)
                        .accessibilityIdentifier("backup_confirm_restore")
                    }
                case .restoreError(let message):
                    Text("Restoring failed").font(.title3.weight(.bold))
                    ScrollView { Text(message).font(.caption).multilineTextAlignment(.center) }
                        .frame(maxHeight: 120)
                    HStack {
                        Button("Copy") { viewModel.sendEvent(.copyRestoreError) }
                            .buttonStyle(.bordered)
                        Button("OK") { viewModel.sendEvent(.dismissDialog) }
                            .buttonStyle(.borderedProminent)
                    }
                case .autoBackupInterval:
                    Text("Backup frequency").font(.title3.weight(.bold))
                    ForEach([Int64(0), 24, 48, 120, 168], id: \.self) { hours in
                        Button(intervalLabel(hours)) {
                            viewModel.sendEvent(.setAutoBackupInterval(hours))
                            handleEffects()
                        }
                    }
                    Button("Cancel") { viewModel.sendEvent(.dismissDialog) }
                case .autoBackupsNumber:
                    Text("Max automatic backups").font(.title3.weight(.bold))
                    ForEach([1, 2, 3, 5, 10], id: \.self) { num in
                        Button("\(num)") {
                            viewModel.sendEvent(.setAutoBackupsNumber(num))
                        }
                    }
                    Button("Cancel") { viewModel.sendEvent(.dismissDialog) }
                }
            }
            .padding(24)
            .presentationDetents([.medium])
        }
    }

    private func handleEffects() {
        for effect in viewModel.drainEffects() {
            switch effect {
            case .selectSaveDestination:
                showSavePicker = true
            case .selectBackup:
                showOpenPicker = true
            case .showSnackbar(let msg):
                snackbarText = msg
            default:
                break
            }
        }
    }
}

public struct BackupTextDocument: FileDocument {
    public static var readableContentTypes: [UTType] { [.json] }
    public var text: String

    public init(text: String) {
        self.text = text
    }

    public init(configuration: ReadConfiguration) throws {
        if let data = configuration.file.regularFileContents,
           let str = String(data: data, encoding: .utf8) {
            text = str
        } else {
            text = ""
        }
    }

    public func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: Data(text.utf8))
    }
}
