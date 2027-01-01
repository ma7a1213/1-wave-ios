import AVFoundation
import SwiftUI
import UniformTypeIdentifiers
import WaveCore

struct Song: Codable, Identifiable, Equatable {
    enum Source: String, Codable { case files, radio, server, archive, commons, music }
    var id: String
    var title: String
    var artist: String
    var album = ""
    var source: Source
    var remote: URL?
    var art: URL?
    var serverID: String?
    var coverID: String?
    var quality = ""
    var seconds = 0
    var licence: String?
    var page: URL?
    var canSave = false

    func matches(_ query: String) -> Bool {
        query.isEmpty || [title, artist, album, quality].contains { $0.localizedCaseInsensitiveContains(query) }
    }
}

struct Playlist: Codable, Identifiable {
    var id = UUID()
    var name: String
    var songs: [String] = []
}

struct Transfer: Codable {
    struct Entry: Codable {
        let title: String
        let artist: String
        let seconds: Int
    }
    var format = "1-wave/1"
    let name: String
    let songs: [Entry]

    init(_ list: Playlist, library: Library) {
        name = list.name
        songs = library.resolve(list.songs).map { Entry(title: $0.title, artist: $0.artist, seconds: $0.seconds) }
    }

    init(name: String, songs: [Entry]) {
        self.name = name
        self.songs = songs
    }

    static func read(_ url: URL) throws -> [Self] {
        let data = try Files.read(url, limit:16_000_000)
        let fallback = url.deletingPathExtension().lastPathComponent
        switch url.pathExtension.lowercased() {
        case "csv", "tsv", "txt":
            let text = String(data:data,encoding:.utf8) ?? String(data:data,encoding:.utf16) ?? ""
            return [try delimited(text,name:fallback)]
        case "xml", "plist":
            let object = try PropertyListSerialization.propertyList(from:data,format:nil) as? Object ?? [:]
            let tracks = object.object("Tracks")
            return object.rows("Playlists").prefix(200).compactMap { list in
                let rows = list.rows("Playlist Items").prefix(10000).compactMap { item -> Entry? in
                    let song = tracks.object(item.text("Track ID"))
                    guard !song.text("Name").isEmpty else { return nil }
                    return Entry(title:song.text("Name"),artist:song.text("Artist"),seconds:0)
                }
                return rows.isEmpty ? nil : Self(name:list.text("Name"),songs:rows)
            }
        default:
            if let original = try? JSONDecoder().decode(Self.self,from:data) { return [original] }
            let object = try JSONSerialization.jsonObject(with:data) as? Object ?? [:]
            let lists = object.rows("playlists")
            return (lists.isEmpty ? [object] : lists).prefix(200).compactMap { list in
                let items = list.rows("items") + list.rows("tracks")
                let rows = items.prefix(10000).compactMap { item -> Entry? in
                    let track = item["track"] as? Object ?? item
                    let title = track["trackName"] as? String ?? track.text("track")
                    let artist = track["artistName"] as? String ?? track.text("artist")
                    return title.isEmpty ? nil : Entry(title:title,artist:artist,seconds:0)
                }
                return rows.isEmpty ? nil : Self(name:list["name"] as? String ?? fallback,songs:rows)
            }
        }
    }

    static func delimited(_ input: String, name: String) throws -> Self {
        let text = input.replacingOccurrences(of:"\u{feff}",with:"")
        let delimiter: Character = text.prefix(500).contains("\t") ? "\t" : ","
        var quoted = false
        var field = ""
        var row: [String] = []
        var rows: [[String]] = []
        var chars = (text + "\n").makeIterator()
        while let c = chars.next() {
            if c == "\"" {
                if quoted {
                    var next = chars
                    if next.next() == "\"" { field.append(c); chars = next; continue }
                }
                quoted.toggle()
            } else if !quoted && (c == delimiter || c.isNewline) {
                row.append(field.trimmingCharacters(in:.whitespacesAndNewlines))
                field = ""
                if c.isNewline {
                    if !row.allSatisfy(\.isEmpty) { rows.append(row) }
                    row = []
                }
                guard row.count < 512, rows.count <= 10001 else { throw Failure("Playlist too large.") }
            } else { field.append(c) }
        }
        let headers = rows.first?.map { $0.lowercased() } ?? []
        guard !quoted, let title = headers.firstIndex(where:{ ["title","name","track name","track","song name"].contains($0) }),
              let artist = headers.firstIndex(where:{ ["artist","artist name","artist name(s)","artists"].contains($0) }) else {
            throw Failure("Choose a table with track and artist columns.")
        }
        return Self(name:name,songs:rows.dropFirst().compactMap { row in
            guard row.indices.contains(max(title,artist)), !row[title].isEmpty else { return nil }
            return Entry(title:row[title],artist:row[artist],seconds:0)
        })
    }

    private static func key(_ title: String, _ artist: String) -> String {
        (title + "\u{0}" + artist).lowercased()
    }

    static func index(_ library: Library) -> [String:[Song]] {
        Dictionary(grouping:library.tracks.values) { key($0.title,$0.artist) }
    }

    func match(in library: Library) throws -> Playlist { try match(using:Self.index(library)) }

