import XCTest

@MainActor
final class StillsUITests: XCTestCase {
    private var app: XCUIApplication!

    override func setUpWithError() throws {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchArguments = ["-ui-testing"]
        app.launch()
    }

    /// The sample recipe's card in the Library.
    private var noodlesCard: XCUIElement {
        app.descendants(matching: .any)
            .matching(NSPredicate(format: "identifier == 'recipeCard' AND label CONTAINS 'Crispy chili oil noodles'"))
            .firstMatch
    }

    private func openNoodles() {
        XCTAssertTrue(noodlesCard.waitForExistence(timeout: 10), "Library should list the sample recipe")
        noodlesCard.tap()
    }

    func testLibraryShowsSampleRecipe() {
        XCTAssertTrue(noodlesCard.waitForExistence(timeout: 10))
    }

    func testServingsStepperScalesServings() {
        openNoodles()
        let more = app.buttons["moreServings"]
        XCTAssertTrue(more.waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["2 servings"].waitForExistence(timeout: 5))
        more.tap()
        XCTAssertTrue(app.staticTexts["3 servings"].waitForExistence(timeout: 5))
    }

    func testCookModeStepsForward() {
        openNoodles()
        let start = app.buttons["startCooking"]
        XCTAssertTrue(start.waitForExistence(timeout: 5))
        start.tap()
        XCTAssertTrue(app.staticTexts["Step 1 of 6"].waitForExistence(timeout: 5))
        app.buttons["nextStep"].tap()
        XCTAssertTrue(app.staticTexts["Step 2 of 6"].waitForExistence(timeout: 5))
    }

    func testImportSheetOpensFromPlusButton() {
        let add = app.buttons["addRecipeButton"]
        XCTAssertTrue(add.waitForExistence(timeout: 10))
        add.tap()
        XCTAssertTrue(app.staticTexts["Paste a video link"].waitForExistence(timeout: 5))
    }
}
