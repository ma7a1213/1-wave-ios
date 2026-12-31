import XCTest

final class Launch: XCTestCase {
    func capture(_ name: String) {
        let image = XCTAttachment(screenshot:XCUIScreen.main.screenshot())
        image.name = name
        image.lifetime = .keepAlways
        add(image)
    }

    func testBackgroundStream() throws {
        let app = XCUIApplication()
        app.launchEnvironment["TEST_ARCHIVE_RECORD"] = "loc-jukebox-5261-the-stars-and-stripes-forever"
        app.launch()
        defer { app.terminate() }
        let track = app.buttons["mini-track"]
        func seconds() -> Int {
            guard let text = track.value as? String, let first = text.split(separator:" ").first else { return -1 }
            return Int(first) ?? -1
        }
        guard track.waitForExistence(timeout:75) else { XCTFail("Stream not loaded"); return }
        for _ in 0..<60 {
            if seconds() >= 3 { break }
            Thread.sleep(forTimeInterval:1)
        }
        let before = seconds()
        XCTAssertGreaterThanOrEqual(before,3)
        XCUIDevice.shared.press(.home)
        XCTAssertTrue(app.state == .runningBackground || app.state == .runningBackgroundSuspended)
        Thread.sleep(forTimeInterval:10)
        app.activate()
        let after = seconds()
        print("BACKGROUND|\(before)|\(after)")
        capture("Returned from background")
        XCTAssertGreaterThanOrEqual(after-before,8)
    }

    func testSearchInterface() throws {
        let app = XCUIApplication()
        app.launch()
        defer { app.terminate() }
        let tab = app.buttons["dock-Search"]
        guard tab.waitForExistence(timeout:25) else { XCTFail("Missing search tab"); return }
        tab.tap()
        let field = app.searchFields.firstMatch
        if !field.waitForExistence(timeout:5) || !field.isHittable { app.swipeDown() }
        guard field.waitForExistence(timeout:8) else { capture("Search field unavailable"); XCTFail("Missing search field"); return }
        field.tap()
        field.typeText("Adele Hello")
        let result = app.descendants(matching:.any).matching(NSPredicate(format:"identifier BEGINSWITH 'catalog-track/'")).firstMatch
        let found = result.waitForExistence(timeout:35)
        capture("Live results")
        XCTAssertTrue(found)
        if found { print("SEARCH_UI|\(result.identifier)|\(result.label)") }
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
