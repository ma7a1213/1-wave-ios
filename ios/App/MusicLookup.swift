import Foundation
import MediaPlayer

extension Song {
    private static func fold(_ value: String) -> String {
        value.folding(options:[.caseInsensitive,.diacriticInsensitive,.widthInsensitive],locale:Locale(identifier:"en_US_POSIX"))
            .split(whereSeparator:\.isWhitespace).joined(separator:" ")
    }

    func sameRecording(title: String, artist: String, seconds: Double) -> Bool {
        let primary = Self.fold(self.artist)
        let credit = Self.fold(artist)
        guard !primary.isEmpty, Self.fold(self.title) == Self.fold(title),
              self.seconds == 0 || seconds == 0 || abs(Double(self.seconds)-seconds) <= 2 else { return false }
        return primary == credit || [", "," & "," feat. "," featuring "," x "].contains { credit.hasPrefix(primary + $0) }
    }
}

extension Listing {
    // A persistent queue reference. Never store a preview or subscription media URL.
    var musicRequest: Song {
        Song(id:"music:" + id,title:title,artist:artist,album:album,source:.music,art:image,quality:"Music",seconds:seconds)
    }
    func matches(_ song: Song) -> Bool {
        if song.source == .music { return song.id == musicRequest.id }
        return song.source != .radio && musicRequest.sameRecording(title:song.title,artist:song.artist,seconds:Double(song.seconds))
    }
}

enum MusicLookup {
    static func storeID(_ song: Song, results: [Object]) -> String? {
        for row in results where row.text("kind") == "song" {
            guard let ms = Double(row.text("trackTimeMillis")), ms > 0,
                  song.sameRecording(title:row.text("trackName"),artist:row.text("artistName"),seconds:ms/1000),
                  let number = UInt64(row.text("trackId")), number > 0 else { continue }
            return String(number)
        }
        return nil
    }

    static func search(_ song: Song, region: String) async throws -> String {
        let url = try endpoint("https://itunes.apple.com/search",["term":song.artist + " " + song.title,
            "country":region,"media":"music","entity":"song","limit":"20"])
        let response = try await Network.json(url)
        guard let id = storeID(song,results:response.rows("results")) else {
            throw Failure("No matching recording in Music for this region. Try YouTube or import your copy in Library.")
        }
        return id
    }

    @MainActor static func queue(_ song: Song, on player: MPMusicPlayerController) async throws {
        let permission = await withCheckedContinuation { continuation in
            MPMediaLibrary.requestAuthorization { status in continuation.resume(returning:status) }
        }
        try Task.checkCancellation()
        guard permission == .authorized else {
            throw Failure("Allow Media & Apple Music access in Settings to play from Music, or choose another source.")
        }
        let query = MPMediaQuery.songs()
        query.addFilterPredicate(MPMediaPropertyPredicate(value:song.title,forProperty:MPMediaItemPropertyTitle,comparisonType:.equalTo))
        if let match = query.items?.first(where:{
            song.sameRecording(title:$0.title ?? "",artist:$0.artist ?? "",seconds:$0.playbackDuration)
        }) {
            player.setQueue(with:MPMediaItemCollection(items:[match]))
        } else {
            let store = try await search(song,region:Locale.current.region?.identifier ?? "US")
            try Task.checkCancellation()
            player.setQueue(with:[store])
        }
        player.repeatMode = .none
        player.shuffleMode = .off
    }
}
