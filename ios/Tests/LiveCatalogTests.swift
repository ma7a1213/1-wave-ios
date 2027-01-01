import AVFoundation
import XCTest
@testable import OneWave

final class LiveCatalogTests: XCTestCase {
    @MainActor
    func testYouTubeRouting() throws {
        let query = "A+B & سلام / 100% #1"
        for music in [true,false] {
            let site = try XCTUnwrap(YouTube.site(query,music:music))
            XCTAssertEqual(site.host,music ? "music.youtube.com" : "m.youtube.com")
            let params = URLComponents(url:site,resolvingAgainstBaseURL:false)?.queryItems
            XCTAssertEqual(params?.first?.name,music ? "q" : "search_query")
            XCTAssertEqual(params?.first?.value,query)
        }
        let key = UUID().uuidString
        let request = try YouTube.request(query,type:"video",token:"abc+123",key:key)
        let address = try XCTUnwrap(request.url)
        XCTAssertEqual(request.value(forHTTPHeaderField:"X-Goog-Api-Key"),key)
        XCTAssertFalse(address.absoluteString.contains(key))
        XCTAssertTrue(address.absoluteString.contains("videoEmbeddable=true"))
        XCTAssertTrue(address.absoluteString.contains("videoSyndicated=true"))
        XCTAssertTrue(address.absoluteString.contains("pageToken=abc%2B123"))
        let channel = try YouTube.request("artist",type:"channel",token:nil,key:key)
        XCTAssertFalse(channel.url!.absoluteString.contains("videoEmbeddable"))
        let video = try XCTUnwrap(YouTube.sharedMedia("https://youtu.be/jNQXAC9IVRw?si=discard"))
        let (html,base) = try XCTUnwrap(YouTubePlayer.document(video,bundle:"Org.Example.Resigned"))
        XCTAssertEqual(base.absoluteString,"https://org.example.resigned/")
        XCTAssertTrue(html.contains("youtube-nocookie.com/embed/jNQXAC9IVRw?"))
        XCTAssertTrue(html.contains("playsinline=1"))
        XCTAssertFalse(html.contains("discard"))
        XCTAssertNil(YouTubePlayer.document(video,bundle:"example.org/?q=bad"))
        let list = try XCTUnwrap(YouTube.sharedMedia("https://music.youtube.com/playlist?list=PL-123"))
        let (playlist,_) = try XCTUnwrap(YouTubePlayer.document(list,bundle:"org.example.app"))
        XCTAssertTrue(playlist.contains("videoseries?"))
        XCTAssertTrue(playlist.contains("list=PL-123"))
        print("YOUTUBE_ROUTES|site search, playlist, video, re-signing origin and API filters passed")
    }

    func testTrackMatchingAndQueue() throws {
        let entry = try XCTUnwrap(Listing(["id":3563558041,"title":"MONTAGEM PERIGOSA","duration":82,
                                          "artist":["name":"KVRXD"],"type":"track"]))
        let target = entry.musicRequest
        let other = Song(id:"own",title:"Montagem Perigosa",artist:"Kvrxd",source:.files,seconds:82)
        XCTAssertTrue(entry.matches(other))
        XCTAssertFalse(target.sameRecording(title:target.title,artist:"KVRXD2",seconds:82))
        XCTAssertFalse(target.sameRecording(title:target.title,artist:"KVRXD",seconds:92))
        XCTAssertFalse(target.sameRecording(title:target.title + " (Slowed)",artist:target.artist,seconds:82))
        XCTAssertNil(target.remote)
        XCTAssertFalse(target.canSave)
        let restored = try JSONDecoder().decode(Song.self,from:JSONEncoder().encode(target))
        XCTAssertTrue(entry.matches(restored))
        XCTAssertEqual(restored.source,.music)
        let rows: [Object] = [
            ["kind":"song","trackId":1,"trackName":target.title,"artistName":"KVRXD","trackTimeMillis":92000],
            ["kind":"song","trackId":2,"trackName":target.title,"artistName":"KVRXD, SEKIMANE & dj Samir","trackTimeMillis":82000]
        ]
        XCTAssertEqual(MusicLookup.storeID(target,results:rows),"2")
    }

