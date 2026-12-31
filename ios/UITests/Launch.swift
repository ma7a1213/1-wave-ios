import XCTest

final class Launch: XCTestCase {
    func testTabsAndRestart() {
        let app = XCUIApplication()
        app.launch()
        for name in ["Library","Radio","Search","Settings","Home"] {
            let tab = app.tabBars.buttons[name]
            XCTAssertTrue(tab.waitForExistence(timeout:15))
            tab.tap()
            XCTAssertTrue(tab.isSelected)
        }
        app.terminate()
        app.launch()
        XCTAssertTrue(app.tabBars.buttons["Home"].waitForExistence(timeout:15))
    }
}
