// SPDX-License-Identifier: GPL-3.0-only
import Foundation

public struct TutorialQuizStep: Equatable, Sendable {
    public let prompt: String
    public let expectedRow: Int
    public let expectedCol: Int
    public let expectedValue: Int
    public let techniqueHint: String

    public init(
        prompt: String,
        expectedRow: Int,
        expectedCol: Int,
        expectedValue: Int,
        techniqueHint: String
    ) {
        self.prompt = prompt
        self.expectedRow = expectedRow
        self.expectedCol = expectedCol
        self.expectedValue = expectedValue
        self.techniqueHint = techniqueHint
    }
}

public struct InteractiveLesson: Equatable, Identifiable, Sendable {
    public let id: String
    public let title: String
    public let summary: String
    public let initialGivens: String
    public let quizSteps: [TutorialQuizStep]
    public let explanationPages: [String]

    public init(
        id: String,
        title: String,
        summary: String,
        initialGivens: String,
        quizSteps: [TutorialQuizStep],
        explanationPages: [String]
    ) {
        self.id = id
        self.title = title
        self.summary = summary
        self.initialGivens = initialGivens
        self.quizSteps = quizSteps
        self.explanationPages = explanationPages
    }
}

public enum InteractiveTutorialCatalog {
    public static let lessons: [InteractiveLesson] = [
        InteractiveLesson(
            id: "hidden_single_box",
            title: "Hidden single in a box",
            summary: "Find the only cell in box 7 that can hold digit 8.",
            initialGivens: "000906007000000040000000001500000030000080000040000009000000010000403000067008000",
            quizSteps: [
                TutorialQuizStep(
                    prompt: "In box 7, row 8 column 2 (R8C2) can hold 8. What is the row index (1-based) and column index?",
                    expectedRow: 7,
                    expectedCol: 1,
                    expectedValue: 8,
                    techniqueHint: "The 8 in R4C3 blocks column 3, and the 8 in R7C5 blocks row 7."
                )
            ],
            explanationPages: [
                "Box 7 covers rows 7-9 and columns 1-3.",
                "The given 8 in R4C3 eliminates column 3 inside box 7.",
                "The given 8 in R7C5 eliminates row 7 inside box 7.",
                "Only R8C2 remains available for the digit 8."
            ]
        ),
        InteractiveLesson(
            id: "naked_single",
            title: "Naked single",
            summary: "A cell surrounded by 8 distinct digits must take the 9th.",
            initialGivens: "530070000600195000098000060800060003400803001700020006060000280000419005000080079",
            quizSteps: [
                TutorialQuizStep(
                    prompt: "Which value must go in R1C3?",
                    expectedRow: 0,
                    expectedCol: 2,
                    expectedValue: 4,
                    techniqueHint: "Row 1 has 5,3,7. Column 3 has 8. Box 1 has 7,6,9,8."
                )
            ],
            explanationPages: [
                "Look at R1C3 (row 1, column 3).",
                "Digits already in row 1, column 3, and box 1 exclude 1,2,3,5,6,7,8,9.",
                "Only the digit 4 fits."
            ]
        ),
        InteractiveLesson(
            id: "full_house",
            title: "Full house",
            summary: "Complete a row or box with the final missing digit.",
            initialGivens: "534678912672195348198342567859761423426853791713924856961537284287419635345286179",
            quizSteps: [
                TutorialQuizStep(
                    prompt: "Check the completed grid: what is the center cell R5C5?",
                    expectedRow: 4,
                    expectedCol: 4,
                    expectedValue: 5,
                    techniqueHint: "Every row, column, and 3x3 box contains 1-9 exactly once."
                )
            ],
            explanationPages: [
                "A full house is a row, column, or box with eight filled cells.",
                "The ninth cell must contain the single digit from 1-9 that is missing."
            ]
        ),
    ]
}

public final class InteractiveTutorialSession {
    private let lesson: InteractiveLesson
    public private(set) var board: [[Cell]]
    public private(set) var completedSteps: Int = 0
    public private(set) var incorrectAttempts: Int = 0
    public private(set) var lastFeedback: String = ""

    public init(lesson: InteractiveLesson) {
        self.lesson = lesson
        let parser = SudokuParser()
        self.board = (try? parser.parseBoard(board: lesson.initialGivens, gameType: .default9x9)) ?? []
    }

    public var currentStep: TutorialQuizStep? {
        completedSteps < lesson.quizSteps.count ? lesson.quizSteps[completedSteps] : nil
    }

    public var isFinished: Bool {
        completedSteps >= lesson.quizSteps.count
    }

    public func submitEntry(row: Int, col: Int, value: Int) -> Bool {
        guard let step = currentStep else {
            lastFeedback = "Lesson complete!"
            return false
        }
        guard row >= 0, row < board.count, col >= 0, col < board[row].count else {
            lastFeedback = "Out of bounds"
            return false
        }
        if row == step.expectedRow && col == step.expectedCol && value == step.expectedValue {
            board[row][col].value = value
            board[row][col].locked = false
            completedSteps += 1
            lastFeedback = isFinished ? "Correct! Lesson complete." : "Correct! Move to the next step."
            return true
        } else {
            incorrectAttempts += 1
            board[row][col].error = true
            lastFeedback = step.techniqueHint
            return false
        }
    }

    public func reset() {
        let parser = SudokuParser()
        board = (try? parser.parseBoard(board: lesson.initialGivens, gameType: .default9x9)) ?? []
        completedSteps = 0
        incorrectAttempts = 0
        lastFeedback = ""
    }
}