    func testLiveMetadataMatch() async throws {
        let page = try await Catalog.shared.page("track/3563558041",refresh:true)
        let listing = try XCTUnwrap(page.items.first)
        let id = try await MusicLookup.search(listing.musicRequest,region:"US")
        print("MUSIC_MATCH|\(listing.artist)|\(listing.title)|\(listing.seconds)|\(id)")
        XCTAssertEqual(id,"1873717353")
    }

    func testProviderLinks() {
        XCTAssertEqual(YouTube.sharedMedia("https://youtu.be/0123456789_?si=abc")?.id, "0123456789_")
        XCTAssertEqual(YouTube.sharedMedia("https://music.youtube.com/playlist?list=PL-123")?.page.path,"/playlist")
        XCTAssertNil(YouTube.sharedMedia("https://youtu.be.attacker.example/0123456789_"))
        XCTAssertNil(YouTube.sharedMedia("https://youtube.com/watch?v=123"))
        XCTAssertEqual(Catalog.selection("https://www.deezer.com/en/track/123?source=share"),"track/123")
        XCTAssertNil(Catalog.selection("https://notdeezer.com/track/123"))
    }

    func testSearchComparison() async throws {
        let url = try XCTUnwrap(Bundle(for:Self.self).url(forResource:"Queries",withExtension:"txt"))
        let queries = try String(contentsOf:url,encoding:.utf8).split(whereSeparator:\.isNewline)
        var count = 0
        for text in queries {
            do {
                let results = try await Catalog.shared.page("search",query:String(text),limit:10,refresh:true)
                if let first = results.items.first {
                    print("SWIFT|\(text)|\(first.number)|\(first.title)|\(first.artist)|\(first.album)")
                    count += 1
                }
            } catch { print("SWIFT_ERROR|\(text)|\(error.localizedDescription)") }
            try await Task.sleep(nanoseconds:400_000_000)
        }
        XCTAssertGreaterThanOrEqual(count,20)
    }

    func testLiveShelves() async throws {
        let client = Catalog.shared
        for path in ["chart/0/tracks","editorial/0/releases","search/artist","search/album","search/playlist","artist/75798/related"] {
            let page = try await client.page(path,query:path.hasPrefix("search") ? "Adele" : "",limit:10,refresh:true)
            if path == "editorial/0/releases" && page.items.isEmpty {
                print("SHELF|Deezer releases unavailable in this region, checking Archive")
                continue
            }
            let first = try XCTUnwrap(page.items.first,path)
            print("SHELF|\(path)|\(page.items.count)|\(first.title)")
            if path == "search/album" {
                let tracks = try await client.page(first.id + "/tracks",parent:first)
                XCTAssertFalse(tracks.items.isEmpty)
                let image = await Covers.image(first.display,account:nil)
                XCTAssertNotNil(image)
                print("ARTWORK|\(image?.size.width ?? 0)")
            }
        }
        let first = try await client.page("search",query:"Adele",limit:5)
        let offset = try XCTUnwrap(first.next)
        let more = try await client.page("search",query:"Adele",offset:offset,limit:5)
        XCTAssertNotEqual(first.items.first?.id,more.items.first?.id)
        let shows = try await Record.search("",concerts:true,latest:true)
        XCTAssertFalse(shows.isEmpty)
        print("CONCERTS|\(shows.count)")
        let releases = try await Record.search("",concerts:false,latest:true)
        XCTAssertFalse(releases.isEmpty)
        let refreshed = try await Record.search("",concerts:false,latest:true)
        XCTAssertFalse(refreshed.isEmpty)
        print("REFRESH|\(releases.count)|\(refreshed.count)|\(refreshed.first?.id ?? "")")
    }

