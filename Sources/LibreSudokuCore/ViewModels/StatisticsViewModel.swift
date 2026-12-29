// SPDX-License-Identifier: GPL-3.0-only
import Foundation
import Combine

public struct Leaderboard: Equatable, Sendable {
    public let difficulty: GameDifficulty?
    public let type: GameType?
    public let records: [Record]
    public let times: RecordTimes?

    public init(
        difficulty: GameDifficulty?,
        type: GameType?,
        records: [Record],
        times: RecordTimes?
    ) {
        self.difficulty = difficulty
        self.type = type
        self.records = records
        self.times = times
    }
}

@MainActor
public final class StatisticsViewModel: ObservableObject {
    public static let recordLimit = 5

    private let database: AppDatabase
    private let settingsStore: SettingsStore
    private let tipCardsStore: TipCardsStore

    @Published public private(set) var statistics: GameStatistics = GameStatistics(
        started: 0, finished: 0, won: 0, streak: WinStreak(current: 0, best: 0, hasActiveGame: false)
    )
    @Published public private(set) var leaderboard: Leaderboard = Leaderboard(
        difficulty: nil, type: nil, records: [], times: nil
    )
    @Published public var recordTipCard: Bool
    @Published public var streakTipCard: Bool

    public var dateFormat: String { settingsStore.dateFormat }

    public init(database: AppDatabase, settingsStore: SettingsStore, tipCardsStore: TipCardsStore) {
        self.database = database
        self.settingsStore = settingsStore
        self.tipCardsStore = tipCardsStore
        self.recordTipCard = tipCardsStore.recordCard
        self.streakTipCard = tipCardsStore.streakCard
        refresh()
    }

    public func refresh() {
        let results = (try? database.getGameResults()) ?? []
        statistics = gameStatistics(results)
        let diff = leaderboard.difficulty
        let type = leaderboard.type
        let records = (try? database.getRecords(difficulty: diff, type: type, limit: StatisticsViewModel.recordLimit)) ?? []
        let times = try? database.getRecordTimes(difficulty: diff, type: type)
        leaderboard = Leaderboard(difficulty: diff, type: type, records: records, times: times)
    }

    public func deleteRecord(boardUid: Int64) {
        try? database.hideRecord(uid: boardUid)
        refresh()
    }

    public func setDifficulty(_ difficulty: GameDifficulty) {
        if difficulty == .unspecified {
            leaderboard = Leaderboard(difficulty: nil, type: nil, records: [], times: nil)
        } else {
            let t = leaderboard.type ?? .default9x9
            leaderboard = Leaderboard(difficulty: difficulty, type: t, records: leaderboard.records, times: leaderboard.times)
        }
        refresh()
    }

    public func setType(_ type: GameType) {
        if type == .unspecified {
            leaderboard = Leaderboard(difficulty: nil, type: nil, records: [], times: nil)
        } else {
            let d = leaderboard.difficulty ?? .easy
            leaderboard = Leaderboard(difficulty: d, type: type, records: leaderboard.records, times: leaderboard.times)
        }
        refresh()
    }

    public func setRecordTipCard(_ enabled: Bool) {
        recordTipCard = enabled
        tipCardsStore.recordCard = enabled
    }

    public func setStreakTipCard(_ enabled: Bool) {
        streakTipCard = enabled
        tipCardsStore.streakCard = enabled
    }
}
