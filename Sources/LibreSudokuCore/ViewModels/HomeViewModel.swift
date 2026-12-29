// SPDX-License-Identifier: GPL-3.0-only
import Foundation
import Combine

@MainActor
public final class HomeViewModel: ObservableObject {
    public let database: AppDatabase
    public let settingsStore: SettingsStore
    public let generation: GenerationSession

    @Published public var selectedDifficulty: GameDifficulty = .easy
    @Published public var selectedType: GameType = .default9x9
    @Published public var winStreak: WinStreak = WinStreak(current: 0, best: 0, hasActiveGame: false)
    @Published public var lastGames: [RecentGame] = []
    @Published public var insertedBoardUid: Int64 = -1

    private var selectionRestored = false

    public init(database: AppDatabase, settingsStore: SettingsStore) {
        self.database = database
        self.settingsStore = settingsStore
        self.generation = GenerationSession()
        restoreSelection()
        refresh()
    }

    public func restoreSelection() {
        guard !selectionRestored else { return }
        selectionRestored = true
        if settingsStore.saveSelectedGameDifficultyType {
            let saved = settingsStore.lastSelectedGameDifficultyType
            if GameDifficulty.gameChoices.contains(saved.difficulty) {
                selectedDifficulty = saved.difficulty
            }
            if GameType.homeChoices.contains(saved.type) {
                selectedType = saved.type
            }
        }
    }

    public func refresh() {
        if let results = try? database.getGameResults() {
            winStreak = LibreSudokuCore.winStreak(results)
        }
        lastGames = (try? database.getLastPlayable(limit: 5)) ?? []
    }

    public func changeDifficulty(step: Int) {
        selectedDifficulty = cycle(GameDifficulty.gameChoices, current: selectedDifficulty, step: step)
    }

    public func changeType(step: Int) {
        selectedType = cycle(GameType.homeChoices, current: selectedType, step: step)
    }

    public func cycle<T: Equatable>(_ list: [T], current: T, step: Int) -> T {
        guard !list.isEmpty else { return current }
        guard let idx = list.firstIndex(of: current) else {
            return step < 0 ? list.last! : list.first!
        }
        let next = ((idx + step) % list.count + list.count) % list.count
        return list[next]
    }

    public func startGame(onBoardInserted: @escaping (Int64) -> Void = { _ in }) {
        let type = selectedType
        let difficulty = selectedDifficulty
        generation.start(type: type, difficulty: difficulty, count: 1) { [weak self] result in
            guard let self = self else { return }
            precondition(result.solutionCount == 1, "Generated puzzle is not unique")
            let parser = SudokuParser()
            let board = SudokuBoard(
                uid: 0,
                initialBoard: parser.boardToString(board: result.puzzle),
                solvedBoard: parser.boardToString(board: result.solution),
                difficulty: result.difficulty,
                type: type,
                killerCages: result.killerCages.map { parser.killerSudokuCagesToString($0) },
                ratingMetadata: result.ratingMetadata
            )
            if self.settingsStore.saveSelectedGameDifficultyType {
                self.settingsStore.lastSelectedGameDifficultyType = (result.difficulty, type)
            }
            let uid = try self.database.insertBoard(board)
            self.insertedBoardUid = uid
            self.selectedDifficulty = result.difficulty
            self.refresh()
            onBoardInserted(uid)
        }
    }
}
