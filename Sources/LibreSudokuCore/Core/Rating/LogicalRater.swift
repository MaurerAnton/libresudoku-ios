// SPDX-License-Identifier: GPL-3.0-only
import Foundation

public final class LogicalRater {
    public static let ratingVersion = "libresudoku-logic-v3.0.0"
    private let limits: EvaluationLimits
    public let version: String

    public init(limits: EvaluationLimits = EvaluationLimits()) {
        self.limits = limits
        self.version = "\(LogicalRater.ratingVersion):chain\(limits.maxChainLinks):als\(limits.maxAlsSize):\(RatingPolicy.version)"
    }

    public func rate(
        board: [Int],
        geometry: SudokuGeometry,
        distinguishNakedSingles: Bool = false,
        captureSteps: Bool = false,
        checkpoint: @escaping () -> Void = {}
    ) -> LogicalRating {
        do {
            return try rateThrowing(
                board: board,
                geometry: geometry,
                distinguishNakedSingles: distinguishNakedSingles,
                captureSteps: captureSteps,
                checkpoint: checkpoint
            )
        } catch {
            return .invalidInput(reason: "Budget or evaluation error")
        }
    }

    public func rateThrowing(
        board: [Int],
        geometry: SudokuGeometry,
        distinguishNakedSingles: Bool = false,
        captureSteps: Bool = false,
        checkpoint: @escaping () -> Void = {}
    ) throws -> LogicalRating {
        try evaluate(
            board: board,
            geometry: geometry,
            distinguishNakedSingles: distinguishNakedSingles,
            captureSteps: captureSteps,
            checkpoint: checkpoint,
            observer: nil,
            maxTier: .chains
        )!
    }

    public func rateUpTo(
        board: [Int],
        geometry: SudokuGeometry,
        distinguishNakedSingles: Bool,
        maxTier: LogicTier,
        checkpoint: @escaping () -> Void
    ) -> LogicalRating? {
        try? rateUpToThrowing(
            board: board,
            geometry: geometry,
            distinguishNakedSingles: distinguishNakedSingles,
            maxTier: maxTier,
            checkpoint: checkpoint
        )
    }

    public func rateUpToThrowing(
        board: [Int],
        geometry: SudokuGeometry,
        distinguishNakedSingles: Bool,
        maxTier: LogicTier,
        checkpoint: @escaping () -> Void
    ) throws -> LogicalRating? {
        try evaluate(
            board: board,
            geometry: geometry,
            distinguishNakedSingles: distinguishNakedSingles,
            captureSteps: false,
            checkpoint: checkpoint,
            observer: nil,
            maxTier: maxTier
        )
    }

    public func rateObserved(
        board: [Int],
        geometry: SudokuGeometry,
        distinguishNakedSingles: Bool,
        captureSteps: Bool,
        checkpoint: @escaping () -> Void,
        observer: ((LogicTier, LogicalStep, [Int], [Int]) -> Void)?
    ) throws -> LogicalRating {
        try evaluate(
            board: board,
            geometry: geometry,
            distinguishNakedSingles: distinguishNakedSingles,
            captureSteps: captureSteps,
            checkpoint: checkpoint,
            observer: observer,
            maxTier: .chains
        )!
    }

    private final class Pass {
        let state: LogicalState
        var counts: [Int]
        var steps: [LogicalStep] = []
        var effortScore: Int = 0
        var techniqueFloor: LogicTier?
        var prefixOperations: Int64 = 0
        var prefixChecks: Int64 = 0

        init(state: LogicalState) {
            self.state = state
            self.counts = [Int](repeating: 0, count: Technique.allCases.count)
        }

        func report(tier: LogicTier, status: LogicStatus) -> LogicReport {
            LogicReport(
                geometry: state.topology.geometry,
                tier: tier,
                status: status,
                board: state.board,
                candidates: state.masks,
                steps: steps,
                counts: counts,
                operations: state.control.operations,
                effortScore: effortScore,
                techniqueFloor: techniqueFloor
            )
        }
    }

