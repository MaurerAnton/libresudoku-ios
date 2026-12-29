// SPDX-License-Identifier: GPL-3.0-only
import XCTest

final class LibreSudokuUITests: XCTestCase {
    private var app: XCUIApplication!

    override func setUpWithError() throws {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchArguments = ["-ui-testing-reset"]
        app.launch()
    }

    func testHomeLaunchAndNavigationTabs() {
        XCTAssertTrue(app.staticTexts["LibreSudoku"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["home_new_game_button"].exists)

        // Switch to Statistics tab
        app.tabBars.buttons["Statistics"].tap()
        XCTAssertTrue(app.staticTexts["stat_started"].waitForExistence(timeout: 5))

        // Switch to More tab
        app.tabBars.buttons["More"].tap()
        XCTAssertTrue(app.buttons["more_folders_link"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["more_learn_link"].exists)
        XCTAssertTrue(app.buttons["more_settings_link"].exists)
    }

    func testStart6x6GameCellEntryAndUndo() {
        // Cycle Home type from 9x9 -> 6x6 by moving back once
        let typeButton = app.buttons["home_type_prev"]
        XCTAssertTrue(typeButton.waitForExistence(timeout: 5))
        typeButton.tap()
        XCTAssertTrue(app.staticTexts["6x6"].waitForExistence(timeout: 5))

        // Difficulty Easy
        let newGame = app.buttons["home_new_game_button"]
        newGame.tap()

        // Wait for game board and number keys
        let num1 = app.buttons["num_1"]
        XCTAssertTrue(num1.waitForExistence(timeout: 25), "Expected 6x6 game keyboard to appear")

        // Tap center of board to select a cell, enter digit, undo
        app.otherElements["board"].coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        num1.tap()
        app.buttons["toolbar_undo"].tap()
        app.buttons["toolbar_redo"].tap()
        app.buttons["toolbar_notes"].tap()
        app.buttons["toolbar_notes"].tap()
        app.buttons["toolbar_hint"].tap()

        // Return home
        app.buttons["game_back_button"].tap()
        XCTAssertTrue(app.buttons["home_new_game_button"].waitForExistence(timeout: 5))
    }

    func testStart9x9GameAndPauseToggle() {
        app.buttons["home_new_game_button"].tap()
        let num5 = app.buttons["num_5"]
        XCTAssertTrue(num5.waitForExistence(timeout: 25), "Expected 9x9 game keyboard to appear")
        let timerBtn = app.buttons["game_timer_pause_button"]
        XCTAssertTrue(timerBtn.exists)
        timerBtn.tap()
        timerBtn.tap()
        app.buttons["game_back_button"].tap()
        XCTAssertTrue(app.buttons["home_new_game_button"].waitForExistence(timeout: 5))
    }

    func testFoldersCreationAndCustomSudokuCreator() {
        app.tabBars.buttons["More"].tap()

        // Create folder
        app.buttons["more_folders_link"].tap()
        let createBtn = app.buttons["create_folder_button"]
        XCTAssertTrue(createBtn.waitForExistence(timeout: 5))
        createBtn.tap()
        let textField = app.textFields.firstMatch
        XCTAssertTrue(textField.waitForExistence(timeout: 5))
        textField.typeText("UI Test Folder")
        app.buttons["Create"].tap()
        XCTAssertTrue(app.staticTexts["UI Test Folder"].waitForExistence(timeout: 5))

        // Go back and test Custom Sudoku Creator
        app.navigationBars.buttons.element(boundBy: 0).tap()
        let createSudoku = app.buttons["more_create_link"]
        XCTAssertTrue(createSudoku.waitForExistence(timeout: 5))
        createSudoku.tap()

        let setBtn = app.buttons["create_set_from_string"]
        XCTAssertTrue(setBtn.waitForExistence(timeout: 5))
        setBtn.tap()
        let puzzleField = app.textFields.firstMatch
        XCTAssertTrue(puzzleField.waitForExistence(timeout: 5))
        puzzleField.typeText("530070000600195000098000060800060003400803001700020006060000280000419005000080079")
        app.buttons["OK"].tap()

        // Save the puzzle
        let saveBtn = app.buttons["create_save_button"]
        XCTAssertTrue(saveBtn.waitForExistence(timeout: 5))
        saveBtn.tap()
        XCTAssertTrue(app.staticTexts["Puzzle saved!"].waitForExistence(timeout: 10))
    }

    func testLearnAndSettingsScreens() {
        app.tabBars.buttons["More"].tap()

        // Learn
        app.buttons["more_learn_link"].tap()
        XCTAssertTrue(app.staticTexts["Sudoku rules"].waitForExistence(timeout: 5))
        app.staticTexts["Sudoku rules"].tap()
        let nextBtn = app.buttons["tutorial_next_button"]
        XCTAssertTrue(nextBtn.waitForExistence(timeout: 5))
        nextBtn.tap()
        app.navigationBars.buttons.element(boundBy: 0).tap()
        app.navigationBars.buttons.element(boundBy: 0).tap()

        // Settings
        let settingsBtn = app.buttons["more_settings_link"]
        XCTAssertTrue(settingsBtn.waitForExistence(timeout: 5))
        settingsBtn.tap()
        XCTAssertTrue(app.buttons["settings_appearance_link"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["settings_gameplay_link"].exists)
        XCTAssertTrue(app.buttons["settings_assistance_link"].exists)
        XCTAssertTrue(app.buttons["settings_hint_link"].exists)
    }
}
