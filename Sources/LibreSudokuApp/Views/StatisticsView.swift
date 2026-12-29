// SPDX-License-Identifier: GPL-3.0-only
import SwiftUI
import LibreSudokuCore

public struct StatisticsView: View {
    @ObservedObject var viewModel: StatisticsViewModel
    @EnvironmentObject var settingsVM: SettingsViewModel
    @Environment(\.appTheme) private var theme
    @State private var recordToDelete: Record?

    public init(viewModel: StatisticsViewModel) {
        self.viewModel = viewModel
    }

    public var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    // Overall Statistics card
                    VStack(alignment: .leading, spacing: 12) {
                        Text("Statistics")
                            .font(.headline)
                            .foregroundColor(theme.scheme.primary)
                        LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 10) {
                            statCard("Games started", "\(viewModel.statistics.started)", id: "stat_started")
                            statCard("Games completed", "\(viewModel.statistics.finished)", id: "stat_finished")
                            statCard("Games won", "\(viewModel.statistics.won)", id: "stat_won")
                            statCard(
                                "Win rate",
                                viewModel.statistics.winRate.map { "\($0)%" } ?? "--",
                                id: "stat_win_rate"
                            )
                        }
                    }
                    .padding(14)
                    .background(theme.scheme.surfaceVariant)
                    .clipShape(RoundedRectangle(cornerRadius: 18))

                    // Win streak card
                    if viewModel.streakTipCard {
                        VStack(alignment: .leading, spacing: 10) {
                            HStack {
                                Text("Win streak")
                                    .font(.headline)
                                    .foregroundColor(theme.scheme.primary)
                                Spacer()
                                Button {
                                    viewModel.setStreakTipCard(false)
                                } label: {
                                    Image(systemName: "xmark.circle")
                                        .foregroundColor(theme.scheme.onSurfaceVariant)
                                }
                                .accessibilityIdentifier("dismiss_streak_tip")
                            }
                            HStack(spacing: 10) {
                                statCard("Current streak", "\(viewModel.statistics.streak.current)", id: "stat_streak_current")
                                statCard("Best streak", "\(viewModel.statistics.streak.best)", id: "stat_streak_best")
                            }
                            Text("Your win streak will be reset if you lose (reach the mistakes limit), give up, or start a new game without finishing the previous one. Be careful!")
                                .font(.caption)
                                .foregroundColor(theme.scheme.onSurfaceVariant)
                        }
                        .padding(14)
                        .background(theme.scheme.surfaceVariant)
                        .clipShape(RoundedRectangle(cornerRadius: 18))
                    }

                    // Leaderboard / Records card
                    VStack(alignment: .leading, spacing: 12) {
                        HStack {
                            Text("Records")
                                .font(.headline)
                                .foregroundColor(theme.scheme.primary)
                            Spacer()
                            if viewModel.recordTipCard {
                                Button {
                                    viewModel.setRecordTipCard(false)
                                } label: {
                                    Image(systemName: "xmark.circle")
                                        .foregroundColor(theme.scheme.onSurfaceVariant)
                                }
                            }
                        }

                        // Filters: Difficulty & Type
                        HStack(spacing: 8) {
                            Menu {
                                Button("All") { viewModel.setDifficulty(.unspecified) }
                                ForEach(GameDifficulty.gameChoices, id: \.self) { d in
                                    Button(d.displayName) { viewModel.setDifficulty(d) }
                                }
                            } label: {
                                HStack(spacing: 4) {
                                    Text(viewModel.leaderboard.difficulty?.displayName ?? "All")
                                        .font(.caption.weight(.semibold))
                                    Image(systemName: "chevron.down").font(.caption2)
                                }
                                .padding(.horizontal, 10).padding(.vertical, 6)
                                .background(theme.scheme.surface)
                                .clipShape(Capsule())
                            }
                            .accessibilityIdentifier("records_difficulty_filter")

                            Menu {
                                Button("All") { viewModel.setType(.unspecified) }
                                ForEach(GameType.homeChoices, id: \.self) { t in
                                    Button(t.displayName) { viewModel.setType(t) }
                                }
                            } label: {
                                HStack(spacing: 4) {
                                    Text(viewModel.leaderboard.type?.displayName ?? "All")
                                        .font(.caption.weight(.semibold))
                                    Image(systemName: "chevron.down").font(.caption2)
                                }
                                .padding(.horizontal, 10).padding(.vertical, 6)
                                .background(theme.scheme.surface)
                                .clipShape(Capsule())
                            }
                            .accessibilityIdentifier("records_type_filter")

                            Spacer()
                        }

                        if let times = viewModel.leaderboard.times {
                            HStack(spacing: 10) {
                                statCard("Best time", times.best.formattedDurationString(), id: "records_best_time")
                                statCard("Average time", times.average.formattedDurationString(), id: "records_avg_time")
                            }
                        }

                        if !viewModel.leaderboard.records.isEmpty {
                            // Native Canvas bar chart of record solve times
                            let maxTime = max(1, viewModel.leaderboard.records.map(\.time).max() ?? 1)
                            HStack(alignment: .bottom, spacing: 10) {
                                ForEach(Array(viewModel.leaderboard.records.enumerated()), id: \.element.id) { idx, rec in
                                    VStack(spacing: 4) {
                                        Text(rec.time.formattedDurationString())
                                            .font(.system(size: 9, weight: .medium, design: .monospaced))
                                            .foregroundColor(theme.scheme.onSurfaceVariant)
                                        RoundedRectangle(cornerRadius: 5)
                                            .fill(theme.scheme.primary.opacity(0.85))
                                            .frame(height: max(12, CGFloat(Double(rec.time) / Double(maxTime)) * 64.0))
                                        Text("#\(idx + 1)")
                                            .font(.caption2.weight(.semibold))
                                            .foregroundColor(theme.scheme.primary)
                                    }
                                    .frame(maxWidth: .infinity)
                                }
                            }
                            .padding(.vertical, 8)
                            .padding(.horizontal, 10)
                            .background(theme.scheme.surface)
                            .clipShape(RoundedRectangle(cornerRadius: 12))
                        }

                        if viewModel.leaderboard.records.isEmpty {
                            Text("You have no records yet")
                                .font(.subheadline)
                                .foregroundColor(theme.scheme.onSurfaceVariant)
                                .frame(maxWidth: .infinity, alignment: .center)
                                .padding(.vertical, 12)
                        } else {
                            VStack(spacing: 6) {
                                ForEach(Array(viewModel.leaderboard.records.enumerated()), id: \.element.id) { index, record in
                                    HStack {
                                        Text("#\(index + 1)")
                                            .font(.subheadline.weight(.bold))
                                            .foregroundColor(theme.scheme.primary)
                                            .frame(width: 28, alignment: .leading)
                                        VStack(alignment: .leading, spacing: 2) {
                                            Text("\(record.difficulty.displayName) \(record.type.displayName)")
                                                .font(.subheadline.weight(.medium))
                                                .foregroundColor(theme.scheme.onSurface)
                                            if let date = record.date {
                                                Text(settingsVM.settingsStore.formattedDate(date))
                                                    .font(.caption2)
                                                    .foregroundColor(theme.scheme.onSurfaceVariant)
                                            }
                                        }
                                        Spacer()
                                        Text(record.time.formattedDurationString())
                                            .font(.system(.subheadline, design: .monospaced).weight(.semibold))
                                            .foregroundColor(theme.scheme.onSurface)
                                    }
                                    .padding(10)
                                    .background(theme.scheme.surface)
                                    .clipShape(RoundedRectangle(cornerRadius: 12))
                                    .contextMenu {
                                        Button(role: .destructive) {
                                            recordToDelete = record
                                        } label: {
                                            Label("Delete", systemImage: "trash")
                                        }
                                    }
                                }
                            }
                        }
                    }
                    .padding(14)
                    .background(theme.scheme.surfaceVariant)
                    .clipShape(RoundedRectangle(cornerRadius: 18))
                }
                .padding(16)
            }
            .background(theme.scheme.background.ignoresSafeArea())
            .navigationTitle("Statistics")
            .onAppear { viewModel.refresh() }
            .alert(
                "Delete?",
                isPresented: Binding(
                    get: { recordToDelete != nil },
                    set: { if !$0 { recordToDelete = nil } }
                )
            ) {
                Button("Delete", role: .destructive) {
                    if let r = recordToDelete {
                        viewModel.deleteRecord(boardUid: r.boardUid)
                    }
                    recordToDelete = nil
                }
                Button("Cancel", role: .cancel) { recordToDelete = nil }
            } message: {
                Text("Remove record from the leaderboard and time statistics? The win will stay in your history. This cannot be undone.")
            }
        }
    }

    private func statCard(_ title: String, _ value: String, id: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.caption)
                .foregroundColor(theme.scheme.onSurfaceVariant)
            Text(value)
                .font(.title2.weight(.bold))
                .foregroundColor(theme.scheme.onSurface)
                .accessibilityIdentifier(id)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(10)
        .background(theme.scheme.surface)
        .clipShape(RoundedRectangle(cornerRadius: 12))
    }
}