    @MainActor
    func testPublicDomainStream() async throws {
        // Public Domain Mark, Library of Congress, 1901. No commercial stream is requested.
        let id = "loc-jukebox-5261-the-stars-and-stripes-forever"
        let record = Record(id:id,title:"The stars and stripes forever",artist:"Kendle’s First Regiment Band")
        let tracks = try await record.songs()
        let song = try XCTUnwrap(tracks.first)
        XCTAssertEqual(song.licence,"Public domain")
        let address = try XCTUnwrap(song.remote)
        let player = Player()
        defer { player.stop() }
        player.play([song])
        for _ in 0..<120 {
            try await Task.sleep(nanoseconds:500_000_000)
            if player.library.position >= 4 || player.error != nil { break }
        }
        print("PLAYBACK|\(address.lastPathComponent)|\(player.library.position)|\(player.streamIsAdvancing)|\(player.error ?? "")")
        XCTAssertNil(player.error)
        XCTAssertTrue(player.streamIsAdvancing)
        XCTAssertGreaterThanOrEqual(player.library.position,3)
        let beforeFailure = player.library.position
        player.recoverStream()
        XCTAssertTrue(player.buffering)
        for _ in 0..<90 {
            try await Task.sleep(nanoseconds:500_000_000)
            if player.streamIsAdvancing && player.library.position > beforeFailure + 1 { break }
        }
        print("RECOVERY|\(beforeFailure)|\(player.library.position)|\(player.streamIsAdvancing)")
        XCTAssertGreaterThan(player.library.position,beforeFailure+1)
        XCTAssertTrue(player.streamIsAdvancing)
        player.pause()
        let start = player.library.position
        try await Task.sleep(nanoseconds:1_000_000_000)
        XCTAssertFalse(player.playing)
        XCTAssertEqual(player.library.position,start,accuracy:0.1)
        player.seek(start+2)
        XCTAssertEqual(player.library.position,start+2,accuracy:0.1)
        player.run()
        for _ in 0..<30 {
            try await Task.sleep(nanoseconds:500_000_000)
            if player.library.position > start + 3 { break }
        }
        XCTAssertGreaterThan(player.library.position,start+3)
        print("TRANSPORT|paused=\(start)|seek=\(start+2)|resumed=\(player.library.position)")
        let bytes = try await Network.data(address)
        let file = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".mp3")
        defer { try? FileManager.default.removeItem(at:file) }
        try bytes.write(to:file)
        let audio = try AVAudioFile(forReading:file)
        let buffer = try XCTUnwrap(AVAudioPCMBuffer(pcmFormat:audio.processingFormat,frameCapacity:220500))
        try audio.read(into:buffer)
        let channel = try XCTUnwrap(buffer.floatChannelData?[0])
        let peak = UnsafeBufferPointer(start:channel,count:Int(buffer.frameLength)).reduce(Float(0)) { max($0,abs($1)) }
        print("DECODE|\(bytes.count)|\(buffer.frameLength)|\(audio.processingFormat.sampleRate)|\(peak)")
        XCTAssertGreaterThan(peak,0.001)
    }

    func testPublicDomainLyrics() async throws {
        let song = Song(id:"sousa",title:"The Stars and Stripes Forever",artist:"John Philip Sousa",source:.archive)
        let text = try await Catalog.lyrics(song)
        print("LYRICS|\(text.count) characters")
        XCTAssertGreaterThan(text.count,50)
    }

    func testProviderAvailability() async {
        do {
            let stations = try await Directory.radio("jazz")
            print("RADIO|\(stations.count)")
        } catch { print("RADIO_ERROR|\(error.localizedDescription)") }
        do {
            let tracks = try await Directory.commons("classical")
            print("COMMONS|\(tracks.count)")
        } catch { print("COMMONS_ERROR|\(error.localizedDescription)") }
        do {
            let recordings = try await Record.search("Sousa",concerts:false,recordings:true)
            print("RECORDINGS|\(recordings.count)")
        } catch { print("ARCHIVE_ERROR|\(error.localizedDescription)") }
    }
}