    func match(using index: [String:[Song]]) throws -> Playlist {
        guard format == "1-wave/1", (1...10000).contains(songs.count) else { throw Failure("Invalid 1-Wave playlist.") }
        var result = Playlist(name: name)
        for entry in songs {
            let matches = index[Self.key(entry.title, entry.artist)] ?? []
            if matches.count == 1 { result.songs.append(matches[0].id) }
        }
        guard !result.songs.isEmpty else { throw Failure("Import the matching music into your library first.") }
        return result
    }
}

struct Failure: LocalizedError {
    var errorDescription: String?
    init(_ message: String) { errorDescription = message }
}

struct StudioOptions: Codable {
    var frequency: [Float] = [31,62,125,250,500,1000,2000,4000,8000,16000]
    var bandwidth = Array(repeating:Float(1),count:10)
    var balance: Float = 0
    var bypassLossless = false

    var valid: Bool {
        frequency.count == 10 && bandwidth.count == 10 &&
        frequency.allSatisfy({ (20...20000).contains($0) }) &&
        bandwidth.allSatisfy({ (0.1...5).contains($0) }) && (-1...1).contains(balance)
    }
}

struct Library: Codable {
    var custom: StudioOptions?
    var studio: StudioOptions {
        get { custom ?? StudioOptions() }
        set { custom = newValue }
    }

    func effects(for song: Song) -> Bool {
        let quality = song.quality.lowercased()
        if studio.bypassLossless && ["flac","alac","aiff","wav"].contains(where:{ quality.contains($0) }) { return false }
        return eq.contains { $0 != 0 } || pitch != 0 || reverb != 0 || fade > 0 || studio.balance != 0
    }
    var tracks: [String: Song] = [:]
    var files: [String: String] = [:]
    var lyrics: [String: String] = [:]
    var favorites: [String] = []
    var history: [String] = []
    var plays: [String: Int] = [:]
    var byDay: [String: Double] = [:]
    var lists: [Playlist] = []
    var queue: [String] = []
    var index = 0
    var position = 0.0
    var loop = 0
    var rate: Float = 1
    var eq = Array(repeating: Float(0), count: 10)
    var reverb: Float = 0
    var pitch: Float = 0
    var fade = 0.0
    var shuffle = false

    func resolve(_ ids: [String]) -> [Song] { ids.compactMap { tracks[$0] } }
    var current: Song? { queue.indices.contains(index) ? tracks[queue[index]] : nil }
    mutating func remember(_ songs: [Song]) { for song in songs { tracks[song.id] = song } }

    static let root = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
    static let path = root.appendingPathComponent("Library.json")
    static let writer = DispatchQueue(label: "org.onewave.library", qos: .utility)

    static func read() throws -> Library {
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        guard FileManager.default.fileExists(atPath: path.path) else { return Library() }
        return try JSONDecoder().decode(Self.self, from: Data(contentsOf: path))
    }

    func save(onError: @escaping (String) -> Void) {
        Self.writer.async {
            do {
                try JSONEncoder().encode(self).write(to: Self.path, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
            } catch {
                DispatchQueue.main.async { onError(error.localizedDescription) }
            }
        }
    }
}

enum Files {
    static func read(_ url: URL, limit: Int) throws -> Data {
        guard let size = try url.resourceValues(forKeys: [.fileSizeKey]).fileSize, size <= limit else {
            throw Failure("This document is too large.")
        }
        return try Data(contentsOf: url)
    }

    static func importSong(_ url: URL) async throws -> (Song, String) {
        let id = UUID().uuidString
        let name = id + "." + url.pathExtension.lowercased()
        let copy = Library.root.appendingPathComponent(name)
        try FileManager.default.copyItem(at: url, to: copy)
        do {
            let asset = AVURLAsset(url: copy)
            guard try await !asset.loadTracks(withMediaType: .audio).isEmpty else { throw Failure("No playable audio track.") }
            let metadata = try await asset.load(.commonMetadata)
            func value(_ key: AVMetadataKey) async -> String? {
                try? await metadata.first { $0.commonKey == key }?.load(.stringValue)
            }
            let duration = try await asset.load(.duration).seconds
            var song = Song(id: id, title: await value(.commonKeyTitle) ?? url.deletingPathExtension().lastPathComponent,
                            artist: await value(.commonKeyArtist) ?? "On my iPhone",
                            album: await value(.commonKeyAlbumName) ?? "", source: .files,
                            quality: url.pathExtension.uppercased(), seconds: duration.isFinite ? Int(duration) : 0)
            if let data = try? await metadata.first(where: { $0.commonKey == .commonKeyArtwork })?.load(.dataValue),
               data.count < 12_000_000 {
                let cover = Library.root.appendingPathComponent(id + ".art")
                try data.write(to: cover, options: .atomic)
                song.art = URL(string: "cover:" + id)
            }
            return (song, name)
        } catch {
            try? FileManager.default.removeItem(at: copy)
            throw error
        }
    }
}

struct PlaylistDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.json] }
    var data: Data
    init(data: Data) { self.data = data }
    init(_ transfer: Transfer) throws { data = try JSONEncoder().encode(transfer) }
    init(configuration: ReadConfiguration) throws { data = configuration.file.regularFileContents ?? Data() }
    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper { FileWrapper(regularFileWithContents: data) }
}
