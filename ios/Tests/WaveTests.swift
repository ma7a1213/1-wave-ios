import XCTest
@testable import OneWave

final class WaveTests: XCTestCase {
    func testRestore() throws {
        var library = Library()
        let song = Song(id:"song", title:"Test", artist:"Artist", source:.files)
        library.remember([song])
        library.favorites = [song.id]
        library.queue = library.favorites
        library.position = 25
        library.lists.append(Playlist(name:"One", songs:library.queue))
        let restored = try JSONDecoder().decode(Library.self, from:JSONEncoder().encode(library))
        XCTAssertEqual(restored.current, song)
        XCTAssertEqual(restored.position, 25)
        XCTAssertEqual(restored.favorites, restored.queue)
        XCTAssertTrue(song.matches("ART"))
        let transfer = Transfer(restored.lists[0], library:restored)
        XCTAssertEqual(try transfer.match(in:restored).songs, [song.id])
        XCTAssertThrowsError(try transfer.match(in:Library()))
    }

    func testAuth() throws {
        let account = Account(address:"https://example.org/media", user:"a+b", password:"never-in-URL")
        let url = try account.url("stream", ["id":"abc&123"])
        XCTAssertFalse(url.absoluteString.contains(account.password))
        XCTAssertNotEqual(url, try account.url("stream", ["id":"abc&123"]))
        XCTAssertTrue(url.absoluteString.contains("a%2Bb"))
        XCTAssertNil(secure("http://example.com"))
        XCTAssertNil(secure("https://a:b@example.com"))
    }

    func testRadioCache() {
        XCTAssertGreaterThan(Directory.stations.count, 100)
        XCTAssertTrue(Directory.stations.allSatisfy { $0.remote?.scheme == "https" })
    }
}
