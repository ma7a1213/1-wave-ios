import XCTest

final class Launch: XCTestCase {
    func capture(_ name: String) {
        let image = XCTAttachment(screenshot:XCUIScreen.main.screenshot())
        image.name = name
        image.lifetime = .keepAlways
        add(image)
    }

    func testTabsAndRestart() {
        let app = XCUIApplication()
        app.launch()
        for name in ["Library","Explore","Search","Home"] {
            let tab = app.buttons["dock-" + name]
            XCTAssertTrue(tab.waitForExistence(timeout:15))
            tab.tap()
            let selected = XCTNSPredicateExpectation(predicate:NSPredicate(format:"selected == true"),object:tab)
            XCTAssertEqual(XCTWaiter.wait(for:[selected],timeout:5), .completed)
            capture(name)
        }
        app.terminate()
        app.launch()
        XCTAssertTrue(app.buttons["dock-Home"].waitForExistence(timeout:15))
    }
}
