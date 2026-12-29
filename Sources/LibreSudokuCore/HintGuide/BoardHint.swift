// SPDX-License-Identifier: GPL-3.0-only
import Foundation

public struct BoardHint: Equatable, Sendable {
    public var region: Set<Int>
    public var support: Set<Int>
    public var focus: Set<Int>
    public var blocked: Set<Int>
    public var candidates: Set<Candidate>
    public var isolatedDigit: Int?
    public var hypothetical: Bool
    public var primary: Set<Candidate>
    public var secondary: Set<Candidate>
    public var links: [InferenceLink]
    public var removals: Set<Candidate>
    public var placement: Candidate?
    public var mistake: Int?

    public init(
        region: Set<Int> = [],
        support: Set<Int> = [],
        focus: Set<Int> = [],
        blocked: Set<Int> = [],
        candidates: Set<Candidate> = [],
        isolatedDigit: Int? = nil,
        hypothetical: Bool = false,
        primary: Set<Candidate> = [],
        secondary: Set<Candidate> = [],
        links: [InferenceLink] = [],
        removals: Set<Candidate> = [],
        placement: Candidate? = nil,
        mistake: Int? = nil
    ) {
        self.region = region
        self.support = support
        self.focus = focus
        self.blocked = blocked
        self.candidates = candidates
        self.isolatedDigit = isolatedDigit
        self.hypothetical = hypothetical
        self.primary = primary
        self.secondary = secondary
        self.links = links
        self.removals = removals
        self.placement = placement
        self.mistake = mistake
    }

    public func copy(
        region: Set<Int>? = nil,
        support: Set<Int>? = nil,
        focus: Set<Int>? = nil,
        blocked: Set<Int>? = nil,
        candidates: Set<Candidate>? = nil,
        isolatedDigit: Int?? = nil,
        hypothetical: Bool? = nil,
        primary: Set<Candidate>? = nil,
        secondary: Set<Candidate>? = nil,
        links: [InferenceLink]? = nil,
        removals: Set<Candidate>? = nil,
        placement: Candidate?? = nil,
        mistake: Int?? = nil
    ) -> BoardHint {
        BoardHint(
            region: region ?? self.region,
            support: support ?? self.support,
            focus: focus ?? self.focus,
            blocked: blocked ?? self.blocked,
            candidates: candidates ?? self.candidates,
            isolatedDigit: isolatedDigit ?? self.isolatedDigit,
            hypothetical: hypothetical ?? self.hypothetical,
            primary: primary ?? self.primary,
            secondary: secondary ?? self.secondary,
            links: links ?? self.links,
            removals: removals ?? self.removals,
            placement: placement ?? self.placement,
            mistake: mistake ?? self.mistake
        )
    }
}

public struct HintFrame: Equatable, Sendable {
    public let text: String
    public let board: BoardHint
    public let title: String?

    public init(text: String, board: BoardHint, title: String? = nil) {
        self.text = text
        self.board = board
        self.title = title
    }
}

public struct HintDetails: Equatable, Sendable {
    public let action: String
    public let pages: [HintFrame]

    public init(action: String, pages: [HintFrame]) {
        self.action = action
        self.pages = pages
    }
}

public struct HintGuide: Equatable, Sendable {
    public let title: String
    public let look: HintFrame
    public let reason: HintFrame
    public let move: HintFrame
    public let action: String
    public let details: HintDetails?

    public init(
        title: String,
        look: HintFrame,
        reason: HintFrame,
        move: HintFrame,
        action: String,
        details: HintDetails? = nil
    ) {
        self.title = title
        self.look = look
        self.reason = reason
        self.move = move
        self.action = action
        self.details = details
    }
}
