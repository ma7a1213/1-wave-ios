import XCTest

final class Launch: XCTestCase {
    func capture(_ name: String) {
        let image = XCTAttachment(screenshot:XCUIScreen.main.screenshot())
        image.name = name
        image.lifetime = .keepAlways
        add(image)
    }

    // Background playback is measured independently by ios/background-test.sh.
    func testYouTubePlayer() throws {
        // A spoken clip. No commercial song, API secret or account is used.
        let app = XCUIApplication()
        app.launch()
        defer { app.terminate() }
        let tab = app.buttons["dock-Search"]
        guard tab.waitForExistence(timeout:30) else { XCTFail("Missing Search"); return }
        tab.tap()
        let field = app.searchFields.firstMatch
        if !field.waitForExistence(timeout:5) || !field.isHittable { app.swipeDown() }
        guard field.waitForExistence(timeout:10) else { XCTFail("Missing search input"); return }
        field.tap()
        field.typeText("https://youtu.be/jNQXAC9IVRw")
        let play = app.buttons["youtube-shared-play"]
        guard play.waitForExistence(timeout:25) else { capture("Share result"); XCTFail("No shared video"); return }
        play.tap()
        let ready = app.staticTexts["yt-ready"]
        guard ready.waitForExistence(timeout:50) else { capture("Player response"); XCTFail("Player did not signal ready"); return }
        print("YOUTUBE_EMBED|ready")
        let web = app.webViews.firstMatch
        guard web.waitForExistence(timeout:10) else { XCTFail("Missing official player"); return }
        web.coordinate(withNormalizedOffset:CGVector(dx:0.5,dy:0.5)).tap()
        let playing = app.staticTexts["yt-playing"]
        let started = playing.waitForExistence(timeout:25)
        capture("YouTube player after tap")
        XCTAssertTrue(started,"No playing event from YouTube")
        if started { print("YOUTUBE_EMBED|playing") }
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
        XCTAssertTrue(app.buttons["youtube-music-search"].waitForExistence(timeout:20))
        XCTAssertTrue(app.buttons["youtube-video-search"].waitForExistence(timeout:20))
        let result = app.descendants(matching:.any).matching(NSPredicate(format:"identifier BEGINSWITH 'catalog-track/'")).firstMatch
        let found = result.waitForExistence(timeout:35)
        capture("Live results")
        XCTAssertTrue(found)
        if found {
            print("SEARCH_UI|\(result.identifier)|\(result.label)")
            result.tap()
            XCTAssertTrue(app.buttons["track-play"].waitForExistence(timeout:20))
            capture("Track playback sources")
        }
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
