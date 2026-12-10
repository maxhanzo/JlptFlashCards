//
//  JlptFlashCardsUITests.swift
//  JlptFlashCardsUITests
//
//  Created by Max Ueda on 09/12/26.
//

import XCTest

final class JlptFlashCardsUITests: XCTestCase {

    override func setUpWithError() throws {
        // Put setup code here. This method is called before the invocation of each test method in the class.

        // In UI tests it is usually best to stop immediately when a failure occurs.
        continueAfterFailure = false

        // In UI tests it’s important to set the initial state - such as interface orientation - required for your tests before they run. The setUp method is a good place to do this.
    }

    override func tearDownWithError() throws {
        // Put teardown code here. This method is called after the invocation of each test method in the class.
    }

    @MainActor
    func testExample() throws {
        // UI tests must launch the application that they test.
        let app = XCUIApplication()
        app.launch()

        // Use XCTAssert and related functions to verify your tests produce the correct results.
        // XCUIAutomation Documentation
        // https://developer.apple.com/documentation/xcuiautomation
    }

    @MainActor
    func testLaunchPerformance() throws {
        // This measures how long it takes to launch your application.
        measure(metrics: [XCTApplicationLaunchMetric()]) {
            XCUIApplication().launch()
        }
    }

    @MainActor
    func testFreshOfflineShowsAllLevelsWithUnknownCountsAndSeparateStatus() {
        let app = XCUIApplication()
        app.launchEnvironment["JLPT_UNAVAILABLE_TRANSPORT"] = "1"
        app.launchArguments += ["-uiTestFreshInstall"]
        app.launch()

        for level in ["N1", "N2", "N3", "N4", "N5"] {
            XCTAssertTrue(app.staticTexts[level].waitForExistence(timeout: 3))
        }
        XCTAssertEqual(app.staticTexts.matching(NSPredicate(format: "label == '—'")).count, 5)
        XCTAssertEqual(app.staticTexts.matching(NSPredicate(format: "label == 'Not downloaded'")).count, 5)
    }

    @MainActor
    func testSaidThisCorrectsFirstMissThroughPracticeUI() {
        let app = XCUIApplication()
        app.launchArguments += ["-uiTestPractice"]
        app.launchEnvironment["JLPT_UI_TEST_PRACTICE"] = "1"
        app.launch()

        XCTAssertTrue(app.buttons["practice-microphone-start"].waitForExistence(timeout: 10))
        app.buttons["practice-microphone-start"].tap()
        XCTAssertTrue(app.buttons["practice-said-this"].waitForExistence(timeout: 12))
        app.buttons["practice-said-this"].tap()

        XCTAssertTrue(app.staticTexts["Round passed"].waitForExistence(timeout: 3) || app.staticTexts["Perfect round"].waitForExistence(timeout: 3))
    }
}
