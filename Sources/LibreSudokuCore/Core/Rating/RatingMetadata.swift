// SPDX-License-Identifier: GPL-3.0-only
import Foundation

public struct RatingMetadata: Codable, Equatable, Hashable, Sendable {
    public let version: String
    public let tier: LogicTier
    public let techniqueCounts: [Technique: Int]
    public let logicallySolved: Bool
    public let effortScore: Int?
    public let scorePolicy: String?

    public init(
        version: String,
        tier: LogicTier,
        techniqueCounts: [Technique: Int],
        logicallySolved: Bool = true,
        effortScore: Int? = nil,
        scorePolicy: String? = nil
    ) {
        precondition(effortScore == nil || effortScore! >= 0, "Effort score must be nonnegative")
        self.version = version
        self.tier = tier
        self.techniqueCounts = techniqueCounts
        self.logicallySolved = logicallySolved
        self.effortScore = effortScore
        self.scorePolicy = scorePolicy
    }

    private struct StoredMetadata: Codable {
        let version: String
        let tier: String
        let techniqueCounts: [String: Int]
        let logicallySolved: Bool
        let effortScore: Int?
        let scorePolicy: String?
    }

    public init(from decoder: Decoder) throws {
        let stored = try decoder.singleValueContainer().decode(StoredMetadata.self)
        guard let parsedTier = LogicTier(rawValue: stored.tier) else {
            throw DecodingError.dataCorrupted(
                DecodingError.Context(codingPath: decoder.codingPath, debugDescription: "Invalid rating metadata tier")
            )
        }
        var counts = [Technique: Int]()
        for (key, value) in stored.techniqueCounts {
            guard let tech = Technique(rawValue: key) else {
                throw DecodingError.dataCorrupted(
                    DecodingError.Context(codingPath: decoder.codingPath, debugDescription: "Invalid technique \(key)")
                )
            }
            counts[tech] = value
        }
        if let score = stored.effortScore, score < 0 {
            throw DecodingError.dataCorrupted(
                DecodingError.Context(codingPath: decoder.codingPath, debugDescription: "Negative effort score")
            )
        }
        self.version = stored.version
        self.tier = parsedTier
        self.techniqueCounts = counts
        self.logicallySolved = stored.logicallySolved
        self.effortScore = stored.effortScore
        self.scorePolicy = stored.scorePolicy
    }

    public func encode(to encoder: Encoder) throws {
        var mapped = [String: Int]()
        for (tech, count) in techniqueCounts {
            mapped[tech.rawValue] = count
        }
        let stored = StoredMetadata(
            version: version,
            tier: tier.rawValue,
            techniqueCounts: mapped,
            logicallySolved: logicallySolved,
            effortScore: effortScore,
            scorePolicy: scorePolicy
        )
        var container = encoder.singleValueContainer()
        try container.encode(stored)
    }

    public static func serialize(_ metadata: RatingMetadata) -> String? {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        guard let data = try? encoder.encode(metadata) else { return nil }
        return String(data: data, encoding: .utf8)
    }

    public static func deserialize(_ jsonString: String?) throws -> RatingMetadata? {
        guard let raw = jsonString, !raw.isEmpty else { return nil }
        guard let data = raw.data(using: .utf8) else {
            throw DecodingError.dataCorrupted(.init(codingPath: [], debugDescription: "Invalid UTF-8"))
        }
        return try JSONDecoder().decode(RatingMetadata.self, from: data)
    }
}

public struct ClassicAssessment: Equatable, Sendable {
    public let difficulty: GameDifficulty?
    public let rating: LogicalRating
    public let ratingVersion: String
    public let effortScore: Int?
    public let scorePolicy: String?

    public init(
        difficulty: GameDifficulty?,
        rating: LogicalRating,
        ratingVersion: String,
        effortScore: Int? = nil,
        scorePolicy: String? = nil
    ) {
        self.difficulty = difficulty
        self.rating = rating
        self.ratingVersion = ratingVersion
        self.effortScore = effortScore
        self.scorePolicy = scorePolicy
    }
}

public final class ClassicDifficultyAdapter {
    private let exposeSimple: Bool
    private let captureSteps: Bool
    private let limits: EvaluationLimits
    private let rater: LogicalRater
    public let ratingVersion: String

    public init(
        exposeSimple: Bool = false,
        captureSteps: Bool = false,
        limits: EvaluationLimits = EvaluationLimits()
    ) {
        self.exposeSimple = exposeSimple
        self.captureSteps = captureSteps
        self.limits = limits
        self.rater = LogicalRater(limits: limits)
        self.ratingVersion = rater.version + (exposeSimple ? ":five-labels" : ":four-labels")
    }

    public func ratingVersion(type: GameType) -> String {
        let geometry = (try? ClassicGameTypes.geometryOf(type)) ?? SudokuGeometry(size: 9, boxHeight: 3, boxWidth: 3)
        if let label = RatingPolicy.labelPolicyVersion(geometry) {
            return "\(ratingVersion):\(label)"
        }
        return ratingVersion
    }

    public func evaluateKnownUnique(
        type: GameType,
        puzzle: [Int],
        checkpoint: @escaping () -> Void = {}
    ) throws -> ClassicAssessment {
        let geometry = try ClassicGameTypes.geometryOf(type)
        let raw = try rater.rateThrowing(
            board: puzzle,
            geometry: geometry,
            distinguishNakedSingles: exposeSimple,
            captureSteps: captureSteps,
            checkpoint: checkpoint
        )
        return assess(type: type, geometry: geometry, raw: raw)
    }

    public func evaluateCandidate(
        type: GameType,
        puzzle: [Int],
        target: GameDifficulty,
        checkpoint: @escaping () -> Void
    ) throws -> ClassicAssessment? {
        let geometry = try ClassicGameTypes.geometryOf(type)
        let maxTier: LogicTier
        switch target {
        case .simple: maxTier = .nakedSingles
        case .easy: maxTier = .singles
        case .moderate: maxTier = .basic
        case .hard: maxTier = .advanced
        case .challenge, .unspecified: maxTier = .chains
        case .custom: preconditionFailure("Custom is not a generation target")
        }
        guard let raw = try rater.rateUpToThrowing(
            board: puzzle,
            geometry: geometry,
            distinguishNakedSingles: exposeSimple,
            maxTier: maxTier,
            checkpoint: checkpoint
        ) else {
            return nil
        }
        return assess(type: type, geometry: geometry, raw: raw)
    }

    private func assess(type: GameType, geometry: SudokuGeometry, raw: LogicalRating) -> ClassicAssessment {
        let difficulty: GameDifficulty?
        let effortScore: Int?
        let scorePolicy: String?
        switch raw {
        case .rated(let report, _):
            difficulty = RatingPolicy.difficulty(
                geometry: geometry,
                techniqueFloor: report.techniqueFloor ?? .singles,
                effortScore: report.effortScore,
                exposeSimple: exposeSimple
            )
            effortScore = report.effortScore
            scorePolicy = RatingPolicy.identifier(geometry)
        default:
            difficulty = nil
            effortScore = nil
            scorePolicy = nil
        }
        return ClassicAssessment(
            difficulty: difficulty,
            rating: raw,
            ratingVersion: ratingVersion(type: type),
            effortScore: effortScore,
            scorePolicy: scorePolicy
        )
    }
}
