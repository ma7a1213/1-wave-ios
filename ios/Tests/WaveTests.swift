import XCTest
import AVFoundation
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
        let backup = LibraryBackup(library)
        var copy = Library()
        copy.remember([song])
        XCTAssertEqual(try backup.restore(into:&copy),0)
        XCTAssertEqual(try backup.restore(into:&copy),0)
        XCTAssertEqual(copy.lists.count,1)
        XCTAssertEqual(copy.favorites,[song.id])
    }

    func testPlaylistTable() throws {
        let table = "Track Name,Artist Name\r\n\"a, b\",\"c\"\"d\"\r\n"
        let result = try Transfer.delimited(table,name:"test")
        XCTAssertEqual(result.songs.first?.title,"a, b")
        XCTAssertEqual(result.songs.first?.artist,"c\"d")
        XCTAssertThrowsError(try Transfer.delimited("bad,input",name:"test"))
    }

    func testStudioBypass() {
        var library = Library()
        library.studio.balance = 0.5
        let song = Song(id:"local",title:"Audio",artist:"Artist",source:.files,quality:"FLAC")
        XCTAssertTrue(library.effects(for:song))
        library.studio.bypassLossless = true
        XCTAssertFalse(library.effects(for:song))
        library.studio.frequency[0] = -20
        XCTAssertFalse(library.studio.valid)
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

    @MainActor
    func testOfflineTransport() async throws {
        let tmp = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".wav")
        defer { try? FileManager.default.removeItem(at:tmp) }
        let format = try XCTUnwrap(AVAudioFormat(standardFormatWithSampleRate:44100,channels:2))
        do {
            let file = try AVAudioFile(forWriting:tmp,settings:format.settings)
            let buffer = try XCTUnwrap(AVAudioPCMBuffer(pcmFormat:format,frameCapacity:132300))
            buffer.frameLength = buffer.frameCapacity
            for channel in 0..<2 {
                buffer.floatChannelData?[channel].initialize(repeating:0,count:Int(buffer.frameLength))
            }
            try file.write(from:buffer)
        }
        try FileManager.default.createDirectory(at:Library.root,withIntermediateDirectories:true)
        let (song,file) = try await Files.importSong(tmp)
        defer { try? FileManager.default.removeItem(at:Library.root.appendingPathComponent(file)) }
        let player = Player()
        player.library.files[song.id] = file
        player.favorite(song)
        XCTAssertEqual(player.library.favorites,[song.id])
        player.play([song,song])
        defer { player.stop() }
        try await Task.sleep(nanoseconds:900_000_000)
        XCTAssertNil(player.error)
        XCTAssertTrue(player.playing)
        XCTAssertGreaterThan(player.duration,2)
        player.pause()
        XCTAssertFalse(player.playing)
        player.seek(1)
        XCTAssertEqual(player.library.position,1)
        player.library.eq[2] = 2
        player.applySound()
        player.run()
        player.advance()
        XCTAssertEqual(player.library.index,1)
        XCTAssertNil(player.error)
        player.previous()
        XCTAssertEqual(player.library.index,0)
    }

    func testRadioCache() {
        XCTAssertGreaterThan(Directory.stations.count, 100)
        XCTAssertTrue(Directory.stations.allSatisfy { $0.remote?.scheme == "https" })
    }
}
