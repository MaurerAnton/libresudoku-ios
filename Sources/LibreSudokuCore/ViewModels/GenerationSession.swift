// SPDX-License-Identifier: GPL-3.0-only
import Foundation
import Combine

public struct GenerationProgress: Equatable, Sendable {
    public let type: GameType
    public let difficulty: GameDifficulty
    public let total: Int
    public let completed: Int

    public init(type: GameType, difficulty: GameDifficulty, total: Int, completed: Int = 0) {
        self.type = type
        self.difficulty = difficulty
        self.total = total
        self.completed = completed
    }
}

public enum GenerationState: Equatable, Sendable {
    case idle
    case running(GenerationProgress)
    case saveFailed(GenerationProgress)
    case completed
}

@MainActor
public final class GenerationSession: ObservableObject {
    @Published public private(set) var state: GenerationState = .idle

    private let generate: (GameType, GameDifficulty) async throws -> GeneratedPuzzle
    private let onError: (Error) -> Void
    private var task: Task<Void, Never>?
    private var runId = UUID()
    private var retryContinuation: CheckedContinuation<Void, Never>?

    public init(
        generate: @escaping (GameType, GameDifficulty) async throws -> GeneratedPuzzle = { type, diff in
            let gen = GamePuzzleGenerator()
            return try await gen.generate(type: type, targetDifficulty: diff)
        },
        onError: @escaping (Error) -> Void = { _ in }
    ) {
        self.generate = generate
        self.onError = onError
    }

    public func start(
        type: GameType,
        difficulty: GameDifficulty,
        count: Int = 1,
        save: @escaping (GeneratedPuzzle) async throws -> Void
    ) {
        if task != nil { return }
        precondition(count > 0)
        let id = UUID()
        runId = id
        var progress = GenerationProgress(type: type, difficulty: difficulty, total: count)
        state = .running(progress)

        task = Task { [weak self] in
            guard let self = self else { return }
            var pendingSave: GeneratedPuzzle?
            do {
                while progress.completed < progress.total {
                    try Task.checkCancellation()
                    self.state = .running(progress)
                    do {
                        if pendingSave == nil {
                            let candidate = try await self.generate(type, progress.difficulty)
                            try Task.checkCancellation()
                            if candidate.difficulty == .unspecified ||
                                candidate.difficulty == .custom ||
                                candidate.ratingMetadata?.logicallySolved != true ||
                                candidate.solutionCount != 1 ||
                                (progress.difficulty != .unspecified && candidate.difficulty != progress.difficulty) {
                                throw NoRatedPuzzleException("Generator did not return a unique, fully rated puzzle of the requested difficulty")
                            }
                            pendingSave = candidate
                        }
                        self.state = .running(progress)
                        if let candidate = pendingSave {
                            try await save(candidate)
                        }
                        try Task.checkCancellation()
                        pendingSave = nil
                        progress = GenerationProgress(
                            type: progress.type,
                            difficulty: progress.difficulty,
                            total: progress.total,
                            completed: progress.completed + 1
                        )
                    } catch is CancellationError {
                        throw CancellationError()
                    } catch {
                        if Task.isCancelled { throw CancellationError() }
                        if pendingSave == nil {
                            if !(error is NoRatedPuzzleException) {
                                self.onError(error)
                            }
                            try? await Task.sleep(nanoseconds: 100_000_000)
                        } else {
                            self.onError(error)
                            await self.awaitRetry(GenerationState.saveFailed(progress))
                        }
                    }
                }
                self.state = .completed
            } catch {
                // Cancelled
            }
            if self.runId == id {
                self.retryContinuation = nil
                if self.state != .completed {
                    self.state = .idle
                }
                self.task = nil
            }
        }
    }

    public func retry() {
        if case .saveFailed = state {
            retryContinuation?.resume()
            retryContinuation = nil
        }
    }

    public func cancel() {
        runId = UUID()
        task?.cancel()
        task = nil
        retryContinuation?.resume()
        retryContinuation = nil
        state = .idle
    }

    private func awaitRetry(_ failedState: GenerationState) async {
        state = failedState
        await withCheckedContinuation { continuation in
            retryContinuation = continuation
        }
    }
}
