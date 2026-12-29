// SPDX-License-Identifier: GPL-3.0-only
import Foundation

public struct DifficultyStatisticsBreakdown: Equatable, Sendable {
    public let difficulty: GameDifficulty
    public let started: Int
    public let finished: Int
    public let won: Int
    public let winRatePercent: Int?
    public let bestTimeSeconds: Int64?
    public let averageTimeSeconds: Int64?
    public let totalTimeSeconds: Int64

    public init(
        difficulty: GameDifficulty,
        started: Int,
        finished: Int,
        won: Int,
        bestTimeSeconds: Int64?,
        averageTimeSeconds: Int64?,
        totalTimeSeconds: Int64
    ) {
        self.difficulty = difficulty
        self.started = started
        self.finished = finished
        self.won = won
        self.winRatePercent = finished > 0 ? Int((Double(won) * 100.0 / Double(finished)).rounded()) : nil
        self.bestTimeSeconds = bestTimeSeconds
        self.averageTimeSeconds = averageTimeSeconds
        self.totalTimeSeconds = totalTimeSeconds
    }
}

public struct VariantStatisticsBreakdown: Equatable, Sendable {
    public let type: GameType
    public let started: Int
    public let won: Int
    public let winRatePercent: Int?
    public let bestTimeSeconds: Int64?
    public let averageTimeSeconds: Int64?

    public init(
        type: GameType,
        started: Int,
        won: Int,
        bestTimeSeconds: Int64?,
        averageTimeSeconds: Int64?
    ) {
        self.type = type
        self.started = started
        self.won = won
        self.winRatePercent = started > 0 ? Int((Double(won) * 100.0 / Double(started)).rounded()) : nil
        self.bestTimeSeconds = bestTimeSeconds
        self.averageTimeSeconds = averageTimeSeconds
    }
}

public struct DetailedStatisticsReport: Equatable, Sendable {
    public let overall: GameStatistics
    public let byDifficulty: [DifficultyStatisticsBreakdown]
    public let byType: [VariantStatisticsBreakdown]
    public let totalPlayTimeSeconds: Int64
    public let visibleWinsCount: Int
    public let hiddenWinsCount: Int

    public init(
        overall: GameStatistics,
        byDifficulty: [DifficultyStatisticsBreakdown],
        byType: [VariantStatisticsBreakdown],
        totalPlayTimeSeconds: Int64,
        visibleWinsCount: Int,
        hiddenWinsCount: Int
    ) {
        self.overall = overall
        self.byDifficulty = byDifficulty
        self.byType = byType
        self.totalPlayTimeSeconds = totalPlayTimeSeconds
        self.visibleWinsCount = visibleWinsCount
        self.hiddenWinsCount = hiddenWinsCount
    }

    public func exportCSV() -> String {
        var lines = ["section,key,started,finished,won,win_rate,best_seconds,avg_seconds,total_seconds"]
        lines.append(
            "overall,all,\(overall.started),\(overall.finished),\(overall.won),\(overall.winRate.map(String.init) ?? ""),,\(totalPlayTimeSeconds)"
        )
        for row in byDifficulty {
            lines.append(
                "difficulty,\(row.difficulty.rawValue),\(row.started),\(row.finished),\(row.won),\(row.winRatePercent.map(String.init) ?? ""),\(row.bestTimeSeconds.map(String.init) ?? ""),\(row.averageTimeSeconds.map(String.init) ?? ""),\(row.totalTimeSeconds)"
            )
        }
        for row in byType {
            lines.append(
                "type,\(row.type.rawValue),\(row.started),\(row.won),\(row.won),\(row.winRatePercent.map(String.init) ?? ""),\(row.bestTimeSeconds.map(String.init) ?? ""),\(row.averageTimeSeconds.map(String.init) ?? ""),"
            )
        }
        return lines.joined(separator: "\n")
    }
}

public final class StatisticsReportBuilder {
    private let database: AppDatabase

    public init(database: AppDatabase) {
        self.database = database
    }

    public func buildDetailedReport() throws -> DetailedStatisticsReport {
        let games = try database.getSavedWithBoards()
        let results = try database.getGameResults()
        let overall = gameStatistics(results)

        var totalPlayTime: Int64 = 0
        var visibleWins = 0
        var hiddenWins = 0

        struct Accumulator {
            var started = 0
            var finished = 0
            var won = 0
            var totalTime: Int64 = 0
            var best: Int64?
            var winTimeSum: Int64 = 0
        }

        var diffMap: [GameDifficulty: Accumulator] = [:]
        var typeMap: [GameType: Accumulator] = [:]

        for (saved, board) in games {
            totalPlayTime += max(0, saved.timer)
            if saved.status == .won {
                if saved.recordHidden {
                    hiddenWins += 1
                } else {
                    visibleWins += 1
                }
            }

            var dAcc = diffMap[board.difficulty] ?? Accumulator()
            dAcc.started += 1
            dAcc.totalTime += max(0, saved.timer)
            if saved.status.isFinished { dAcc.finished += 1 }
            if saved.status == .won {
                dAcc.won += 1
                dAcc.winTimeSum += max(0, saved.timer)
                dAcc.best = min(dAcc.best ?? .max, max(0, saved.timer))
            }
            diffMap[board.difficulty] = dAcc

            var tAcc = typeMap[board.type] ?? Accumulator()
            tAcc.started += 1
            tAcc.totalTime += max(0, saved.timer)
            if saved.status.isFinished { tAcc.finished += 1 }
            if saved.status == .won {
                tAcc.won += 1
                tAcc.winTimeSum += max(0, saved.timer)
                tAcc.best = min(tAcc.best ?? .max, max(0, saved.timer))
            }
            typeMap[board.type] = tAcc
        }

        let byDiff = diffMap.keys.sorted { $0.databaseCode < $1.databaseCode }.map { diff in
            let acc = diffMap[diff]!
            let avg: Int64? = acc.won > 0 ? acc.winTimeSum / Int64(acc.won) : nil
            return DifficultyStatisticsBreakdown(
                difficulty: diff,
                started: acc.started,
                finished: acc.finished,
                won: acc.won,
                bestTimeSeconds: acc.best,
                averageTimeSeconds: avg,
                totalTimeSeconds: acc.totalTime
            )
        }
        let byType = typeMap.keys.sorted { $0.databaseCode < $1.databaseCode }.map { type in
            let acc = typeMap[type]!
            let avg: Int64? = acc.started > 0 ? acc.totalTime / Int64(acc.started) : nil
            return VariantStatisticsBreakdown(
                type: type,
                started: acc.started,
                won: acc.won,
                bestTimeSeconds: acc.best,
                averageTimeSeconds: avg
            )
        }
        return DetailedStatisticsReport(
            overall: overall,
            byDifficulty: byDiff,
            byType: byType,
            totalPlayTimeSeconds: totalPlayTime,
            visibleWinsCount: visibleWins,
            hiddenWinsCount: hiddenWins
        )
    }
}
