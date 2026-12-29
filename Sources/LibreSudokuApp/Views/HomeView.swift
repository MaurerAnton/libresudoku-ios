// SPDX-License-Identifier: GPL-3.0-only
import SwiftUI
import LibreSudokuCore

public struct HomeView: View {
    @ObservedObject var viewModel: HomeViewModel
    @Environment(\.appTheme) private var theme
    @State private var activeGameUid: Int64?
    @State private var showNewGameConfirm = false

    public init(viewModel: HomeViewModel) {
        self.viewModel = viewModel
    }

    public var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    // Win streak card
                    HStack(spacing: 12) {
                        Image(systemName: "flame.fill")
                            .font(.title2)
                            .foregroundColor(.orange)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Win streak")
                                .font(.caption)
                                .foregroundColor(theme.scheme.onSurfaceVariant)
                            Text("Current \(viewModel.winStreak.current) · Best \(viewModel.winStreak.best)")
                                .font(.headline)
                                .foregroundColor(theme.scheme.onSurface)
                        }
                        Spacer()
                    }
                    .padding(14)
                    .background(theme.scheme.surfaceVariant)
                    .clipShape(RoundedRectangle(cornerRadius: 16))

                    // Variant & Difficulty selectors
                    VStack(spacing: 14) {
                        // Difficulty
                        HStack {
                            Button {
                                viewModel.changeDifficulty(step: -1)
                            } label: {
                                Image(systemName: "chevron.left")
                                    .font(.title2.weight(.semibold))
                                    .frame(width: 44, height: 44)
                            }
                            .accessibilityIdentifier("home_difficulty_prev")

                            Spacer()
                            VStack(spacing: 2) {
                                Text("Difficulty")
                                    .font(.caption)
                                    .foregroundColor(theme.scheme.onSurfaceVariant)
                                Text(viewModel.selectedDifficulty.displayName)
                                    .font(.title3.weight(.bold))
                                    .foregroundColor(theme.scheme.primary)
                                    .accessibilityIdentifier("home_selected_difficulty")
                            }
                            Spacer()

                            Button {
                                viewModel.changeDifficulty(step: 1)
                            } label: {
                                Image(systemName: "chevron.right")
                                    .font(.title2.weight(.semibold))
                                    .frame(width: 44, height: 44)
                            }
                            .accessibilityIdentifier("home_difficulty_next")
                        }

                        Divider()

                        // Type
                        HStack {
                            Button {
                                viewModel.changeType(step: -1)
                            } label: {
                                Image(systemName: "chevron.left")
                                    .font(.title2.weight(.semibold))
                                    .frame(width: 44, height: 44)
                            }
                            .accessibilityIdentifier("home_type_prev")

                            Spacer()
                            VStack(spacing: 2) {
                                Text("Board variant")
                                    .font(.caption)
                                    .foregroundColor(theme.scheme.onSurfaceVariant)
                                Text(viewModel.selectedType.displayName)
                                    .font(.title3.weight(.bold))
                                    .foregroundColor(theme.scheme.primary)
                                    .accessibilityIdentifier("home_selected_type")
                            }
                            Spacer()

                            Button {
                                viewModel.changeType(step: 1)
                            } label: {
                                Image(systemName: "chevron.right")
                                    .font(.title2.weight(.semibold))
                                    .frame(width: 44, height: 44)
                            }
                            .accessibilityIdentifier("home_type_next")
                        }
                    }
                    .padding(16)
                    .background(theme.scheme.surfaceVariant)
                    .clipShape(RoundedRectangle(cornerRadius: 20))

                    // New Game button
                    Button {
                        let state = viewModel.generation.state
                        if case .running = state { return }
                        if viewModel.winStreak.hasActiveGame || viewModel.winStreak.current > 0 {
                            showNewGameConfirm = true
                        } else {
                            startNewGame()
                        }
                    } label: {
                        HStack(spacing: 8) {
                            if case .running = viewModel.generation.state {
                                ProgressView()
                                    .tint(theme.scheme.onPrimary)
                            } else {
                                Image(systemName: "play.fill")
                            }
                            Text("New game")
                                .font(.headline)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 16)
                        .background(theme.scheme.primary)
                        .foregroundColor(theme.scheme.onPrimary)
                        .clipShape(RoundedRectangle(cornerRadius: 16))
                    }
                    .accessibilityIdentifier("home_new_game_button")

                    // Recently played games
                    if !viewModel.lastGames.isEmpty {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("Recently played games")
                                .font(.subheadline.weight(.semibold))
                                .foregroundColor(theme.scheme.onSurfaceVariant)
                            ForEach(viewModel.lastGames) { recent in
                                Button {
                                    activeGameUid = recent.uid
                                } label: {
                                    HStack {
                                        VStack(alignment: .leading, spacing: 3) {
                                            Text("\(recent.difficulty.displayName) \(recent.type.displayName)")
                                                .font(.subheadline.weight(.semibold))
                                                .foregroundColor(theme.scheme.onSurface)
                                            Text("Time: \(recent.timer.formattedDurationString())")
                                                .font(.caption)
                                                .foregroundColor(theme.scheme.onSurfaceVariant)
                                        }
                                        Spacer()
                                        Text("Continue")
                                            .font(.caption.weight(.semibold))
                                            .foregroundColor(theme.scheme.primary)
                                    }
                                    .padding(12)
                                    .background(theme.scheme.surfaceVariant)
                                    .clipShape(RoundedRectangle(cornerRadius: 14))
                                }
                                .accessibilityIdentifier("recent_game_\(recent.uid)")
                            }
                        }
                    }

                    // Generation state dialog
                    generationOverlay
                }
                .padding(16)
            }
            .background(theme.scheme.background.ignoresSafeArea())
            .navigationTitle("LibreSudoku")
            .onAppear {
                viewModel.refresh()
            }
            .alert("Game in progress", isPresented: $showNewGameConfirm) {
                Button("Start new", role: .destructive) {
                    startNewGame()
                }
                Button("Cancel", role: .cancel) {}
            } message: {
                if viewModel.winStreak.current > 0 {
                    Text("Starting a new game will end your streak of \(viewModel.winStreak.current) wins. You can resume this game later.")
                } else {
                    Text("You have an unfinished game. Are you sure you want to start a new one?")
                }
            }
            .background(
                NavigationLink(
                    isActive: Binding(
                        get: { activeGameUid != nil },
                        set: { if !$0 { activeGameUid = nil } }
                    ),
                    destination: {
                        if let uid = activeGameUid {
                            GameView(viewModel: GameViewModel(
                                gameUid: uid,
                                database: viewModel.database,
                                settingsStore: viewModel.settingsStore
                            ))
                        }
                    },
                    label: { EmptyView() }
                )
                .hidden()
            )
        }
    }

    private func startNewGame() {
        viewModel.startGame { uid in
            activeGameUid = uid
        }
    }

    @ViewBuilder
    private var generationOverlay: some View {
        switch viewModel.generation.state {
        case .running(let progress):
            VStack(spacing: 10) {
                HStack {
                    ProgressView()
                    Text(progress.total > 1 ? "Generating \(progress.completed)/\(progress.total)" : "Generating…")
                        .font(.subheadline.weight(.semibold))
                    Spacer()
                    Button("Cancel") {
                        viewModel.generation.cancel()
                    }
                    .font(.caption.weight(.semibold))
                }
            }
            .padding(14)
            .background(theme.scheme.surfaceVariant)
            .clipShape(RoundedRectangle(cornerRadius: 14))
        case .saveFailed(let progress):
            VStack(spacing: 8) {
                Text("Couldn’t save the puzzle")
                    .font(.subheadline.weight(.bold))
                Text("Puzzles already added to the folder will be kept")
                    .font(.caption)
                HStack {
                    Button("Try again") {
                        viewModel.generation.retry()
                    }
                    .buttonStyle(.borderedProminent)
                    Button("Cancel") {
                        viewModel.generation.cancel()
                    }
                    .buttonStyle(.bordered)
                }
            }
            .padding(14)
            .background(theme.scheme.surfaceVariant)
            .clipShape(RoundedRectangle(cornerRadius: 14))
        default:
            EmptyView()
        }
    }
}