    private func evaluate(
        board: [Int],
        geometry: SudokuGeometry,
        distinguishNakedSingles: Bool,
        captureSteps: Bool,
        checkpoint: @escaping () -> Void,
        observer: ((LogicTier, LogicalStep, [Int], [Int]) -> Void)?,
        maxTier: LogicTier
    ) throws -> LogicalRating? {
        checkpoint()
        guard board.count == geometry.cellCount else {
            return .invalidInput(reason: "Wrong board length")
        }
        let input = board
        if input.contains(where: { $0 < 0 || $0 > geometry.size }) {
            return .invalidInput(reason: "Values must be in 0..size")
        }
        let t = Topology.of(geometry)
        let control = EvaluationControl(limits: limits, checkpoint: checkpoint)
        let tiers = RatingPolicy.activeTiers(distinguishNakedSingles: distinguishNakedSingles)
        precondition(tiers.contains(maxTier), "maxTier must be an active tier")
        let state = LogicalState(topology: t, control: control)
        var stalled = [LogicTier]()
        var pass = Pass(state: state)

        for tier in tiers {
            try control.check()
            let startOperations = control.operations
            let startChecks = control.checks
            var shouldReplay = stalled.isEmpty || observer != nil
            if !shouldReplay {
                shouldReplay = try !control.replay(prefixOperations: pass.prefixOperations, prefixChecks: pass.prefixChecks)
            }
            if shouldReplay {
                if !state.initialize(input) {
                    return .invalidInput(reason: "Conflicting givens")
                }
                if !stalled.isEmpty {
                    pass = Pass(state: state)
                }
            }
            let status = try advance(pass: pass, tier: tier, captureSteps: captureSteps, observer: observer)
            switch status {
            case .solved:
                let report = pass.report(tier: tier, status: status)
                if !input.contains(0) {
                    return .alreadySolved(report: report)
                }
                return .rated(report: report, lowerTiersStalled: stalled)
            case .contradiction:
                return .contradiction(report: pass.report(tier: tier, status: status))
            case .stalled:
                if tier == .chains {
                    return .beyondSupported(report: pass.report(tier: tier, status: status))
                } else if tier == maxTier {
                    return nil
                } else {
                    stalled.append(tier)
                    pass.prefixOperations -= startOperations
                    pass.prefixChecks -= startChecks
                }
            }
        }
        return nil
    }

    private func advance(
        pass: Pass,
        tier: LogicTier,
        captureSteps: Bool,
        observer: ((LogicTier, LogicalStep, [Int], [Int]) -> Void)?
    ) throws -> LogicStatus {
        let s = pass.state
        let compact = !captureSteps && observer == nil

        while true {
            pass.prefixOperations = s.control.operations
            pass.prefixChecks = s.control.checks
            try s.control.check()
            if try s.contradiction() { return .contradiction }
            if s.remaining == 0 { return .solved }
            let single = compact ? try BasicTechniques.applySingle(s, hidden: tier != .nakedSingles) : nil
            let technique: Technique
            if let singleTech = single {
                technique = singleTech
            } else {
                guard let step = compact ? try afterSingles(s, tier: tier) : try nextStep(s, tier: tier) else {
                    return .stalled
                }
                s.apply(step)
                if captureSteps { pass.steps.append(step) }
                observer?(tier, step, s.board, s.masks)
                technique = step.technique
            }
            let idx = Technique.allCases.firstIndex(of: technique) ?? 0
            pass.counts[idx] += 1
            pass.effortScore += RatingPolicy.weight(technique)
            pass.techniqueFloor = RatingPolicy.stronger(pass.techniqueFloor, next: technique.tier)
        }
    }

    public func nextStep(_ s: LogicalState, tier: LogicTier) throws -> LogicalStep? {
        if let single = try BasicTechniques.singles(s, hidden: tier != .nakedSingles) {
            return single
        }
        return try afterSingles(s, tier: tier)
    }

    public func afterSingles(_ s: LogicalState, tier: LogicTier) throws -> LogicalStep? {
        if tier == .nakedSingles || tier == .singles { return nil }
        if tier != .pairs, let locked = try BasicTechniques.locked(s) { return locked }
        if let np = try BasicTechniques.subset(s, k: 2, hidden: false) { return np }
        if let hp = try BasicTechniques.subset(s, k: 2, hidden: true) { return hp }

        if tier == .pairs || tier == .lockedCandidates { return nil }
        if let nt = try BasicTechniques.subset(s, k: 3, hidden: false) { return nt }
        if let ht = try BasicTechniques.subset(s, k: 3, hidden: true) { return ht }

        if tier == .basic { return nil }
        if let nq = try BasicTechniques.subset(s, k: 4, hidden: false) { return nq }
        if let hq = try BasicTechniques.subset(s, k: 4, hidden: true) { return hq }
        if let xw = try FishTechniques.basic(s, k: 2) { return xw }
        if let xy = try WingTechniques.xyOrXyz(s, xyz: false) { return xy }
        if let xyz = try WingTechniques.xyOrXyz(s, xyz: true) { return xyz }
        if let sky = try SingleDigitPatterns.shortChain(s, kite: false) { return sky }
        if let kite = try SingleDigitPatterns.shortChain(s, kite: true) { return kite }
        if let ww = try WingTechniques.wWing(s) { return ww }
        if let sf = try FishTechniques.basic(s, k: 3) { return sf }
        if let jf = try FishTechniques.basic(s, k: 4) { return jf }
        if let fx = try FishTechniques.finnedXWing(s) { return fx }
        if let er = try SingleDigitPatterns.emptyRectangle(s) { return er }
        if let col = try SingleDigitPatterns.coloring(s) { return col }

        if tier != .chains { return nil }
        if let xc = try ChainTechniques.find(s, technique: .xChain) { return xc }
        if let xyc = try ChainTechniques.find(s, technique: .xyChain) { return xyc }
        if let als = try AlsTechniques.xz(s) { return als }
        return try ChainTechniques.find(s, technique: .aic)
    }
}
